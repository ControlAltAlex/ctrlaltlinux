# CtrlAltLinux default wallpaper: macro shot of a keyboard's bottom-left corner, where the
# Super key wears the CtrlAltAlex >_ mark between Ctrl and Alt. Rendered in Cycles.
#
#   blender -b --factory-startup -P art/wallpaper.py -- <width> <samples> <out.png>
#
# Legend textures come from art/make-art.mjs (run that first). Sizes are in metres and
# follow a real 19.05 mm key pitch; keep the keycap numbers in step with make-art.mjs.
import bpy, bmesh, math, os, sys
from mathutils import Vector

argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
WIDTH = int(argv[0]) if argv else 1280
SAMPLES = int(argv[1]) if len(argv) > 1 else 64
OUT = os.path.abspath(argv[2] if len(argv) > 2 else 'art/build/wallpaper-preview.png')
HERE = os.path.dirname(os.path.abspath(__file__))
BUILD = os.path.join(HERE, 'build')

# ---------------------------------------------------------------- scene + renderer
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
prefs = bpy.context.preferences.addons['cycles'].preferences
prefs.compute_device_type = 'OPTIX'; prefs.get_devices()
for d in prefs.devices: d.use = d.type == 'OPTIX'
scene.cycles.device = 'GPU'
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.render.resolution_x = WIDTH
scene.render.resolution_y = round(WIDTH * 9 / 16)
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = 'PNG'
scene.render.image_settings.color_depth = '8'
scene.view_settings.view_transform = os.environ.get('VT', 'AgX')
scene.view_settings.look = os.environ.get('LOOK', 'AgX - Medium High Contrast')
scene.view_settings.exposure = float(os.environ.get('EXPOSURE', '0'))
world = bpy.data.worlds.new('w'); scene.world = world
world.use_nodes = True
world.node_tree.nodes['Background'].inputs['Color'].default_value = (0.0015, 0.0016, 0.002, 1)
world.node_tree.nodes['Background'].inputs['Strength'].default_value = 1.0

def srgb(h):
    h = h.lstrip('#'); c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c) + (1,)

# ---------------------------------------------------------------- materials
def principled(name, color, rough, metal=0.0, bump=0.0, sss=0.0):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; p = nt.nodes['Principled BSDF']
    p.inputs['Base Color'].default_value = color
    p.inputs['Roughness'].default_value = rough
    p.inputs['Metallic'].default_value = metal
    if sss:
        p.inputs['Subsurface Weight'].default_value = sss
        p.inputs['Subsurface Radius'].default_value = (1.0, 0.25, 0.1)
        p.inputs['Subsurface Scale'].default_value = 0.002
    if bump:   # fine grain, like PBT plastic or bead-blasted metal
        n = nt.nodes.new('ShaderNodeTexNoise'); n.inputs['Scale'].default_value = 9000; n.inputs['Detail'].default_value = 4
        b = nt.nodes.new('ShaderNodeBump'); b.inputs['Strength'].default_value = bump; b.inputs['Distance'].default_value = 0.00002
        nt.links.new(n.outputs['Fac'], b.inputs['Height']); nt.links.new(b.outputs['Normal'], p.inputs['Normal'])
    return m

KEY_DARK = srgb('#202227')
KEY_ORANGE = srgb('#FF5500')
LEGEND_LIGHT = srgb('#E9EBEF')
LEGEND_INK = srgb('#0A0C08')

U = 0.01905          # key pitch
GAP = 0.00085        # bottom of a 1u cap is 18.2 mm
SIDE_IN, FRONT_IN, BACK_IN = 0.0028, 0.0030, 0.0015
H_FRONT, H_BACK = 0.0074, 0.0086
DISH = 0.00045
LIFT = 0.0042        # cap bottom above the plate
TOP_D = (U - GAP) - FRONT_IN - BACK_IN
Y_TOP_C = ((-(U - GAP) / 2 + FRONT_IN) + ((U - GAP) / 2 - BACK_IN)) / 2

