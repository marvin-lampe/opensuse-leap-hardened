#!/bin/bash
# Creates the control node ctrl on a libvirt host from the openSUSE Leap 16.1 Minimal VM (Cloud) image.
# The targets node1 and backup1 are installed like production instead: lab/install-vm.sh (Agama).
# Copy lab/seed/user-data-<vm>.yaml.example to user-data-<vm>.yaml and insert your keys first.
# Usage: sudo ./create-vms.sh /path/to/Leap-16.1-Minimal-VM.x86_64-Cloud.qcow2
set -euo pipefail
img=${1:?usage: sudo ./create-vms.sh /path/to/Leap-16.1-Minimal-VM.x86_64-Cloud.qcow2}
d=/var/lib/libvirt/images
here=$(cd "$(dirname "$0")" && pwd)
[ -e "$d/leap161-base.qcow2" ] && { echo "leap161-base.qcow2 exists: remove the lab VMs and the base image first" >&2; exit 1; }
cp "$img" "$d/leap161-base.qcow2"
vm=ctrl; {
  seed=$(mktemp -d)
  cp "$here/seed/user-data-$vm.yaml" "$seed/user-data"
  printf 'instance-id: %s-1\nlocal-hostname: %s\n' "$vm" "$vm" > "$seed/meta-data"
  xorriso -as mkisofs -o "$d/seed-$vm.iso" -V cidata -J -R "$seed"
  rm -rf "$seed"
  qemu-img create -f qcow2 -F qcow2 -b "$d/leap161-base.qcow2" "$d/$vm.qcow2" 20G
  virt-install --name "$vm" --memory 2048 --vcpus 2 --osinfo linux2022 --import \
    --disk "$d/$vm.qcow2,bus=virtio" --disk "$d/seed-$vm.iso,device=cdrom" \
    --network network=default --graphics vnc,listen=127.0.0.1 --noautoconsole
}
