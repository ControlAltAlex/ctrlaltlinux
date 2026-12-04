# CtrlAltLinux

![CtrlAltLinux wallpaper: the >_ key sits where Super lives, between Ctrl and Alt](art/preview.jpg)

My own Linux OS. It's a gaming desktop built on [Bazzite](https://bazzite.gg) (KDE Plasma, NVIDIA
open drivers for RTX 20-series and newer, Steam, Proton, HDR, Sunshine), with my branding and defaults
on top. GitHub rebuilds it every day from the latest Bazzite, so it gets every update Bazzite does.

## What's different from Bazzite

- **Name**: CtrlAltLinux on the boot menu, the About page and in `fastfetch`. The hostname defaults to `ctrlaltlinux`.
- **Wallpaper**: a Cycles render of a keyboard corner where the Super key wears the `>_` mark,
  sitting between Ctrl and Alt. It's on the desktop, the login screen and the lock screen.
  Source: [`art/wallpaper.py`](art/wallpaper.py).
- **Orange accent** (`#FF5500`) across KDE and GTK apps. Selected text is dark on orange, because white on orange is hard to read.
- **Boot splash and login splash** use the CtrlAltLinux lockup and the `>_` tile.
- **Start button** shows the `>_` tile.
- **Terminal logo**: `fastfetch` prints the `>_` tile in orange.
- **Apps on first boot**: Bazzite's usual set plus OBS Studio, Discord and Heroic Games Launcher.
- **Performance overlay**: an orange MangoHud preset for new accounts. Turn it on per game with the Steam
  launch option `mangohud %command%`, and toggle it in game with Right Shift + F12.
- **`ujust` recipes**: `ujust ctrlaltlinux-apps` and `ujust ctrlaltlinux-overlay`.

Everything is in [`build_files/build.sh`](build_files/build.sh) and [`system_files/`](system_files).

## Install

Put it on its own drive. Don't install it over the Windows drive.

### Recommended: Bazzite's installer, then switch

Bazzite's installer sets up Secure Boot for the NVIDIA driver and preloads the apps offline, so it's the smoothest route on real hardware.

1. Download Bazzite from [bazzite.gg](https://bazzite.gg/#image-picker). Pick **Desktop**, **NVIDIA (RTX series)** and **KDE**, then install it.
2. Open a terminal and run:

   ```bash
   sudo bootc switch ghcr.io/controlaltalex/ctrlaltlinux:latest
   systemctl reboot
   ```

3. On an existing account, run `ujust ctrlaltlinux-overlay` to get the overlay preset.

### The CtrlAltLinux ISO

Open **Actions → Build disk images**, open the latest successful run and download **CtrlAltLinux-ISO**
(you need to be signed in to GitHub). Flash it to a USB stick with [Fedora Media Writer](https://fedoraproject.org/workstation/download)
or Rufus (use DD mode), then boot from it.

Secure Boot: after installing, run `ujust enroll-secure-boot-key` and reboot. On the blue screen, choose
*Enroll MOK* and type the password `universalblue`. If you skip this, the NVIDIA driver won't load. The other option is to turn Secure Boot off in the BIOS.

## Updates, rollback, going back

- Updates install in the background, the same way they do on Bazzite. You can also run `ujust update`.
- If an update breaks something, pick the previous entry in the boot menu, or run `sudo bootc rollback`.
- To go back to stock Bazzite: `sudo bootc switch ghcr.io/ublue-os/bazzite-nvidia-open:stable`

## Building

Every push to `main` builds the image and publishes it to `ghcr.io/controlaltalex/ctrlaltlinux`.
To make the ISO, run **Build disk images** by hand. The same run boots a VM disk in QEMU and saves
screenshots of the boot as the `boot-test-screenshots` artifact.

To redo the artwork on Windows, run `node art/make-art.mjs` for the legends, logo and splash, then
`blender -b --factory-startup -P art/wallpaper.py -- 3840 512 art/build/wallpaper-3840.png` with
`EXPOSURE=-3`. Copy the result to `system_files/usr/share/wallpapers/CtrlAltLinux/contents/images/3840x2160.png`.

Image signing is optional. To turn it on, add a cosign private key as the `SIGNING_SECRET` repo secret
(see the [Universal Blue image template](https://github.com/ublue-os/image-template#step-2a-creating-a-cosign-key)).

## Credits

Built on [Bazzite](https://github.com/ublue-os/bazzite) and the
[Universal Blue image template](https://github.com/ublue-os/image-template) (Apache-2.0). Please send
problems with CtrlAltLinux here, not to the Bazzite team.
