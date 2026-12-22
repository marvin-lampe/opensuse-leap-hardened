# Ansible

The server setup from this repository as code: roles for openSUSE Leap 16 / SLES 16,
tested on a fresh VM before they touch production.

**Status:** `base` role, firewall and SELinux (`suse.linux_system_roles`) done. Next:
an own role for sshd hardening (the SUSE collection only ships the SSH *client* role),
then own roles for notifications, backup and monitoring.

## Layout

```
ansible.cfg
.ansible-lint                  # lint profile: production
collections/requirements.yml   # documents the collections used; on ctrl they come from the Leap packages, not Galaxy
inventories/lab/               # public lab inventory (libvirt default network)
inventories/prod.example/      # structure of a real inventory, example values only
inventories/prod/              # real hosts – not in the repository (.gitignore)
lab/                           # cloud-init seed examples + VM creation script
playbooks/site.yml             # base, then suse.linux_system_roles.firewall and .selinux
roles/base/                    # zypper policy, packages, time, os-update + rebootmgr
```

## Lab

Two KVM/libvirt VMs from the openSUSE Leap 16.1 Minimal VM (Cloud) image,
provisioned with cloud-init from a NoCloud seed ISO (`lab/create-vms.sh`):

- `ctrl` – control node: `ansible`, `ansible-lint` and `ansible-linux-system-roles`
  from the Leap 16.1 repositories
- `node1` – target, reset to a snapshot taken right after cloud-init before every full test

Ansible connects as a dedicated `ansible` user with its own key and sudo;
host keys are verified, not ignored.

After the first boot, once SSH works (cloud-init done), on the libvirt host:

```
virsh net-update default add ip-dhcp-host "<host mac='…' name='node1' ip='…'/>" --live --config   # per VM, keeps addresses stable
virsh snapshot-create-as node1 fresh       # clean state for every full test; virsh snapshot-revert node1 fresh
```

Gotcha: if Docker runs on the libvirt host, it sets the iptables FORWARD policy to
DROP and the VMs get DHCP but no internet. Allow `virbr0` in the `DOCKER-USER` chain.

## Test loop

```
ansible-lint
ansible-playbook playbooks/site.yml --check --diff
ansible-playbook playbooks/site.yml                # applies the changes
ansible-playbook playbooks/site.yml                # must report changed=0
```

On a fresh VM, `--check` cannot enable units of packages that check mode did not
install; the roles ignore exactly these errors, and only in check mode.

## Why the control node runs openSUSE Leap, not the workstation's own Ansible

The playbooks are developed on an Arch-based workstation, but they are run from
a dedicated openSUSE Leap 16.1 control node. Arch ships the newest upstream
Ansible and community collections; enterprise SUSE and RHEL environments run
the vendor-supported stack instead: Ansible from the distribution (`ansible`,
`ansible-core`) and the vendor's Linux System Roles (`suse.linux_system_roles`
on SLES 16, `redhat.rhel_system_roles` on RHEL). Running from a Leap control node
means the playbooks use the same module versions, Python version and system roles
a SLES 16 admin host would use. The roles are tested on Leap 16.1 only, not yet on SLES.
