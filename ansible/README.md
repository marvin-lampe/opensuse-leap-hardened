# Ansible

The server setup from this repository as code: roles for openSUSE Leap 16 / SLES 16,
tested on a fresh VM before they touch production.

**Status:** `base`, firewall and SELinux (`suse.linux_system_roles`) and the own roles `sshd_hardening` (the SUSE collection only ships the SSH *client* role), `notifications`, `kernel_mitigations`, `wireguard`, `mail_relay`, `cockpit_localhost`, `borg_server`, `borg_client` (with a restore smoke test), `borg_offsite`, `monitoring`, `admin_shell`, `admin_users` and the web stack (`mariadb`, `valkey`, `php_fpm`, `certbot`, `nginx`, `nextcloud`) manage the whole production server (every run after a `--check --diff`; the check reports no change). The disaster recovery drill rebuilt it from an empty disk with `site.yml` and `playbooks/restore.yml` in about 16 minutes: [`docs/disaster-recovery.md`](../docs/disaster-recovery.md).

## Layout

```
ansible.cfg
.ansible-lint                  # lint profile: production
collections/requirements.yml   # documents the collections used; on ctrl they come from the Leap packages, not Galaxy
inventories/lab/               # public lab inventory (libvirt default network)
inventories/prod.example/      # structure of a real inventory, example values only
inventories/prod/              # real hosts – not in the repository (.gitignore)
lab/                           # ctrl from the cloud image (create-vms.sh), targets with Agama (install-vm.sh, agama/)
playbooks/site.yml             # baseline, tunnel, mail relay and web console, web stack, backups in both directions, monitoring, admin shell
playbooks/group_vars/vps.yml   # firewall rules, SELinux booleans, tunnel and pattern values shared by every inventory
roles/base/                    # zypper policy, packages, time, os-update + rebootmgr
roles/admin_users/             # personal admin accounts (keys, password hash from the vault), sudoers drop-ins
roles/sshd_hardening/          # sshd drop-in, validated before sshd is reloaded
roles/notifications/           # failure alerts: OnFailure drop-ins, alert and notify scripts
roles/kernel_mitigations/      # kernel module blocks, lockdown, ConfusedTCP drop rule: mitigations as data
roles/wireguard/               # one tunnel as a NetworkManager keyfile, keys from the vault
roles/mail_relay/              # outbound-only postfix on localhost, relay with SMTP AUTH over verified TLS
roles/cockpit_localhost/       # Cockpit bound to localhost (SSH tunnel), packages via the SUSE role
roles/monitoring/              # morning report and a debounced home server watcher, sandboxed timers
roles/admin_shell/             # ble.sh pinned and system-wide, Neovim from the release with a weekly verified update
roles/mariadb/                 # MariaDB on localhost, one database and user per application
roles/valkey/                  # Valkey instances valkey@<name> on localhost with a password
roles/php_fpm/                 # one PHP-FPM pool per application, own user, Unix socket
roles/certbot/                 # Let's Encrypt via webroot, renewal timer, nginx reload; self-signed in the lab
roles/nginx/                   # base configuration, snippets, catch-all, static sites
roles/nextcloud/               # SELinux contexts, vhost, units, system config and apps via occ
roles/borg_server/             # receiving side: restricted user, forced append-only borg serve
roles/borg_client/             # nightly backup: script, sandboxed units, key generated on the client
roles/borg_offsite/            # third copy: daily when the off-site location is reachable, append-only, no prune
roles/borg_restore/            # disaster recovery: extract from borg, import databases, relabel (playbooks/restore.yml)
playbooks/restore-test.yml     # back up, extract the newest archive, compare with the live files
playbooks/restore.yml          # disaster recovery: restore data onto a server site.yml has set up
playbooks/lab-prepare.yml      # lab only: current patch level before the snapshot
```

## Lab

Three KVM/libvirt VMs:

- `ctrl` – control node from the openSUSE Leap 16.1 Minimal VM (Cloud) image, provisioned with
  cloud-init (`lab/create-vms.sh`): `ansible`, `ansible-lint` and `ansible-linux-system-roles`
  from the Leap 16.1 repositories
- `node1` – target, plays the VPS
- `backup1` – second target, plays the home server: backups run in both directions between `node1` and `backup1`

The targets are installed **like the production server**: from the Leap 16.1 installer ISO with
Agama, unattended from a profile (`lab/install-vm.sh`, `lab/agama/profile.json.example`). That gives
Agama's default storage proposal (Btrfs with subvolumes and snapper, swap), the full `kernel-default`,
NetworkManager, SELinux enforcing and no cloud-init. A cloud image differs in exactly these places
(its `kernel-default-base` lacks modules such as `tls`, no Btrfs/snapper, cloud-init), and a test is
only evidence where it matches production. The same profile is the first step of a disaster recovery:
fresh server from the profile, `site.yml`, restore from borg.

Ansible connects as a dedicated `ansible` user with its own key; host keys are verified, not ignored.

Install a target on the libvirt host, as your user (the MAC address keeps the DHCP reservation):

```
cp lab/agama/profile.json.example lab/agama/profile.json && chmod 600 lab/agama/profile.json   # git-ignored
k=$(cat ~/.ssh/ansible_lab.pub); h=$(openssl passwd -6 "$(openssl rand -base64 24)")        # random password: key login only
sed -i -e "s|@SSH_PUBLIC_KEY@|$k|" -e "s|@PASSWORD_HASH@|$h|" lab/agama/profile.json
lab/install-vm.sh node1 52:54:00:…      # about 6 minutes; the VM powers off when done
virsh net-update default add ip-dhcp-host "<host mac='…' name='node1' ip='…'/>" --live --config   # once per VM
```

`install-vm.sh` puts the profile on a small second CD-ROM labelled `AGAMA`
(`inst.auto=label://AGAMA/profile.json`, no network service on the host), boots the installer kernel
with `inst.finish=poweroff`, prints a one-time root password for the installer's live system (SSH or
web UI, for debugging), and afterwards ejects both CD-ROMs and deletes the profile ISO. The offline medium lacks the `documentation` pattern: patterns the installer cannot
provide come from `base_patterns` (role `base`).

After the control node setup below: bring the targets to the current patch level, then take the
snapshot while the VM is shut off:

```
ansible-playbook playbooks/lab-prepare.yml             # refuses to run against any other inventory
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
ssh-keygen -lf "$k"                # compare with ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub on the VM's console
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

Gotchas on the libvirt host:

- Docker sets the iptables FORWARD policy to DROP: the VMs get DHCP but no internet.
  Allow `virbr0` in the `DOCKER-USER` chain.
- NetworkManager: switching networking off (applet toggle, `nmcli networking off`) removes the
  addresses of bridges it only observes (`virbr0`, `docker0`), and switching it on does not restore
  them; the VMs then get no DHCP ("DHCP packet received on virbr0 which has no address").
  Keep NetworkManager away from them in `/etc/NetworkManager/conf.d/90-unmanaged-virt.conf`:

  ```
  [keyfile]
  unmanaged-devices=interface-name:virbr*;interface-name:vnet*;interface-name:docker*;interface-name:br-*;interface-name:veth*
  ```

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
