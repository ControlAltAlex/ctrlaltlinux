#!/bin/bash
# CtrlAltLinux image build. Runs inside the container build, on top of Bazzite
# (KDE, NVIDIA open drivers). Everything here is branding and defaults: the parts of
# Bazzite that keep the system updating, booting and gaming are left alone.

set -ouex pipefail

NAME="CtrlAltLinux"
ORANGE_RGB="255,85,0"
INK_RGB="10,12,8"
SHARE=/usr/share/ctrlaltlinux

# Repo files (wallpaper, logos, app list, services, overlay preset) go straight into /.
cp -avf "/ctx/system_files"/. /

### 1. Name ---------------------------------------------------------------------------
# ID stays "bazzite" on purpose: Bazzite's updater, ujust and fix-up scripts check it.
sed -i \
    -e "s/^NAME=.*/NAME=\"${NAME}\"/" \
    -e "s/^PRETTY_NAME=.*/PRETTY_NAME=\"${NAME}\"/" \
    -e "s/^DEFAULT_HOSTNAME=.*/DEFAULT_HOSTNAME=\"ctrlaltlinux\"/" \
    -e "s|^HOME_URL=.*|HOME_URL=\"https://ctrlaltalex.com\"|" \
    -e "s|^BUG_REPORT_URL=.*|BUG_REPORT_URL=\"https://github.com/ControlAltAlex/ctrlaltlinux/issues\"|" \
    -e "s/^ANSI_COLOR=.*/ANSI_COLOR=\"0;38;2;255;85;0\"/" \
    -e "s/^BOOTLOADER_NAME=\"Bazzite/BOOTLOADER_NAME=\"${NAME}/" \
    /usr/lib/os-release
sed -i "s/^Bazzite/${NAME}/" /etc/system-release || true
cat /usr/lib/os-release

### 2. Wallpaper: desktop, login screen, lock screen ----------------------------------
WALL_PNG=/usr/share/wallpapers/CtrlAltLinux/contents/images/3840x2160.png
WALL_JXL=/usr/share/wallpapers/ctrlaltlinux.jxl
REMOVE_JXL_UTILS=0
if ! rpm -q libjxl-utils; then
    dnf5 -y install libjxl-utils
    REMOVE_JXL_UTILS=1
fi
cjxl -d 0.5 -e 7 "${WALL_PNG}" "${WALL_JXL}"
if [[ "${REMOVE_JXL_UTILS}" == 1 ]]; then
    dnf5 -y remove libjxl-utils
fi
ln -sf "${WALL_JXL}" /usr/share/backgrounds/default.jxl
ln -sf "${WALL_JXL}" /usr/share/backgrounds/default-dark.jxl
# Bazzite points its look-and-feel, login and lock screen at convergence.jxl; repoint them.
{ grep -rlI 'convergence\.jxl' /usr/share/plasma /usr/lib/plasmalogin /etc/xdg /usr/share/kde-settings 2>/dev/null || true; } |
    while read -r f; do
        sed -i "s#/usr/share/wallpapers/convergence\.jxl#${WALL_JXL}#g" "$f"
        echo "wallpaper repointed in $f"
    done
# Anything left that still names a stock wallpaper, for the build log.
grep -rnI -E 'convergence|backgrounds/default' /usr/share/plasma /usr/lib/plasmalogin /etc/xdg 2>/dev/null | head -20 || true

