# CtrlAltLinux recipes. Run `ujust` to see them alongside Bazzite's.

# Install (or finish installing) CtrlAltLinux's default apps from Flathub
[group('CtrlAltLinux')]
ctrlaltlinux-apps:
    sudo /usr/libexec/ctrlaltlinux-flatpaks

# Copy the orange MangoHud overlay preset into your account
[group('CtrlAltLinux')]
ctrlaltlinux-overlay:
    #!/usr/bin/bash
    mkdir -p ~/.config/MangoHud
    if [[ -f ~/.config/MangoHud/MangoHud.conf ]]; then
        cp ~/.config/MangoHud/MangoHud.conf ~/.config/MangoHud/MangoHud.conf.bak
        echo "Your old config is saved as ~/.config/MangoHud/MangoHud.conf.bak"
    fi
    cp /etc/skel/.config/MangoHud/MangoHud.conf ~/.config/MangoHud/MangoHud.conf
    echo "Overlay preset installed. Add 'mangohud %command%' to a game's Steam launch options."
