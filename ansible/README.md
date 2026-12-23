# Ansible

The server setup from this repository as code: roles for openSUSE Leap 16 / SLES 16,
tested on a fresh VM before they touch production.

**Status:** `base`, firewall and SELinux (`suse.linux_system_roles`) and the own roles `sshd_hardening` (the SUSE collection only ships the SSH *client* role), `notifications`, `kernel_mitigations`, `borg_server` and `borg_client` (with a restore smoke test) are done, and they manage the production server (every run after a `--check --diff`). Next: wireguard, postfix, cockpit.

## Layout

```
ansible.cfg
.ansible-lint                  # lint profile: production
collections/requirements.yml   # documents the collections used; on ctrl they come from the Leap packages, not Galaxy
inventories/lab/               # public lab inventory (libvirt default network)
inventories/prod.example/      # structure of a real inventory, example values only
inventories/prod/              # real hosts – not in the repository (.gitignore)
lab/                           # cloud-init seed examples + VM creation script
playbooks/site.yml             # base, firewall, selinux, sshd_hardening, notifications
playbooks/group_vars/vps.yml   # firewall rules and SELinux booleans shared by every inventory
roles/base/                    # zypper policy, packages, time, os-update + rebootmgr
roles/sshd_hardening/          # sshd drop-in, validated before sshd is reloaded
roles/notifications/           # failure alerts: OnFailure drop-ins, alert and notify scripts
roles/kernel_mitigations/      # blocked kernel modules as data, e.g. until a fixed kernel arrives
roles/borg_server/             # receiving side: restricted user, forced append-only borg serve
roles/borg_client/             # nightly backup: script, sandboxed units, key generated on the client
playbooks/restore-test.yml     # back up, extract the newest archive, compare with the live files
playbooks/lab-prepare.yml      # lab only: production kernel flavour and patch level before the snapshot
```

## Lab

Two KVM/libvirt VMs from the openSUSE Leap 16.1 Minimal VM (Cloud) image,
provisioned with cloud-init from a NoCloud seed ISO (`lab/create-vms.sh`):

- `ctrl` – control node: `ansible`, `ansible-lint` and `ansible-linux-system-roles`
  from the Leap 16.1 repositories
- `node1` – target, reset to a snapshot taken right after cloud-init before every full test
- `backup1` – second target, plays the home server: backups run in both directions between `node1` and `backup1`

Ansible connects as a dedicated `ansible` user with its own key and sudo;
host keys are verified, not ignored.

After the first boot, once SSH works (cloud-init done), on the libvirt host:

```
virsh net-update default add ip-dhcp-host "<host mac='…' name='node1' ip='…'/>" --live --config   # per VM, keeps addresses stable
virsh shutdown node1; sleep 30; virsh domstate node1   # "virsh shutdown" only asks the VM to shut down: wait for "shut off"
virsh snapshot-create-as node1 fresh                   # while shut off: a revert then boots with the host's clock
virsh snapshot-revert node1 fresh && virsh start node1        # clean state for every full test
```

Do the same for `backup1`. Reset both VMs before a full test: the backup roles need both ends.

Control node setup on `ctrl`:

```
sudo zypper in ansible ansible-lint ansible-linux-system-roles git
# put the lab key at ~/.ssh/ansible_lab, then for every target:
k=$(mktemp)                        # private temp file (0600), not a fixed name in /tmp
ssh-keyscan -t ed25519 node1 > "$k"            # then the same for backup1
ssh-keygen -lf "$k"                # compare with the fingerprint seen on the libvirt host's console or first login
cat "$k" >> ~/.ssh/known_hosts && rm "$k"
cd <clone>/ansible && ansible all -m ping
```

Lab secrets (the borg repository passphrase) live in `inventories/lab/group_vars/all/vault.yml`,
encrypted with a lab-only vault id. The password file stays outside the repository:

```
(umask 077; openssl rand -base64 32 > ~/.vault-pass-lab)
echo "export ANSIBLE_VAULT_IDENTITY_LIST=lab@$HOME/.vault-pass-lab" >> ~/.bashrc && . ~/.bashrc
cd inventories/lab/group_vars/all && cp vault.yml.example vault.yml && vi vault.yml
ansible-vault encrypt --encrypt-vault-id lab vault.yml
```

Before the first `fresh` snapshot, give the test VMs the production kernel and patch level
(the cloud image ships `kernel-default-base`, a subset without modules such as `tls`):

```
ansible-playbook playbooks/lab-prepare.yml      # refuses to run against any other inventory
# then on the libvirt host, per VM:
virsh shutdown node1; sleep 30; virsh domstate node1                 # must say "shut off" before the snapshot
virsh snapshot-delete node1 fresh && virsh snapshot-create-as node1 fresh
```

Gotcha: if Docker runs on the libvirt host, it sets the iptables FORWARD policy to
DROP and the VMs get DHCP but no internet. Allow `virbr0` in the `DOCKER-USER` chain.

## Test loop

```
ansible-lint
ansible-playbook playbooks/site.yml                # applies the changes
ansible-playbook playbooks/site.yml                # must report changed=0
ansible-playbook playbooks/restore-test.yml        # smoke test: back up, extract two /etc paths, compare
```

Check mode (`ansible-playbook playbooks/site.yml --check --diff`) is for hosts that are already configured, for example production before a change: it shows exactly what a run would change. On a fresh VM it stops in the vendor firewall role, which needs the firewalld tools that check mode does not install. The own roles ignore the matching errors (units of packages not installed yet), but only in check mode.

## Why the control node runs openSUSE Leap, not the workstation's own Ansible

The playbooks are developed on an Arch-based workstation, but they are run from
a dedicated openSUSE Leap 16.1 control node. Arch ships the newest upstream
Ansible and community collections; enterprise SUSE and RHEL environments run
the vendor-supported stack instead: Ansible from the distribution (`ansible`,
`ansible-core`) and the vendor's Linux System Roles (`suse.linux_system_roles`
on SLES 16, `redhat.rhel_system_roles` on RHEL). Running from a Leap control node
means the playbooks use the same module versions, Python version and system roles
a SLES 16 admin host would use. The roles are tested on Leap 16.1 only, not yet on SLES.