def legend_material(name, units, image, base, ink):
    m = principled(name, base, 0.5, bump=0.12, sss=0.12 if base == KEY_ORANGE else 0.0)
    nt = m.node_tree; N = nt.nodes; L = nt.links; p = N['Principled BSDF']
    top_w = U * units - GAP - 2 * SIDE_IN
    tc = N.new('ShaderNodeTexCoord')
    mp = N.new('ShaderNodeMapping')
    mp.inputs['Scale'].default_value = (1 / top_w, 1 / TOP_D, 1)
    mp.inputs['Location'].default_value = (0.5, 0.5 - Y_TOP_C / TOP_D, 0)
    tex = N.new('ShaderNodeTexImage'); tex.image = bpy.data.images.load(os.path.join(BUILD, image))
    tex.extension = 'CLIP'; tex.interpolation = 'Cubic'
    L.new(tc.outputs['Object'], mp.inputs['Vector']); L.new(mp.outputs['Vector'], tex.inputs['Vector'])
    geo = N.new('ShaderNodeNewGeometry'); sep = N.new('ShaderNodeSeparateXYZ'); L.new(geo.outputs['Normal'], sep.inputs['Vector'])
    up = N.new('ShaderNodeMath'); up.operation = 'GREATER_THAN'; up.inputs[1].default_value = 0.6; L.new(sep.outputs['Z'], up.inputs[0])
    fac = N.new('ShaderNodeMath'); fac.operation = 'MULTIPLY'; L.new(tex.outputs['Alpha'], fac.inputs[0]); L.new(up.outputs[0], fac.inputs[1])
    mix = N.new('ShaderNodeMix'); mix.data_type = 'RGBA'
    mix.inputs['A'].default_value = base; mix.inputs['B'].default_value = ink
    L.new(fac.outputs[0], mix.inputs['Factor']); L.new(mix.outputs['Result'], p.inputs['Base Color'])
    rough = N.new('ShaderNodeMapRange'); rough.inputs['To Min'].default_value = 0.5; rough.inputs['To Max'].default_value = 0.32
    L.new(fac.outputs[0], rough.inputs['Value']); L.new(rough.outputs['Result'], p.inputs['Roughness'])
    return m

mat_key = principled('key', KEY_DARK, 0.5, bump=0.12)
mat_plate = principled('plate', srgb('#16181C'), 0.32, metal=1.0, bump=0.05)
mat_desk = principled('desk', srgb(os.environ.get('DESK', '#07080A')), float(os.environ.get('DESK_R', '0.7')), bump=0.06)
mat_desk.node_tree.nodes['Principled BSDF'].inputs['Specular IOR Level'].default_value = float(os.environ.get('DESK_SPEC', '0.25'))
mat_ctrl = legend_material('ctrl', 1.25, 'legend-ctrl.png', KEY_DARK, LEGEND_LIGHT)
mat_super = legend_material('super', 1.25, 'legend-prompt.png', KEY_ORANGE, LEGEND_INK)
mat_alt = legend_material('alt', 1.25, 'legend-alt.png', KEY_DARK, LEGEND_LIGHT)

# ---------------------------------------------------------------- keycaps
def keycap(name, units, x_left, row, mat):
    wb, db = U * units - GAP, U - GAP
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=2)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=14, use_grid_fill=True)
    for v in bm.verts:
        cx, cy, cz = v.co
        t, s = (cz + 1) / 2, (cy + 1) / 2
        hw = wb / 2 - SIDE_IN * t
        yf, yb = -db / 2 + FRONT_IN * t, db / 2 - BACK_IN * t
        z = t * (H_FRONT + (H_BACK - H_FRONT) * s)
        if t > 0.999:   # cylindrical dish, deepest down the middle of the key
            z -= DISH * (1 - cx * cx)
        v.co = Vector((cx * hw, yf + (yb - yf) * s, z))
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    for poly in me.polygons: poly.use_smooth = True
    ob = bpy.data.objects.new(name, me); scene.collection.objects.link(ob)
    ob.location = (x_left + U * units / 2, row * U, LIFT)
    bev = ob.modifiers.new('bevel', 'BEVEL')
    bev.width = 0.0009; bev.segments = 5; bev.limit_method = 'ANGLE'; bev.angle_limit = math.radians(35)
    bev.harden_normals = True
    me.materials.append(mat)
    return ob