### 3. Orange accent ------------------------------------------------------------------
# Plasma applies the look-and-feel's colour scheme on first login, which overrides
# /etc/xdg/kdeglobals, so the orange goes into those scheme files (and the panel theme's
# colours) as well. Selected text goes dark on orange (white fails contrast).
paint_orange() {
    local KW=(kwriteconfig6 --file "$1")
    "${KW[@]}" --group General --key AccentColor "${ORANGE_RGB}"
    "${KW[@]}" --group General --key LastUsedCustomAccentColor "${ORANGE_RGB}"
    for group in Button View Window Complementary Header Tooltip Selection; do
        "${KW[@]}" --group "Colors:${group}" --key DecorationFocus "${ORANGE_RGB}"
        "${KW[@]}" --group "Colors:${group}" --key DecorationHover "${ORANGE_RGB}"
    done
    "${KW[@]}" --group Colors:Selection --key BackgroundNormal "${ORANGE_RGB}"
    "${KW[@]}" --group Colors:Selection --key BackgroundAlternate "204,68,0"
    "${KW[@]}" --group Colors:Selection --key ForegroundNormal "${INK_RGB}"
    "${KW[@]}" --group Colors:Selection --key ForegroundActive "${INK_RGB}"
    "${KW[@]}" --group Colors:View --key ForegroundLink "${ORANGE_RGB}"
    echo "painted orange: $1"
}
paint_orange /etc/xdg/kdeglobals
ls /usr/share/color-schemes/
for defaults in /usr/share/plasma/look-and-feel/*/contents/defaults; do
    scheme="$(kreadconfig6 --file "${defaults}" --group kdeglobals --group General --key ColorScheme)"
    theme="$(kreadconfig6 --file "${defaults}" --group plasmarc --group Theme --key name)"
    echo "${defaults}: ColorScheme=${scheme} Theme=${theme}"
    if [[ -n "${scheme}" && -f "/usr/share/color-schemes/${scheme}.colors" ]]; then
        paint_orange "/usr/share/color-schemes/${scheme}.colors"
    fi
    if [[ -n "${theme}" && -f "/usr/share/plasma/desktoptheme/${theme}/colors" ]]; then
        paint_orange "/usr/share/plasma/desktoptheme/${theme}/colors"
    fi
done
# Breeze schemes too, in case someone switches back to stock KDE looks.
for f in /usr/share/color-schemes/BreezeDark.colors /usr/share/color-schemes/BreezeClassic.colors; do
    [[ -f "$f" ]] && paint_orange "$f"
done
# GTK / libadwaita apps follow GNOME's accent key; Bazzite's terminal logo reads it too.
cat > /usr/share/glib-2.0/schemas/zz3-ctrlaltlinux.gschema.override <<'EOF'
[org.gnome.desktop.interface]
accent-color='orange'
EOF
glib-compile-schemas /usr/share/glib-2.0/schemas

### 4. Boot splash and login splash ---------------------------------------------------
cp -f "${SHARE}/watermark.png" /usr/share/plymouth/themes/spinner/watermark.png
plymouth-set-default-theme || true
SPLASH_SVGZ="$(mktemp)"
gzip -9 -c "${SHARE}/logo-mark.svg" > "${SPLASH_SVGZ}"
find /usr/share/plasma/look-and-feel -path '*/splash/images/bazzite_logo.svgz' -print \
    -exec cp -f "${SPLASH_SVGZ}" {} \;
rm -f "${SPLASH_SVGZ}"

### 5. Start button shows the >_ mark -------------------------------------------------
cat >> /usr/share/plasma/layout-templates/org.kde.plasma.desktop.defaultPanel/contents/layout.js <<'EOF'

// CtrlAltLinux: the >_ mark on the application launcher
for (const p of panels()) {
    for (const w of p.widgets()) {
        if (w.type === "org.kde.plasma.kickoff" || w.type === "org.kde.plasma.kicker") {
            w.currentConfigGroup = ["General"];
            w.writeConfig("icon", "/usr/share/ctrlaltlinux/logo-mark.svg");
            w.reloadConfig();
        }
    }
}
EOF

### 6. Terminal logo (fastfetch) ------------------------------------------------------
cp -f "${SHARE}/fastfetch-logo.txt" /usr/share/ublue-os/bazzite/logo.txt
sed -i \
    -e 's/"light_blue"/"38;2;255;85;0"/g' \
    -e 's/"magenta"/"38;2;255;85;0"/g' \
    -e 's/"1": "94"/"1": "38;2;255;85;0"/' \
    /usr/share/ublue-os/bazzite/fastfetch.jsonc
# Bazzite tints the logo from the accent key set above; make its "orange" the brand orange.
sed -i 's/38;2;237;91;0/38;2;255;85;0/' /usr/libexec/bazzite-bling-fastfetch || true

### 7. First-boot apps and ujust recipes ----------------------------------------------
systemctl enable ctrlaltlinux-flatpaks.service
if [[ -f /usr/share/ublue-os/justfile ]] && ! grep -q '60-custom.just' /usr/share/ublue-os/justfile; then
    echo 'import? "/usr/share/ublue-os/just/60-custom.just"' >> /usr/share/ublue-os/justfile
fi
grep -n 'custom' /usr/share/ublue-os/justfile || true

### 8. Rebuild the initramfs so the new boot splash is in it --------------------------
# Same steps Bazzite uses (build_files/build-initramfs.sh upstream).
QUALIFIED_KERNEL="$(dnf5 repoquery --installed --queryformat='%{evr}.%{arch}' kernel | tail -n1)"
INITRAMFS="/usr/lib/modules/${QUALIFIED_KERNEL}/initramfs.img"
OS_RELEASE=/usr/lib/os-release
TMP_OS_RELEASE="$(mktemp)"
cp "${OS_RELEASE}" "${TMP_OS_RELEASE}"
sed -Ei -e '/^((OSTREE_)?(IMAGE_)?VERSION|PRETTY_NAME|BUILD_ID|BOOTLOADER_NAME|IMAGE_ID)=/d' "${OS_RELEASE}"
DRACUT_NO_XATTR=1 /usr/bin/dracut \
    --no-hostonly \
    --kver "${QUALIFIED_KERNEL}" \
    --reproducible \
    --add fido2 \
    -f "${INITRAMFS}"
cp "${TMP_OS_RELEASE}" "${OS_RELEASE}"
rm -f "${TMP_OS_RELEASE}"
chmod 0600 "${INITRAMFS}"
