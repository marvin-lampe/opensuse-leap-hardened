#!/bin/bash
# Installs a lab VM unattended from the openSUSE Leap 16.1 installer ISO with Agama,
# the same installer and default storage proposal as the production server.
# Run as your user on the libvirt host (sudo is used where needed):
#   ./install-vm.sh <name> [mac]        e.g. ./install-vm.sh node1 52:54:00:12:34:56
# Needs: lab/agama/profile.json (from profile.json.example; AGAMA_PROFILE=<file> for another one), the installer ISO
# (LEAP_ISO, default ~/Downloads/Leap-16.1-offline-installer-x86_64.install.iso), xorriso.
# The profile reaches the installer on a small second CD-ROM labelled AGAMA
# (inst.auto=label://AGAMA/profile.json): no network service on the host.
# Prints a one-time root password for the installer's live system (SSH/web UI for debugging).
set -euo pipefail
die() { echo "install-vm: $*" >&2; exit 1; }

vm=${1:?usage: ./install-vm.sh <name> [mac]}
mac=${2:-}
iso=${LEAP_ISO:-$HOME/Downloads/Leap-16.1-offline-installer-x86_64.install.iso}
here=$(cd "$(dirname "$0")" && pwd)
profile=${AGAMA_PROFILE:-$here/agama/profile.json}
images=/var/lib/libvirt/images
profile_iso=$images/$vm-agama-profile.iso

[ "$(id -u)" -ne 0 ] || die "run as your user, not as root"
[ -r "$iso" ] || die "installer ISO not found: $iso (set LEAP_ISO)"
[ -f "$profile" ] || die "$profile missing: copy agama/profile.json.example and fill in key and hash"
! grep -qE '@(SSH_PUBLIC_KEY|PASSWORD_HASH)@' "$profile" || die "placeholders left in $profile"
command -v xorriso >/dev/null || die "xorriso missing"
! sudo virsh dominfo "$vm" >/dev/null 2>&1 || die "VM $vm exists; remove it first:
  sudo virsh destroy $vm; sudo virsh undefine $vm --remove-all-storage --snapshots-metadata"

# installer ISO and its kernel/initrd where qemu can read them (once per ISO)
iso_name=$(basename "$iso")
sudo test -f "$images/$iso_name" || sudo cp "$iso" "$images/$iso_name"
boot=/var/lib/libvirt/boot/${iso_name%.iso}
if ! sudo test -f "$boot/initrd"; then
  sudo install -d "$boot"
  for f in linux initrd; do
    sudo xorriso -osirrox on -indev "$images/$iso_name" -extract "/boot/x86_64/loader/$f" "$boot/$f" 2>/dev/null
  done
  sudo test -f "$boot/initrd" || die "could not extract kernel/initrd from $iso_name"
fi

# this VM's profile on a small ISO labelled AGAMA; removed again after the installation
work=$(mktemp -d)
trap 'rm -rf "$work"; sudo rm -f "$profile_iso"' EXIT
sed "s/@HOSTNAME@/$vm/" "$profile" > "$work/profile.json"
sudo xorriso -as mkisofs -quiet -o "$profile_iso" -V AGAMA -J -R "$work" 2>/dev/null
sudo test -s "$profile_iso" || die "could not build $profile_iso"

lp=$(openssl rand -hex 12)
# no commas inside kernel_args: virt-install splits sub-options at commas
args="live.password=$lp inst.auto=label://AGAMA/profile.json inst.finish=poweroff console=tty0 console=ttyS0"
install="kernel=$boot/linux,initrd=$boot/initrd,kernel_args=$args,kernel_args_overwrite=yes"
net="network=default"
if [ -n "$mac" ]; then net="$net,mac=$mac"; fi

echo "Installer live root password (this run only): $lp"
echo "Installing $vm (VNC on 127.0.0.1, serial: sudo virsh console $vm). The VM powers off when done."
sudo virt-install --name "$vm" --memory 4096 --vcpus 4 --cpu host-passthrough --osinfo linux2022 \
  --disk "$images/$vm.qcow2,size=30,format=qcow2,bus=virtio" \
  --disk "$images/$iso_name,device=cdrom,readonly=on" \
  --disk "$profile_iso,device=cdrom,readonly=on" \
  --network "$net" --graphics vnc,listen=127.0.0.1 \
  --install "$install" \
  --noautoconsole --noreboot --wait -1

# detach both CD-ROMs so the VM always boots from its disk (the profile ISO is deleted on exit)
sudo virsh domblklist "$vm" --details | awk '$2=="cdrom" {print $3}' | while read -r cd; do
  sudo virsh change-media "$vm" "$cd" --eject --config >/dev/null
done

echo
echo "$vm installed and shut off. Next:"
echo "  sudo virsh start $vm; accept and compare its host key, run lab-prepare.yml, then take the 'fresh' snapshot while it is shut off"
