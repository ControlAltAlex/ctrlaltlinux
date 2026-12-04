#!/usr/bin/env bash
# End-to-end test of the CtrlAltLinux ISO, run on a GitHub runner with KVM.
#   iso-install-test.sh <iso> <password> <sha512-crypt hash of the password>
# 1. Boots the ISO the normal way and screenshots the boot menu and installer.
# 2. Installs it unattended onto a blank virtual disk (kickstart on an OEMDRV disc).
# 3. Boots the installed disk, screenshots the boot splash and login, signs in and checks
#    the desktop, terminal and About page.
set -uo pipefail

ISO="$1"
PW="$2"
HASH="$3"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=vm.sh
. "${HERE}/vm.sh"
vm_setup
set -x

# ---- 1. Normal boot: boot menu and installer --------------------------------------------
cp "${OVMF_VARS}" /tmp/vars-live.fd
vm_start /tmp/vars-live.fd -boot order=d -drive file="${ISO}",media=cdrom,readonly=on
for t in $(seq -w 5 5 180); do
    sleep 5
    shot "1-installer-${t}s"
done
vm_stop

# ---- 2. Unattended install ----------------------------------------------------------------
sudo mkdir -p /mnt/iso
sudo mount -o loop,ro "${ISO}" /mnt/iso
find /mnt/iso -maxdepth 2 | head -40
GRUBCFG="$(find /mnt/iso/EFI -iname grub.cfg | head -n1)"
cat "${GRUBCFG}"
KERNEL="$(find /mnt/iso -path '*pxeboot*' -name vmlinuz | head -n1)"
INITRD="$(find /mnt/iso -path '*pxeboot*' -name initrd.img | head -n1)"
cp "${KERNEL}" /tmp/vmlinuz
cp "${INITRD}" /tmp/initrd.img

# Kernel arguments of the first boot entry, minus the ones the test replaces.
ARGS="$(grep -m1 -E '^\s*linux(efi)?\s' "${GRUBCFG}" | sed -E 's/^\s*linux(efi)?\s+\S+\s*//')"
KSVAL="$(grep -oE 'inst\.ks=\S+' <<<"${ARGS}" | head -n1 || true)"
ARGS="$(sed -E 's/(^| )(inst\.ks|console|inst\.graphical)=?\S*//g; s/(^| )(quiet|rhgb)( |$)/ /g' <<<"${ARGS}")"
echo "installer args: ${ARGS}"

# The ISO's own kickstart (installs the embedded CtrlAltLinux image and sets the update
# source), with the interactive answers filled in.
KSFILE=""
if [[ -n "${KSVAL}" && -f "/mnt/iso/${KSVAL##*:}" ]]; then KSFILE="/mnt/iso/${KSVAL##*:}"; fi
if [[ -z "${KSFILE}" ]]; then KSFILE="$(find /mnt/iso -maxdepth 2 -name '*.ks' | head -n1)"; fi
mkdir -p /tmp/oemdrv
{
    echo "text"
    echo "lang en_GB.UTF-8"
    echo "keyboard us"
    echo "timezone Europe/London --utc"
    echo "ignoredisk --only-use=vda"
    echo "zerombr"
    echo "clearpart --all --initlabel --disklabel=gpt"
    echo "autopart --nohome"
    echo "rootpw --lock"
    echo "user --name=alex --groups=wheel --iscrypted --password=${HASH}"
    echo "poweroff"
    if [[ -n "${KSFILE}" ]]; then
        echo "# ---- from ${KSFILE#/mnt/iso}"
        grep -v -E '^\s*(text|graphical|cmdline|lang|keyboard|timezone|ignoredisk|zerombr|clearpart|autopart|reqpart|part|rootpw|user|reboot|poweroff|shutdown|halt)\b' "${KSFILE}"
    else
        echo "# ---- no kickstart on the ISO, using the embedded container directly"
        echo "ostreecontainer --url=/run/install/repo/container --transport=oci --no-signature-verification"
        echo "%post"
        echo "bootc switch --mutate-in-place --transport registry ghcr.io/controlaltalex/ctrlaltlinux:latest"
        echo "%end"
    fi
} > /tmp/oemdrv/ks.cfg
set +x
echo "---- kickstart used (password hash hidden) ----"
sed -E 's/--password=\S+/--password=<hidden>/' /tmp/oemdrv/ks.cfg
set -x
xorriso -as mkisofs -V OEMDRV -o /tmp/oemdrv.iso /tmp/oemdrv

# Put the target disk on whichever filesystem has the most room.
df -h / /mnt
TDIR="$(df --output=avail,target / /mnt | tail -n +2 | sort -rn | head -n1 | awk '{print $2}')/vmtest"
sudo mkdir -p "${TDIR}"
sudo chown "$(id -u):$(id -g)" "${TDIR}"
TARGET="${TDIR}/installed.qcow2"
qemu-img create -f qcow2 "${TARGET}" 80G

cp "${OVMF_VARS}" /tmp/vars-installed.fd
vm_start /tmp/vars-installed.fd -no-reboot \
    -kernel /tmp/vmlinuz -initrd /tmp/initrd.img \
    -append "${ARGS} inst.ks=hd:LABEL=OEMDRV:/ks.cfg inst.text" \
    -drive file="${ISO}",media=cdrom,readonly=on \
    -drive file=/tmp/oemdrv.iso,media=cdrom,readonly=on \
    -drive file="${TARGET}",if=virtio,format=qcow2
INSTALLED=0
for m in $(seq -w 1 60); do
    sleep 60
    if ! vm_running; then
        INSTALLED=1
        echo "installer powered off after ~${m} min"
        break
    fi
    shot "2-install-${m}m"
done
if [[ "${INSTALLED}" != 1 ]]; then
    shot "2-install-timeout"
    vm_stop
    echo "::error::the unattended install didn't finish within 60 minutes"
    exit 1
fi
sudo umount /mnt/iso
qemu-img info "${TARGET}"

# ---- 3. First boot of the installed system ------------------------------------------------
vm_start /tmp/vars-installed.fd -drive file="${TARGET}",if=virtio,format=qcow2
for t in $(seq -w 3 3 240); do
    sleep 3
    shot "3-first-boot-${t}s"
done
RESULT=0
desktop_check "${PW}" "3-installed-" || RESULT=1
vm_stop
ls -la "${SHOTS}"
exit "${RESULT}"
