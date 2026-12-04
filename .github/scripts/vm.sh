# Helpers for the QEMU boot tests in build-disk.yml. Source it: . .github/scripts/vm.sh
# The VM runs headless; the monitor socket takes screenshots and types keys.

QMON=/tmp/qmon.sock
SHOTS="${SHOTS:-${PWD}/shots}"

vm_setup() {
    sudo apt-get update -y
    sudo apt-get install -y qemu-system-x86 qemu-utils ovmf socat xorriso imagemagick
    echo 'KERNEL=="kvm", GROUP="kvm", MODE="0666", OPTIONS+="static_node=kvm"' |
        sudo tee /etc/udev/rules.d/99-kvm4all.rules
    sudo udevadm control --reload-rules
    sudo udevadm trigger --name-match=kvm
    ls -la /dev/kvm
    OVMF_CODE="$(ls /usr/share/OVMF/OVMF_CODE_4M.fd /usr/share/OVMF/OVMF_CODE.fd 2>/dev/null | head -n1)"
    OVMF_VARS="$(ls /usr/share/OVMF/OVMF_VARS_4M.fd /usr/share/OVMF/OVMF_VARS.fd 2>/dev/null | head -n1)"
    mkdir -p "${SHOTS}"
}

# vm_start <uefi vars file> [extra qemu args...]
vm_start() {
    local vars="$1"
    shift
    rm -f "${QMON}" /tmp/qemu.pid
    qemu-system-x86_64 -enable-kvm -machine q35 -cpu host -smp 4 -m 8G \
        -drive if=pflash,format=raw,readonly=on,file="${OVMF_CODE}" \
        -drive if=pflash,format=raw,file="${vars}" \
        -device virtio-vga,xres=1920,yres=1080 -display none \
        -netdev user,id=n0 -device virtio-net-pci,netdev=n0 \
        -monitor unix:"${QMON}",server,nowait \
        -pidfile /tmp/qemu.pid -daemonize "$@"
}

vm_running() { [[ -f /tmp/qemu.pid ]] && kill -0 "$(cat /tmp/qemu.pid)" 2>/dev/null; }
mon() { echo "$1" | socat - UNIX-CONNECT:"${QMON}" >/dev/null 2>&1 || true; }
shot() { mon "screendump ${SHOTS}/$1.png -f png"; }
vm_stop() {
    mon "quit"
    sleep 3
}

# Types plain text into the VM (US key positions). Not traced, so passwords stay out of logs.
typestr() {
    local s="$1" i ch k xt=0
    [[ $- == *x* ]] && xt=1
    { set +x; } 2>/dev/null
    for ((i = 0; i < ${#s}; i++)); do
        ch="${s:i:1}"
        case "${ch}" in
            ' ') k=spc ;; '/') k=slash ;; ';') k=semicolon ;; '-') k=minus ;;
            '.') k=dot ;; '&') k=shift-7 ;; '_') k=shift-minus ;;
            [A-Z]) k="shift-${ch,,}" ;; *) k="${ch}" ;;
        esac
        mon "sendkey ${k}"
        sleep 0.08
    done
    if ((xt)); then set -x; fi
}

# screen_lit <png>: true if the picture isn't a dark, text-only screen. A text console
# averages about 0.002 brightness, the login screen about 0.25.
screen_lit() {
    local m
    m="$(convert "$1" -colorspace Gray -format '%[fx:mean]' info: 2>/dev/null || echo 0)"
    echo "screen brightness ${m}"
    awk -v m="${m}" 'BEGIN { exit !(m > 0.05) }'
}

# desktop_check <password> <shot prefix>
# From the login screen: sign in, then capture the desktop, a terminal (Ctrl+Alt+T) running
# fastfetch and printing the kernel command line, and the About page.
# Fails without typing anything if no graphical login screen shows up within a minute, so
# the password never lands on a text console where it would show in the screenshots.
desktop_check() {
    local pw="$1" p="$2" t lit=0
    for t in 1 2 3 4 5 6; do
        shot "${p}login"
        sleep 1
        if screen_lit "${SHOTS}/${p}login.png"; then
            lit=1
            break
        fi
        sleep 9
    done
    if ((lit == 0)); then
        echo "::error::no graphical login screen came up, so the test didn't sign in"
        return 1
    fi
    typestr "${pw}"
    mon "sendkey ret"
    for t in $(seq -w 10 10 120); do
        sleep 10
        shot "${p}desktop-${t}s"
    done
    mon "sendkey ctrl-alt-t"
    sleep 20
    shot "${p}terminal-open"
    typestr "clear; cat /proc/cmdline; fastfetch"
    mon "sendkey ret"
    sleep 10
    shot "${p}terminal-fastfetch"
    typestr "kinfocenter &"
    mon "sendkey ret"
    sleep 25
    shot "${p}about"
}