rows = [
    [('Ctrl', 1.25, mat_ctrl), ('Super', 1.25, mat_super), ('Alt', 1.25, mat_alt), ('Space', 6.25, None), ('AltGr', 1.25, None), ('Fn', 1.25, None)],
    [('Shift', 2.25, None)] + [(k, 1, None) for k in 'ZXCVBNM,./'],
    [('Caps', 1.75, None)] + [(k, 1, None) for k in 'ASDFGHJKL;\''],
    [('Tab', 1.5, None)] + [(k, 1, None) for k in 'QWERTYUIOP[]'],
    [(k, 1, None) for k in '`1234567890-='] + [('Back', 2, None)],
    [('Esc', 1, None)] + [(f'F{i}', 1, None) for i in range(1, 13)],
]
for r, keys in enumerate(rows):
    x = 0.0
    for name, units, mat in keys:
        keycap(f'{name}_{r}', units, x, r, mat or mat_key)
        x += units * U

# ---------------------------------------------------------------- case, plate, desk
def box(name, x0, x1, y0, y1, z0, z1, mat, bevel):
    bpy.ops.mesh.primitive_cube_add(size=1)
    ob = bpy.context.active_object; ob.name = name
    ob.scale = (x1 - x0, y1 - y0, z1 - z0)
    ob.location = ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
    bpy.ops.object.transform_apply(scale=True)
    b = ob.modifiers.new('bevel', 'BEVEL'); b.width = bevel; b.segments = 8; b.harden_normals = True
    for poly in ob.data.polygons: poly.use_smooth = True
    ob.data.materials.append(mat)
    return ob

box('case', -0.011, 15.5 * U, -U / 2 - 0.011, 5.5 * U + 0.011, -0.021, 0.0, mat_plate, 0.003)
bpy.ops.mesh.primitive_plane_add(size=4, location=(0.2, 0.2, -0.021))
bpy.context.active_object.data.materials.append(mat_desk)

# ---------------------------------------------------------------- camera
target = Vector((2.5 * U - U * 0.625 + 0.0, 0.0, LIFT + 0.007))   # centre of the Super key top
target.x = 1.25 * U + 0.625 * U
cam_data = bpy.data.cameras.new('cam')
cam_data.lens = float(os.environ.get('LENS', '70'))
cam_data.sensor_width = 36
cam_data.dof.use_dof = True
cam_data.dof.aperture_fstop = float(os.environ.get('FSTOP', '3.2'))
cam = bpy.data.objects.new('cam', cam_data); scene.collection.objects.link(cam); scene.camera = cam
az, el, dist = math.radians(float(os.environ.get('AZ', '-28'))), math.radians(float(os.environ.get('EL', '24'))), float(os.environ.get('DIST', '0.30'))
cam.location = target + Vector((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el))) * dist
cam.rotation_euler = (target - cam.location).to_track_quat('-Z', 'Y').to_euler()
cam_data.dof.focus_distance = (target - cam.location).length
cam_data.shift_x = float(os.environ.get('SHIFT_X', '-0.12'))
cam_data.shift_y = float(os.environ.get('SHIFT_Y', '0.02'))

# ---------------------------------------------------------------- lights
def area(name, loc, size, power, color, aim=target, shape='RECTANGLE'):
    ld = bpy.data.lights.new(name, 'AREA'); ld.shape = shape
    ld.size, ld.size_y = size
    ld.energy = power; ld.color = color
    ob = bpy.data.objects.new(name, ld); scene.collection.objects.link(ob)
    ob.location = loc
    ob.rotation_euler = (aim - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    return ob

K = float(os.environ.get('KEY', '1'))
area('key', target + Vector((-0.10, 0.22, 0.34)), (0.45, 0.25), 22 * K, (1.0, 0.93, 0.84))
area('rim', target + Vector((0.14, 0.30, 0.05)), (0.70, 0.04), 14 * K, (0.86, 0.92, 1.0))
area('fill', target + Vector((-0.35, -0.30, 0.18)), (0.6, 0.6), float(os.environ.get('FILL', '0.8')) * K, (0.80, 0.88, 1.0))
area('warm', target + Vector((0.30, -0.05, 0.10)), (0.20, 0.20), 2.5 * K, (1.0, 0.42, 0.12))

os.makedirs(os.path.dirname(OUT), exist_ok=True)
scene.render.filepath = OUT
bpy.ops.render.render(write_still=True)
print('WROTE', OUT)
