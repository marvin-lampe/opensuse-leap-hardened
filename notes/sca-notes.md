# SCA study notes

Written while building the server on openSUSE Leap 16.1. Leap 16.x is built from the
same sources as SLES 16.x, so most of this maps directly to the SUSE Certified
Administrator material. SELinux has its own page in [`../selinux/`](../selinux/).

## Release upgrade & Snapper

**Theory**
- `zypper up` = updates *within* a release. `zypper dup` = distribution upgrade (changes the release).
- `opensuse-migration-tool` = preferred way on Leap: swaps the repo definitions, then runs `zypper dup`. On SLES the equivalent is `zypper migration` (needs SCC registration).
- Btrfs + Snapper: every zypper transaction gets a pre/post snapshot → rollback possible. Root fs is mounted from `subvol=/@/.snapshots/1/snapshot`.
- Default subvolumes like `/srv`, `/var`, `/home`, `/opt` are **excluded** from root snapshots (a rollback doesn't wipe your data).

**Commands**
```
sudo zypper ref && sudo zypper up
sudo zypper in opensuse-migration-tool
sudo opensuse-migration-tool --dry-run
sudo opensuse-migration-tool          # pick Leap 16.1, NOT an enterprise target
# alternative: sudo zypper --releasever 16.1 dup
sudo snapper list
sudo snapper rollback <nr>
cat /etc/os-release
```

---

## Config layout: `/usr/etc` vs `/etc`, drop-ins

**Theory**
- SLES/Leap 16: vendor defaults live in `/usr/etc/…`, admin changes in `/etc/…` (UAPI.6 config spec / "hermetic /usr").
- Prefer **drop-in files** over editing the main file → package updates never overwrite local changes.
- sshd: **first** value read wins → the drop-in in `/etc/ssh/sshd_config.d/` is included *before* the vendor one in `/usr/etc/ssh/sshd_config.d/`.
- systemd: in a drop-in, an empty assignment (`ListenStream=`) **resets** the list before the new value is set.

**Drop-ins used**
| Purpose | File |
|---|---|
| SSH hardening | `/etc/ssh/sshd_config.d/10-hardening.conf` |
| zypper: no recommends | `/etc/zypp/zypp.conf.d/10-only-requires.conf` |
| PHP hardening (CLI + FPM) | `/etc/php8/conf.d/99-hardening.ini` |
| PHP for Nextcloud (CLI + FPM) | `/etc/php8/conf.d/30-nextcloud.ini` |
| nginx hardening | `/etc/nginx/conf.d/10-hardening.conf` |
| nginx UTF-8 | `/etc/nginx/conf.d/20-charset.conf` (`charset utf-8;`) |
| nginx security headers | `/etc/nginx/snippets/security-headers.conf` (included per 443 server block) |
| MariaDB | `/etc/my.cnf.d/10-local.cnf`, `/etc/my.cnf.d/20-nextcloud.cnf` |
| PHP-FPM socket dir | `/etc/systemd/system/php-fpm.service.d/runtime.conf` |
| Cockpit localhost only | `/etc/systemd/system/cockpit.socket.d/listen.conf` |

**Why it matters:** "Where do I change X so it survives an update?" is a classic exam question.

---

## Packages: zypper & rpm

```
zypper se -s <name>
sudo zypper in / rm --clean-deps <pkg>
sudo zypper -n in --dry-run <pkg>             # -n: non-interactive (needed with pipes)
zypper lr -d
zypper ps -s                                  # processes using deleted libraries
```
**Theory**
- **Leap 16: no separate update/backports repos**: updates arrive via `repo-oss`/`repo-non-oss`.
- `bp161` in a version = Backports (community) ↔ SUSE **Package Hub** on SLES. `160100` = core.
- Recommends: `solver.onlyRequires = true` (in a `zypp.conf.d` drop-in) → only hard dependencies. Install recommends explicitly with `zypper in --recommends`.
- `%config(noreplace)`: a modified config file survives updates, the new version arrives as `.rpmnew`. That's why the PHP default pool `www.conf` was *overwritten with a comment* instead of deleted (rpm would restore a missing file).
- Patterns (`zypper se -t pattern`) bundle packages: convenient, but less transparent.
- "Package not found" can mean the feature moved: PHP 8.5 has OPcache built in → no `php8-opcache`.

---

## systemd

**Timer + oneshot service (nvim updater example)**
```ini
# /etc/systemd/system/nvim-update.service
[Service]
Type=oneshot
ExecStart=/usr/local/sbin/nvim-update
ProtectSystem=strict
ReadWritePaths=/opt /usr/local/bin
ProtectHome=yes
PrivateTmp=yes
NoNewPrivileges=yes

# /etc/systemd/system/nvim-update.timer
[Timer]
OnCalendar=weekly
RandomizedDelaySec=1h
Persistent=true
[Install]
WantedBy=timers.target
```
```
sudo systemctl daemon-reload
sudo systemctl enable --now nvim-update.timer
systemctl list-timers
sudo journalctl -u nvim-update -n 20 --no-pager
systemctl status <unit>        # exit 3 = inactive, normal for a finished oneshot
```
**Theory**
- Socket activation: `cockpit.socket` listens, starts `cockpit.service` on demand.
- `RuntimeDirectory=` creates `/run/<name>` at service start (correct SELinux label, cleaned up on stop).
- Sandboxing options (`ProtectSystem`, `ProtectHome`, `PrivateTmp`, `NoNewPrivileges`); `Nice=` / `IOSchedulingClass=idle` for background jobs.
- Journal access without sudo: group `systemd-journal`.
- `ExecStartPre` that waits (e.g. for Xorg) hits the default 90 s start timeout → `TimeoutStartSec=infinity` in a drop-in.
- Template units: `valkey@nextcloud.service` = template `valkey@.service` with instance `nextcloud` (`%i` → reads `/etc/valkey/nextcloud.conf`).
- Interval timers: `OnBootSec=` + `OnUnitActiveSec=` (relative) vs `OnCalendar=` (wall clock).

---

## Cockpit (SLES 16 replaces YaST)

```
sudo zypper in cockpit cockpit-ws cockpit-ws-selinux cockpit-bridge cockpit-system \
  cockpit-selinux cockpit-networkmanager cockpit-firewalld cockpit-storaged \
  cockpit-snapshots cockpit-repos cockpit-bootloader
# /etc/systemd/system/cockpit.socket.d/listen.conf
[Socket]
ListenStream=
ListenStream=127.0.0.1:9090
sudo systemctl enable --now cockpit.socket
ss -tlnp | grep 9090
# from the workstation:
ssh -L 9090:127.0.0.1:9090 vps   → https://localhost:9090
```
- Default port 9090, PAM login (password, not SSH key), "administrative access" = sudo.
- SUSE-specific modules: snapshots (Snapper), repos, bootloader, the YaST replacements.
- `cockpit-ws-selinux` needed under enforcing.

---

## SSH hardening

```
# /etc/ssh/sshd_config.d/10-hardening.conf
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
AuthenticationMethods publickey
X11Forwarding no
MaxAuthTries 3
LoginGraceTime 30
```
```
sudo grep -n -i '^include' /etc/ssh/sshd_config   # drop-in dir must be included
sudo sshd -t                                     # syntax check
sudo sshd -T | grep -Ei 'passwordauth|kbdinteractive|permitroot|authenticationmethods|x11forwarding|maxauthtries|logingracetime'
sudo systemctl reload sshd                       # keeps existing sessions
ssh -o PubkeyAuthentication=no user@host         # must fail
```
- sshd uses the **first** value it reads → a drop-in in `/etc/ssh/sshd_config.d/` beats the vendor file in `/usr/etc/ssh/sshd_config.d/`.
- Always keep one session open while testing. A fresh Leap install may have sshd disabled.
- `MaxAuthTries 3` counts every key the client offers: with several keys in the agent, the right one must be among the first three, otherwise "Too many authentication failures". Pin the key per host (`IdentityFile` + `IdentitiesOnly yes` in `~/.ssh/config`) and check with `ssh -v host exit 2>&1 | grep -E "Offering|Authenticated"`.
- `LoginGraceTime 30` also runs while a key passphrase is typed; `X11Forwarding no` because the server has no GUI. `AllowTcpForwarding` stays on: Cockpit is reached through an SSH tunnel.
- Server options in the **client** file `/etc/ssh/ssh_config` (`AllowUsers`, `PermitRootLogin`) make every `ssh` call abort with "Bad configuration option".
- `Host` names in `~/.ssh/config` match case-sensitively.
- Pasted heredocs can get auto-indented so the closing `EOF` is never recognised → `printf`, `echo … | sudo tee`, or an editor.

---

## Firewall: firewalld + provider firewall

```
sudo firewall-cmd --get-active-zones
sudo firewall-cmd --list-all
sudo firewall-cmd --permanent --add-service=http --add-service=https
sudo firewall-cmd --permanent --remove-service=dhcpv6-client
sudo firewall-cmd --permanent --zone=drop --add-rich-rule='rule family="ipv4" source address="10.10.10.2/32" service name="ssh" accept'
sudo firewall-cmd --reload                       # --permanent only applies after reload
```
- Defense in depth: the provider's network firewall runs on the host in front of the VM and holds even if the VM is compromised. A port needs to be opened in both places; if something is unreachable, check both.
- Tunnel interfaces go into the `drop` zone; single exceptions as rich rules.
- On laptops, zones per NetworkManager connection (`nmcli connection modify <con> connection.zone home`): the same Wi-Fi card is closed on public networks and open at home.

---

## Automatic updates and reboots

```
sudo zypper in os-update rebootmgr
sudo systemctl enable --now rebootmgr.service os-update.timer
sudo rebootmgrctl set-strategy maint-window
sudo rebootmgrctl set-window 03:40 45m
```
- Overrides in `/etc/os-update.conf` (only changed variables). `UPDATE_CMD`: `auto` | `security` | `up` | `dup`.
- `rebootmgrctl set-strategy` / `set-window` write drop-ins: `/etc/rebootmgr/rebootmgr.conf.d/50-strategy.conf` (`strategy=maint-window`) and `50-maintenance-window.conf` (`window-start=*-*-* 03:40:00` is a systemd calendar expression, `window-duration=00:45` is hh:mm). Configuration management should write exactly these files.
- Services using replaced libraries are restarted; a reboot is only requested when needed (`zypper needs-rebooting` → exit 102).
- A run fails with "System management is locked" if someone runs zypper by hand at that moment; the next run retries.
- Night check: `journalctl --list-boots`, `rpm -qa --last | head`, `/var/log/zypp/history`, `snapper list`, `zypper ps -s`.
- TRIM: `lsblk --discard`, Btrfs `discard=async`, `fstrim.timer`.

---

## Web stack and TLS

- nginx: `conf.d/` = global `http {}` settings, `vhosts.d/*.conf` = one file per site, `nginx -t` before every reload.
- PHP 8.5: pools in `/etc/php8/fpm/php-fpm.d/`, ini drop-ins in `/etc/php8/conf.d/` (CLI + FPM). One pool per app with its own system user (`useradd -r -U -M -s /usr/sbin/nologin`) and a 0660 Unix socket instead of TCP.
- `%config(noreplace)`: a modified config file survives updates and the new version arrives as `.rpmnew`; deleting a packaged config makes rpm restore it → overwrite with a comment instead.
- certbot in webroot mode keeps the nginx config under your control; a deploy hook reloads nginx after renewal; `certbot renew --dry-run`.
- HSTS can't be revoked on the visitor side → the domain must always have a valid certificate. No `includeSubDomains` before every subdomain runs HTTPS.
- CAA record (`0 issue "letsencrypt.org"`) restricts which CA may issue certificates.

## Configuration as code (Ansible)

```
ansible-inventory --graph
ansible all -m ping
ansible-doc community.general.zypper
ansible-lint                                        # profile from .ansible-lint
ansible-playbook playbooks/site.yml --check --diff
ansible-playbook playbooks/site.yml                 # run twice: the second run must report changed=0
```
- Control node on Leap 16.1 with the distribution's packages: `ansible` (ansible-core plus community collections), `ansible-lint`, `ansible-linux-system-roles` (`suse.linux_system_roles`).
- SUSE's system roles cover firewall, selinux, postfix, timesync, systemd, sudo, journald, cockpit, aide and more. The `ssh` role configures the SSH *client*; sshd hardening needs an own role.
- Role defaults stay neutral, site values live in the inventory; hosts are grouped by function, not by name.
- Idempotency is the real test: a second run must change nothing.
- Host keys: `ssh-keyscan` and compare the fingerprint with one already trusted; never `host_key_checking = False`.

## Lessons learned

- **Temporary files:** use `mktemp -d` (mode 700) or `$XDG_RUNTIME_DIR` instead of writing straight to `/tmp`, where the default umask leaves files world-readable. Services with `PrivateTmp=` get their own `/tmp` anyway.
- **`mv` keeps SELinux labels:** after the Nextcloud updater moves files into place, run `restorecon -R`, otherwise the code stays writable for the web process.
- **nginx reload race:** `systemctl reload` returns before the new workers take over, so a test right after can still hit the old config. Wait a second or restart.
- **`ssh_config` is not `sshd_config`:** server options in the client file break every outgoing ssh call with "Bad configuration option".
- **Short-lived certificates:** some ACME setups renew every few days, so a fixed 14-day expiry warning fires immediately. Set thresholds per certificate type.
- **Pasting into a terminal:** a pager (`systemctl`, `journalctl`) or a password prompt swallows the following pasted lines. Use `--no-pager` and paste interactive commands one at a time.
- **Test sandbox options before writing the drop-in:** `systemd-run --wait --pipe -p CapabilityBoundingSet=… -p NoNewPrivileges=yes …` runs the risky commands with the same restrictions. A blocked check in a watch script would otherwise turn into a false alarm.
- **`NoNewPrivileges` breaks mail:** sendmail hands mail to the setgid helper postdrop. With `NoNewPrivileges=yes` the setgid bit and the SELinux transition are ignored, so mail fails quietly. `RestrictSUIDSGID` is fine: it only stops creating setuid files.
- **`PrivateTmp` and zypper under SELinux:** zypper labels its temp directory `rpm_var_cache_t`, which systemd may not remove when the unit ends. Result: an AVC and a leftover directory per run.
- **openSUSE postfix and SASL:** "No worthy mechs found" means the `cyrus-sasl-plain` package is missing.
- **App passwords:** some providers keep separate app passwords for mail and for DAV/ActiveSync. An SMTP-only password limits the damage if the server is compromised.
- **Hidden password prompts:** pasting into `read -s` or a password prompt can arrive truncated. Read the secret visibly once and check its length with `${#P}` before using it.
- **Provider snapshots freeze the VM:** the nightly backup at the provider freezes the filesystem through `qemu-guest-agent` (`guest-fsfreeze` / `guest-fsthaw` in the journal) for under a minute. Static pages still load, anything that writes (Nextcloud, database) hangs. A watch should confirm a problem over two runs before alerting; with a 2.5 min interval the alert delay stays at 2.5 to 5 min.
- **Check a sandboxed backup by file count:** borg skips unreadable files with a warning instead of failing. After tightening its unit, compare "Number of files" with the last normal run, not just the exit status.
- **Key exchange before keys:** recorded traffic can be decrypted later, a forged signature has to be used live. Check `ssh -v host exit 2>&1 | grep kex:` and `openssl s_client -groups X25519MLKEM768` first, rotate keys when both ends support the hybrid types.
- **WireGuard pre-shared key:** a symmetric PSK per tunnel protects against later decryption even if X25519 breaks. In a NetworkManager keyfile it goes below `[wireguard-peer.<pubkey>]` as `preshared-key=` plus `preshared-key-flags=0`. Compare `sha256sum` of the key on both sides instead of showing it; a fresh handshake already proves it matches.
- **Globs expand before sudo:** `sudo grep x /root-only-dir/*` passes the literal `*` because the shell, running as the user, cannot list the directory.
- **Hybrid SSH keys only from OpenSSH 10.6:** 10.4 and 10.5 shipped an experimental `ssh-mldsa44-ed25519@openssh.com` key type. 10.6 dropped the suffix, so those keys no longer work and must be regenerated or removed. New hybrid keys are generated only once the distribution ships 10.6.
- **Monitor every TLS endpoint:** a secondary endpoint served a hand-copied certificate that expired unnoticed for months. Every port that speaks TLS gets its own expiry check.
- **A down service is not an expired certificate:** if the TLS handshake fails, report "not reachable" instead of "expires soon", otherwise every maintenance window looks like a certificate problem.
- **Audit published ports:** a port forward to a container that has the Docker socket mounted is effectively root from the internet; mounting the socket `:ro` does not change that, the API stays fully usable.
- **`borg prune` needs `borg compact`:** since borg 1.2, prune only marks archives as deleted. In one repo about 40% of the space was data that was never freed.
- **Do not mirror a borg repo with `rclone sync`:** a sync copies damage or deletion to the second location. A second `borg create` into an append-only remote repo (`borg serve --append-only`) keeps an independent copy.
- **Rehearse the automatic update path:** the first automatic core patch failed with `Class "Phar" not found` because `php8-phar` is a separate package and had never been needed before. The updater stops before touching anything, and the failure mail named the cause.
- **OPcache outlives a code swap:** with `opcache.revalidate_freq=60`, PHP-FPM can serve old code for a minute after an update. Nextcloud then sees a newer version in `config.php` and logs a "downgrade attempt". Reload PHP-FPM right after the updater.
- **No caching header is not "no caching":** without `Cache-Control`, browsers guess a lifetime from `Last-Modified` and show outdated pages. For HTML, `expires epoch` via a `map` on the content type forces revalidation without the `add_header` inheritance trap.
- **An empty timer assignment resets every trigger:** `OnUnitActiveSec=` in a drop-in, meant to replace only the interval, also removes `OnBootSec=` from the main unit. The timer keeps running until the next reboot and then never starts again. Set `OnBootSec=` again after the reset and check with `systemctl show <timer> -p TimersMonotonic`.
- **A module can be in use without doing anything:** for "Dirty Wrap" (CVE-2026-145930) the fix was to block the `tls` kernel module (`install tls /bin/false` in `/etc/modprobe.d/`; a plain `blacklist` doesn't stop on-demand loading). `modprobe -r` failed silently because nginx's OpenSSL attached `tcp-ulp-tls` to every HTTPS connection (`ss -tinp`), although `/proc/net/tls_stat` showed no kTLS traffic at all. `ssl_conf_command Options -KTLS;` plus an nginx restart freed it. Check that a blocked module really can't load: `modprobe <module>` must fail.
- **Check mode can't see what it would install:** on a fresh host, `--check` fails at enabling units whose package was only "installed" in check mode. `ignore_errors: "{{ ansible_check_mode }}"` on those tasks and their handlers ignores exactly this case; ansible-lint accepts the form even at the `production` profile.
- **A lint profile is a file setting:** without `profile: production` in `.ansible-lint`, ansible-lint only reports the highest profile reached and still passes a weaker one.
- **Packaged collections vs. Galaxy:** `ansible-galaxy collection install -r requirements.yml` puts newer Galaxy versions in front of the distribution's collections. On a control node that should match SLES, the file only documents what is needed.
- **`virt-install --cloud-init` is an install phase:** when the guest reboots during first boot, libvirt powers it off and removes the seed CD; the next boot falls back to the interactive first-boot wizard. A permanently attached NoCloud seed ISO (volume label `cidata`) avoids that.
- **Docker breaks libvirt NAT:** Docker sets the iptables `FORWARD` policy to DROP, so VMs still get DHCP but no internet. Allow the libvirt bridge in the `DOCKER-USER` chain.
- **Secret scanners don't know your host names:** gitleaks finds keys and tokens, not internal names or addresses. Run it together with a `git grep` for your own terms, and remember that git hooks are not cloned to a new machine.
- **Firewall role without a reset:** `previous: replaced` makes the firewall role authoritative, but while it resets, new connections are rejected. On a web server, list explicitly what is open and what is removed (`state: disabled`) instead; check mode then shows the exact difference.
- **"Active" zone without an interface:** firewalld lists a zone as active as soon as an interface is bound to it by name, even if that interface does not exist (openSUSE's `docker` zone binds `docker0`). Check with `ip link` before assuming a service is running.
- **SELinux role: additive by default:** without the `*_purge` options, `suse.linux_system_roles.selinux` only adds booleans and file contexts. Purging would also remove changes made by package scriptlets. File contexts belong to the role that creates the paths, so each role calls the SELinux role with its own entries.
- **`known_hosts` is per name:** switching the inventory from an IP to a host name fails host key verification until the same key is added under the name. Compare the fingerprint before adding it.
- **Check mode needs the tools it would install:** on a host without firewalld, the firewall system role fails in check mode (`firewall-offline-cmd --version`, rc 2), because check mode does not install the package it would use to compare. Check runs are for configured hosts; a fresh VM is tested with the real run plus an idempotency run.
- **Secrets in a role:** a value like a push topic URL is written with `no_log: true` and `diff: false`; without `diff: false`, `--diff` prints the file content in plain text. The value itself comes from ansible-vault.
- **Idempotent marker files:** `file: state=touch` changes the timestamps on every run (never `changed=0`) unless `access_time: preserve` and `modification_time: preserve` are set.
- **Moving files into a role:** `git mv` keeps their history; the old directories point to the role instead of keeping a second copy that drifts.
- **Snapshots of a running VM restore its clock:** a revert brings back the RAM state, so the guest's time jumps back to the moment of the snapshot (here 32 minutes) and chrony only slews it slowly. Take test snapshots while the VM is shut off; the revert then boots with the host's clock.
- **Playbook group_vars win over inventory group_vars:** values in `playbooks/group_vars/<group>.yml` cannot be overridden from an inventory's `group_vars`. Shared settings go there with the differing values as variables (tunnel interface, peer) that each inventory sets.
- **Ad-hoc commands don't load `playbooks/group_vars`:** `ansible host -m debug -a var=…` shows such a variable as undefined. Check it inside a playbook from that directory; `changed=0` alone proves nothing if a variable silently became undefined.
- **group_vars file names must match the group:** Ansible loads `group_vars/vps.yml` or a directory `group_vars/vps/`; a file like `vps.vault.yml` is silently ignored. Secrets go into `group_vars/vps/vault.yml` next to `vars.yml`.
- **Guard destructive defaults:** a role that removes a file when its variable is empty will silently switch off alerts if an inventory lacks the value. An `assert` that only runs where the value is required stops the run instead.
- **`ReadWritePaths=` needs existing paths:** a sandboxed unit does not start if a listed path is missing, and on a fresh host the borg cache only appears after the first run. The `borg_client` role therefore creates every listed directory before the unit exists.
- **borg exit code 1 is a warning:** borg returns 1 when, for example, a file changed while it was read. Under `set -e` that would end the script with an error and trigger a failure alert for a usable archive. The role's script accepts `rc <= 1` and fails on 2 and higher.
- **A role must not replace a production key:** `community.crypto.openssh_keypair` with `regenerate: never` creates the key once and never touches an existing one.
- **Cross-host steps in the lab:** when both ends are managed by the same run, `delegate_to` lets the client role read the server's host key (`slurp`) and add its own public key on the server, without `ssh-keyscan` and trust on first use. In production the home server is not managed by Ansible, so both values come from the inventory.
- **Lab secrets:** a separate vault id (`lab@…`) with its own password file keeps lab secrets apart from production; `ANSIBLE_VAULT_IDENTITY_LIST` in the shell profile supplies it to every run, ad-hoc commands included.
- **Schedules must not overlap:** a reboot in the maintenance window stops a running backup; a unit stopped by systemd during shutdown usually does not count as failed, so no alert fires. Backup 03:10 (+ up to 15 min), reboot window from 03:40. An example inventory must follow the documented schedule, or whoever copies it copies the collision.
- **Name a test by what it proves:** the restore *smoke* test extracts two paths from `/etc` (backup, access, passphrase, extraction work). A full restore (database dump, application data, service check) is a separate drill.
- **`delegate_to` is evaluated before `when`:** a task with `delegate_to: "{{ var }}"` fails with "Empty hostname produced from delegate_to" even when its `when` is false. The lab always set the variable, so only the first check against production found it. Fix: put lab-only delegated tasks into a file loaded with `include_tasks` + `when` (a skipped include never loads its tasks). Lesson: every code path the example inventory promises needs a test, not only the lab path.
- **Mitigations as data:** a module block is an inventory entry (`kernel_mitigations_blocked_modules`), not a hand-made file. Closing it is a one-line change; the role removes its file when the list is empty and can report when the running kernel's changelog mentions the CVE (`rpm -qf /boot/vmlinuz-$(uname -r) --changelog`). A block only protects once the module is unloaded: if something still uses it, `ignore_errors` + `register` makes the task red and counts it as "ignored" in the recap without stopping the play.
- **Lab and production must run the same kernel flavour:** the Leap cloud image ships `kernel-default-base` (a module subset); `modprobe tls` failed there with "Module not found", so a test of the `tls` block would have passed for the wrong reason. `playbooks/lab-prepare.yml` replaces it with `kernel-default` (zypper `-name` removes in the same transaction), updates, reboots, and refuses to run outside the lab inventory. A test environment is only evidence where it matches production.
- **Unattended installation with Agama:** a JSON profile, passed as `inst.auto=<url>` on the installer kernel's command line; here on a second CD-ROM with volume label `AGAMA` (`label://AGAMA/profile.json`, no web server on the host; Agama also reads `http(s)`, `device:`, `usb:`, `hd:`) (`virt-install --install kernel=…,initrd=…,kernel_args=…` with the ISO attached as CD-ROM; the live initrd finds its root by the ISO label). `inst.finish=poweroff` ends with the VM off, ready for the snapshot. Check the profile against the schema of the Agama version **on the ISO** (read from the image: `unsquashfs` → `LiveOS/rootfs.img` → `rpm -qa 'agama*'`): Leap 16.1 = Agama 24, product id `openSUSE_Leap` (Agama 17 used `Leap_16.0`). No commas inside `kernel_args` (virt-install splits sub-options there). A `live.password=…` boot option gives SSH/web access to a stuck installer. Six minutes per VM from the offline ISO.
- **The offline medium is not the online repository:** pattern `documentation` was missing ("could not select pattern"), the installer then waits for input instead of installing. What the medium cannot provide goes into `base_patterns`, so production, lab and a reinstall converge on the same pattern set. `x86_64_v3` (libraries built for x86-64-v3) is not a fixed list entry: the role asks the dynamic loader (`/usr/lib64/ld-linux-x86-64.so.2 --help` → "x86-64-v3 (supported") and adds it only where the CPU supports it, so the repo stays correct on other CPUs.
- **NetworkManager and foreign bridges:** "networking off" deactivates bridges NetworkManager only observes ("external") and removes their addresses; "on" only restores its own connections. Symptom: `virbr0` up without an address, no DHCP for the VMs, `Cannot assign requested address`. Found via avahi's "Withdrawing address record" timestamps in the journal. Fix: `unmanaged-devices` for `virbr*`, `vnet*`, `docker*`, `br-*`, `veth*`.
- **WireGuard with NetworkManager as code:** neither `community.general.nmcli` nor the `nmcli` command can set WireGuard peers, so the role writes the keyfile itself (root, 0600; NetworkManager ignores keyfiles with other permissions). Reproduce NetworkManager's own format byte for byte (check with `wc -c` and `tail -c | od -c`) and leave out a "managed" header: then taking over a hand-made connection reports *unchanged*, and the tunnel the run travels through is not re-activated. Keep the existing UUID. `nmcli connection reload` only re-reads files; an active connection takes the new settings with `nmcli connection up`. Derive the public key on the host with `wg pubkey` (private key on stdin, `no_log`), never print the private key.
- **A handler that cuts its own connection:** re-activating the tunnel the run travels through can hang or break the task. Start the command detached (`async: 30`, `poll: 0`), then `wait_for_connection` (`delay`, `timeout`), then check the result in a normal task. One variable per shared value (tunnel zone, port): the NetworkManager keyfile and the firewall rules read the same one, so they cannot drift apart.
- **firewalld ships a `docker` zone** (`/usr/lib/firewalld/zones/docker.xml`, bound to `docker0`); `firewall-cmd --get-active-zones` can list it without Docker installed. Check `rpm -qf` on the zone file before "cleaning up" a leftover.
- **Taking over hand-made postfix:** `postconf -n` on the server, compared with `postconf -n` of a fresh install, shows exactly which keys were set by hand (on Leap 16.1 `inet_protocols = ipv4`, `disable_vrfy_command`, `smtpd_helo_required` are package defaults). `suse.linux_system_roles.postfix` compares each given key with `postconf` and runs `postconf -e` only for differences; on a change it adds a header to `main.cf` and keeps backups (`postfix_backup_multiple` defaults to a new timestamped copy each time). Its `postfix_files` forces mode 0640; a credentials file kept at 0600 is written by an own task.
- **Vendor roles can delete your files:** `suse.linux_system_roles.cockpit` removes `cockpit.socket.d/listen.conf` whenever `cockpit_port` is unset – the usual name of a hand-made localhost binding. Read the role's tasks before the first run; give own drop-ins their own names and write them before the vendor role runs. Verify the result instead of trusting it: `ss -Htln 'sport = :9090'` must show `127.0.0.1` only.
- **Masking secrets with `sed` fails silently:** `s/:[^:]+$/:***/` hides only the part after the *last* separator; a password that contains the separator is printed. Do not print secret files at all – show length (`wc -c`) or a hash, and take values over with `fetch` into a temp dir.
- **Package scripts can change the firewall:** `cockpit-firewalld` runs `firewall-cmd --permanent --add-service=cockpit` in its `posttrans` – on every install *and* update (an update runs the old `postun`, which removes the service, then the new `posttrans`, which adds it again). Found because a fresh lab VM needed two runs: run 1 installed the package after the firewall role, run 2 closed the port again. Find such scripts with `rpm -q --scripts --triggers <pkg> | grep -E 'add-service|firewall-offline-cmd'`; `rpm -q --last` dates the update that did it. Reported as boo#1297685 (confirmed by SUSE).
- **Taking over a script set up by hand:** fetch the deployed copy and `diff` it against the repo before writing the template. Here the watcher ran under another name and interval, and a check had been pasted into the wrong `elif` branch – it ran only when another certificate was about to expire. Make the name a variable instead of renaming on the server; turn repeated blocks into a list in the inventory, so nesting mistakes cannot happen again. Test the rendered script with stand-in commands on `PATH` (`ping`, `curl`, `openssl`, `timeout`) before it reaches a server.
- **Pin what you build from git:** ble.sh reports its commit in `_ble_init_version` (`grep` the installed `ble.sh`; it refuses to load in a non-interactive shell, so `$BLE_VERSION` from `bash -c` is empty). Resolve the short hash to the full one (`git rev-parse`) and pin that; `make install PREFIX=/usr/local` gives one system-wide copy for all users. shellcheck in pipefail mode: `cmd | grep -q` can fail when `grep` exits early and `cmd` gets SIGPIPE – use `grep -q … <<<"$(cmd)"`.
- **Static units are not enabled:** a unit without an `[Install]` section (here `valkey.target`) is `static`. Enabling it fails; it starts as a dependency of the units that need it. `systemctl is-enabled` shows `static`, and a role leaves such a unit alone.
- **Restore order: users, then data, then the application.** borg restores owners by name, not by number, and the numbers differ on a rebuilt host: `site.yml` creates users and packages first, the restore comes after. Nextcloud's `occ` needs its database, so `maintenance:mode --on` against an empty one fails (`oc_appconfig` missing): import the dump first, then talk to Nextcloud.
- **Settings that apply only on change:** `btrfsmaintenance-refresh` writes the scrub and balance schedule from `/etc/sysconfig/btrfsmaintenance` only when that file changes. A fresh install that has the right file from the start keeps the default schedule. Start the refresh service once, with `creates:` on the drop-in it writes (`/etc/systemd/system/btrfs-scrub.timer.d/schedule.conf`).
- **The installer leaves its medium behind:** after an install from the offline ISO, a repository named `Installation` points at the DVD. The base role removes it (`base_absent_repositories`).
- **Find what the code does not cover:** a report of what on a host differs from the package defaults, sorted and without dates ([`tools/gap-report.sh`](../tools/gap-report.sh)), turns "is everything in Ansible?" into a `diff` between original and rebuild. Every remaining line needs an explanation (installer, hardware, drill overrides).
- **Variable precedence:** role defaults are only visible in plays that include the role; play `vars` beat inventory variables, so anything an inventory should change belongs in role defaults; `host_vars` beat playbook `group_vars` (the way out for one differing host); a directory inventory parses every file in it, so no notes or backups there.
- **Two vault ids:** with a lab and a prod id available, `ansible-vault encrypt` refuses to guess: `--encrypt-vault-id prod`. The header line (`$ANSIBLE_VAULT;1.2;AES256;prod`) confirms it.
- **A locked key looks like a network error:** an SSH key with a passphrase that is not in the agent makes Ansible report UNREACHABLE, through a jump host as "Connection closed by UNKNOWN port 65535". Run `ssh-add -l` first. Commands sent to `/dev/null` hide exactly this kind of error.
- **Fresh VMs:** `ssh-keyscan` right after boot can run before sshd is up: `until ssh-keyscan <host> 2>/dev/null | grep -q ed25519; do sleep 5; done`. `virsh` as a normal user talks to the per-user session and finds no VMs: always `-c qemu:///system`.
- **A secret on the screen is a leaked secret:** a `cat` of the wrong file printed an admin password. It was replaced (generator of the password manager, `occ user:resetpassword`), not just deleted.
- **Several WireGuard peers on one interface:** each peer has its own key, pre-shared key and `allowed-ips`; the firewalld zone of the interface applies to all of them, so rules name source addresses. With `net.ipv4.ip_forward = 0` the host passes nothing between peers, even though the zone shows `forward: yes` (intra-zone forwarding).
- **`AllowUsers` adds up:** every `AllowUsers` line extends the list, also from a drop-in in `sshd_config.d/`, and `user@address` limits a user to one source address. `sshd -t` before the reload, `sshd -T | grep -i allowusers` to see the result.
- **An occasional backup target is not a failure:** for a machine that is mostly switched off, the script checks reachability first (`timeout 10 bash -c 'exec 3<>/dev/tcp/<host>/22'`) and exits 0 if it is off, makes at most one archive a day; an interrupted copy resumes from its last checkpoint (every 30 minutes) or starts again. A hard power-off of the target leaves a lock in the repository; borg cleared it by itself on the next run (tested with `virsh destroy`). An alert per run would fire every hour; what is worth a warning is the age of the last success (a stamp file after each copy, checked by the daily report). An error while the machine is reachable is real and alerts (`OnFailure=`); if it is gone after the error, it was switched off during the copy and the run counts as "off". `ServerAliveInterval` makes ssh notice that within minutes instead of waiting for the TCP timeout. The target accepts append-only writes and nothing prunes it: the repository grows by one deduplicated archive per day the machine was on.
- **Pasting into vim without bracketed paste:** when the terminal's terminfo is missing on the remote host (kitty over SSH), vim takes a paste as typing: autoindent stacks up and comment leaders continue, until the whole script is one comment. `cat > file`, paste, Ctrl-D takes it unchanged. And check a hash so that it stops the next command: `echo '<hash>  file' | sha256sum -c - && …`; `sha256sum file && …` only prints it.
- **`systemctl is-failed` exits non-zero for a healthy unit:** read the word it prints (`inactive`, `failed`), not the exit code.
- **CUPS keeps print jobs:** job files stay in `/var/spool/cups` for a day (for reprinting). After printing key material, `cancel -a -x` purges them.
- **Check handwritten secrets without showing them:** type them back from the paper: the vault must open with the vault password, and a comparison reports only "match" or "no match" for the borg passphrase.
- **Kernel lockdown, introduced step by step:** raise it at runtime first (`echo integrity > /sys/kernel/security/lockdown`; it can only go up, a reboot undoes it), run the host's jobs, then look for "is restricted" in `journalctl -k`. Only then the boot option, and a real reboot in the lab: `/proc/cmdline` must contain it and the kernel must say "locked down from command line" (not "from securityfs"). "hibernation is restricted" at every boot is expected. `integrity` rather than `confidentiality`: the latter also blocks perf, kprobes and BPF reads. Unsigned modules (DKMS, third-party KMPs) stop loading. It also restricts kexec to signed kernels, which matters for "fast reboot" ideas. A playbook run started seconds after the reboot failed once and passed a minute later: services were still starting.
- **Boot options the SUSE way:** `pbl` (package `update-bootloader`) abstracts grub2, grub2-bls and systemd-boot. `pbl --get-option lockdown` prints the current `lockdown=...` (nothing, rc 0, when unset); `--add-option` replaces an existing value; `--del-option` takes the name. But it only changes the default options: `pbl --config` writes them into the boot loader configuration (tested: `grub.cfg` unchanged until then). Editing `/etc/default/grub` directly would miss BLS systems, where the command line comes from `/etc/kernel/cmdline` even though `/etc/default/grub` still exists.
- **Handlers can be lost:** a notified handler only runs at the end of the play (or at `flush_handlers`). If the play stops earlier, it never runs, and the next run finds nothing to change, so nothing notifies it again. For a service restart that heals itself at the next restart or reboot; for a boot loader configuration it never does. So `pbl --config` is a task guarded by a marker file: written before the option changes, removed only by a successful `pbl --config` (`removes:` on the task), so an aborted run, a failing `pbl --config` or a reboot in between still ends with the rebuild. `flush_handlers` or a task right after would narrow the gap but not close it; `force_handlers = True` runs handlers after task failures (not after an interruption) and would change every handler in the repo.
- **The marker, tested by accident:** the lab's virtualization host froze (an unrelated GPU driver crash) right after the boot option had been set and the marker written. node1 came back with the option set, the marker present and the old boot loader configuration, so it booted without lockdown (`[none]`, nothing in `/proc/cmdline`). A handler would have been lost for good here. The check showed the pending rebuild as the only change; the run rebuilt the configuration and raised the level at runtime (`changed=2`), and after the next reboot `/proc/cmdline` had `lockdown=integrity` and the check was back at `changed=0`.
- **ConfusedTCP (CVE-2026-157840), a drop rule that vanished at boot:** an own nftables table at raw priority drops ICMPv4 errors quoting 127.0.0.6 until the 6.12 kernel has the fix. Tested with real packets: `nping` from the workstation (Leap 16.1 has no `nmap` package), 3 forged packets counted and dropped, 2 harmless ones passed. After a reboot the unit was `active` but the table was gone. `firewall-cmd --reload` and a firewalld restart left it alone; the audit log had no netfilter events at all. What found it: a temporary unit running `stdbuf -oL nft monitor tables` from early boot, then the journal around the `delete table` line. The culprit was aaa_base's `soft-reboot-cleanup.service`: `nft flush ruleset` on every boot (meant for soft reboots, when kernel state survives), and only when `nft` is installed. Fix: `After=soft-reboot-cleanup.service`, still `Before=network-pre.target`. `SoftRebootsCount` (systemd 257) is 0 after a normal boot, which is what an upstream fix could check.
- **NoNewPrivileges for nginx, PHP-FPM, MariaDB, Valkey (glibc CVE-2026-136270):** setuid programs no longer raise privileges, which closes the way from a compromised web service to root through local bugs. The role checks `NoNewPrivs` in `/proc/<MainPID>/status` and restarts only when it is 0, so no handler can be lost. Risk checked first: NoNewPrivileges can block SELinux domain transitions, but `httpd_t`, `mysqld_t` and `redis_t` stayed the same, 0 denials, Nextcloud working. Postfix left out on purpose: its `sendmail` needs the setgid `postdrop`; Nextcloud mails by SMTP to the local relay. On production a few seconds of downtime for the four restarts.
- **Counting denials:** `journalctl | grep -c "avc:  denied"` counts its own command line, which the journal logs for Ansible ad-hoc commands. `journalctl _TRANSPORT=audit` counts only real audit messages.
- **Check mode and derived actions:** a task that compares the live state with a file (checksum of the loaded table vs. the file) sees the *old* file in check mode, because the copy is not written there. So the check promised one change too few: the file, but not the reload the real run would do. Now a pending copy counts as a pending reload in check mode. `copy` returns no checksum in check mode, so its `changed` is the only signal. Tested both ways: a role update predicts the reload, a file edited by hand is restored without one.
- **Review the mitigation, not just the code:** the finder's rule for ConfusedTCP drops only "destination unreachable", but every ICMPv4 error type that quotes a packet reaches the vulnerable socket lookup. Widened to all five types, each tested with a forged packet.
- **Second bug report, boo#1297992 (aaa_base):** `soft-reboot-cleanup.service` flushes all nftables rules on every boot. Before filing: a minimal reproduction on a fresh VM without our roles, the patch tested on a normal boot (rules kept) and a soft reboot (stale rules still flushed), SLES 16.1 checked (same package, nftables installed by default there and on Leap), and the honest limit named (early units still lose rules after a soft reboot). The distribution's own nftables.service and firewalld are protected by an explicit `Before=` list in the unit; the report argues that a condition in the script covers every unit, a list cannot.
