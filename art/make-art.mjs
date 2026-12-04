// Brand artwork for CtrlAltLinux, drawn from the CtrlAltAlex brand kit (ctrlaltalex-site/brand).
//   node art/make-art.mjs
// Writes the keycap legend textures the Blender wallpaper uses (art/build/) and the small
// raster pieces that ship in the image (system_files/usr/share/ctrlaltlinux/).
import { createRequire } from 'module';
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, '..');
const CONE = path.resolve(ROOT, '../cone-animation');           // has @napi-rs/canvas and the Inter cuts
const require = createRequire(path.join(CONE, 'package.json'));
const { createCanvas, GlobalFonts } = require('@napi-rs/canvas');
for (const w of [500, 600, 700]) GlobalFonts.registerFromPath(path.join(CONE, 'fonts', `Inter-${w}.ttf`), `Inter${w}`);

const BUILD = path.join(HERE, 'build');
const SHARE = path.join(ROOT, 'system_files/usr/share/ctrlaltlinux');
fs.mkdirSync(BUILD, { recursive: true });
fs.mkdirSync(SHARE, { recursive: true });

const ORANGE = '#FF5500', WHITE = '#F4F6FA', INK = '#0A0C08';

// The >_ prompt from favicon.svg, in its 24-unit icon space.
function prompt(ctx, cx, cy, unit, color) {
  ctx.save();
  ctx.translate(cx - 12 * unit, cy - 12 * unit);
  ctx.scale(unit, unit);
  ctx.strokeStyle = color; ctx.lineWidth = 2.6; ctx.lineCap = 'round'; ctx.lineJoin = 'round';
  ctx.beginPath(); ctx.moveTo(4, 15); ctx.lineTo(8, 11); ctx.lineTo(4, 7); ctx.stroke();
  ctx.beginPath(); ctx.moveTo(12, 17); ctx.lineTo(20, 17); ctx.stroke();
  ctx.restore();
}

function tile(ctx, x, y, s) {
  const r = s * 14 / 64;
  ctx.fillStyle = ORANGE;
  ctx.beginPath(); ctx.roundRect(x, y, s, s, r); ctx.fill();
  prompt(ctx, x + s / 2, y + s / 2, s * 1.71 / 64, INK);
}

function save(canvas, file) {
  fs.writeFileSync(file, canvas.toBuffer('image/png'));
  console.log('wrote', path.relative(ROOT, file));
}

// ---- 1. Keycap legend textures -------------------------------------------------------------
// Each covers exactly the keycap's top face. Keep these numbers in step with wallpaper.py.
const PX_PER_MM = 160;
const TOP_D = 13.7;                       // 19.05 pitch - 0.85 gap - 3.0 front - 1.5 back inset
const topW = u => 19.05 * u - 0.85 - 5.6;   // 2.8 mm side inset each side
function legend(name, units, draw) {
  const W = Math.round(topW(units) * PX_PER_MM), H = Math.round(TOP_D * PX_PER_MM);
  const c = createCanvas(W, H), ctx = c.getContext('2d');
  draw(ctx, W, H);
  save(c, path.join(BUILD, `legend-${name}.png`));
}
function word(text) {
  return (ctx, W, H) => {
    const cap = 2.3 * PX_PER_MM, size = cap / 0.727;
    ctx.font = `${size}px Inter600`; ctx.fillStyle = '#fff';
    ctx.letterSpacing = `${-0.01 * size}px`;
    ctx.textAlign = 'center'; ctx.textBaseline = 'alphabetic';
    ctx.fillText(text, W / 2, H / 2 + cap / 2);
  };
}
legend('ctrl', 1.25, word('Ctrl'));
legend('alt', 1.25, word('Alt'));
legend('prompt', 1.25, (ctx, W, H) => prompt(ctx, W / 2 - 0.25 * PX_PER_MM, H / 2, 0.50 * PX_PER_MM, '#fff'));

// ---- 2. Logo mark, for the About page and the app launcher ---------------------------------
{
  const c = createCanvas(512, 512);
  tile(c.getContext('2d'), 0, 0, 512);
  save(c, path.join(SHARE, 'logo-mark.png'));
  fs.copyFileSync(path.join(ROOT, '../ctrlaltalex-site/favicon.svg'), path.join(SHARE, 'logo-mark.svg'));
  console.log('wrote', path.relative(ROOT, path.join(SHARE, 'logo-mark.svg')));
}

// ---- 3. Boot splash watermark (Plymouth) ---------------------------------------------------
// Tile + "Ctrl[Alt]Linux", the same lockup as wordmark-on-dark.png. Drawn at 2x for HiDPI.
{
  const S = 1.5, H = 56 * S, T = 44 * S, gap = 14 * S;
  const size = 27 * S;
  const probe = createCanvas(10, 10).getContext('2d');
  probe.font = `${size}px Inter700`; probe.letterSpacing = `${-0.035 * size}px`;
  const parts = [['Ctrl', WHITE], ['Alt', ORANGE], ['Linux', WHITE]];
  const widths = parts.map(([t]) => probe.measureText(t).width);
  const W = Math.ceil(T + gap + widths.reduce((a, b) => a + b, 0) + 16 * S);
  const c = createCanvas(W, H), ctx = c.getContext('2d');
  tile(ctx, 4 * S, (H - T) / 2, T);
  ctx.font = probe.font; ctx.letterSpacing = probe.letterSpacing; ctx.textBaseline = 'alphabetic';
  let x = 4 * S + T + gap; const base = H / 2 + size * 0.727 / 2;
  parts.forEach(([t, col], i) => {
    if (col === ORANGE) { ctx.shadowColor = 'rgba(255,85,0,.45)'; ctx.shadowBlur = 18 * S; }
    ctx.fillStyle = col; ctx.fillText(t, x, base);
    ctx.shadowBlur = 0; ctx.shadowColor = 'transparent';
    x += widths[i];
  });
  save(c, path.join(SHARE, 'watermark.png'));
}

// ---- 4. Terminal logo for fastfetch --------------------------------------------------------
// The tile rasterised to a 32x32 grid, printed with half blocks so each character is two pixels.
{
  const N = 32;
  const c = createCanvas(N, N), ctx = c.getContext('2d');
  ctx.fillStyle = '#000'; ctx.fillRect(0, 0, N, N);
  const r = N * 14 / 64;
  ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.roundRect(0, 0, N, N, r); ctx.fill();
  prompt(ctx, N / 2, N / 2, N * 1.71 / 64 * 1.12, '#000');
  const px = ctx.getImageData(0, 0, N, N).data;
  const on = (x, y) => px[(y * N + x) * 4] > 127;
  const lines = [];
  for (let y = 0; y < N; y += 2) {
    let s = '';
    for (let x = 0; x < N; x++) {
      const a = on(x, y), b = on(x, y + 1);
      s += a && b ? '█' : a ? '▀' : b ? '▄' : ' ';
    }
    lines.push('$1' + s.replace(/\s+$/, ''));
  }
  fs.writeFileSync(path.join(SHARE, 'fastfetch-logo.txt'), lines.join('\n') + '\n');
  console.log(lines.map(l => l.slice(2)).join('\n'));
}
