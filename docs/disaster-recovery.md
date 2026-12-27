# Disaster recovery

If the VPS is lost (provider failure, compromise, a broken disk), a new one is built from three
things, none of which live on the VPS:

| What | Where it lives |
|---|---|
| Installer profile, playbooks, roles | this repository ([`ansible/`](../ansible/)) |
| Real values and secrets | the private inventory with ansible-vault, on the control node and in its own git repository on the home server |
| Data | the borg repository on the home server (append-only), its **passphrase** and an export of its key in a password manager |

The repository uses `repokey` encryption: the key is stored in the repository, encrypted with the
passphrase. The passphrase in the password manager is the one thing without which nothing can be
restored; the key export is the reserve in case the key block in the repository is ever damaged.

## The drill (27 December 2026)

The whole procedure was run against a lab VM (`dr1`) while the production server kept running,
untouched. `dr1` got the production inventory with a few overrides, so that a copy of production
could not act as production:

- **a throwaway WireGuard key** instead of the server's own (the tunnel comes up, but no peer
  knows it)
- **no notifications**: no push, no mail; the mail relay points to a host that cannot exist, so
  anything Nextcloud sends stays in the local queue (it stayed empty)
- **the nightly backup** points to an address from TEST-NET-1, so the copy can never write into
  the real repository
- **Nextcloud** gets `has_internet_connection = false` after the restore: no app store, no push
  notifications to real phones
- **read access** to the real repository through a temporary SSH key on the home server, restricted
  like the server's own (`restrict`, `from=` the workstation's address, forced
  `borg serve --append-only --restrict-to-path`), removed after the drill

No browser test against the copy: a hosts entry pointing the Nextcloud name at the copy would also
send the Nextcloud **sync client** on that machine there. It would see a restored instance (new data
fingerprint, last night's state) and start conflict handling, and again on the way back. `occ` and
`curl` cover the same checks without that risk.

### Times

| Step | Duration |
|---|---|
| Agama install from the production profile | 2.5 min |
| `site.yml` on the empty server (123 changes) | 7.4 min |
| `playbooks/restore.yml`: archive from the home server, database import | 0.9 min |
| `site.yml` again (HTTPS from the restored certificates, Nextcloud timers) | 5.3 min |
| **from empty disk to running server** | **about 16 min** (plus about a minute of boot time) |

Data: 1.3 GB in 34 202 files in the Nextcloud data directory.

### Checks

- all four HTTPS names answer with the **restored Let's Encrypt certificates**, verified (`curl`
  without `-k`, `ssl_verify_result` 0)
- both static sites: the same SHA-256 as the production sites
- Nextcloud: `installed: true`, same version, all accounts; data directory and `oc_filecache`
  identical to production (files, size, rows)
- no SELinux denials, an empty mail queue
- a second check run on the rebuilt server: `changed=0`
- [`tools/gap-report.sh`](../tools/gap-report.sh) on both servers, `diff`: what remains differs on
  purpose (notifications off), by hardware (interface names), or by installer run (patterns,
  presets). Nothing that was set up by hand is missing

### What the drill found

Before the drill, the gap report on production showed what a rebuild would not have recreated:

- **the admin account and two sudoers files** existed only on the server, made by hand. The
  rebuilt server would have had every service and nobody to log in as. → role
  [`admin_users`](../ansible/roles/admin_users/): account, groups, keys, password hash from the
  vault
- **packages installed by hand** (one of them `kitty-terminfo`, without which the admin's terminal
  is unusable over SSH) → into the inventory
- **a plaintext admin password and backup files** in root's home → password manager, deleted
- **the borg key export** only on the server itself, the one place where it is useless after a
  loss → checked that the repository uses `repokey`, export and passphrase in the password manager

During the lab test and the drill:

- **The restore order.** The first version put Nextcloud into maintenance mode before the database
  import. `occ` cannot start against an empty database (it reads its app configuration first), so
  the restore failed on the lab VM. Maintenance mode is not needed: nothing uses the instance
  during a restore (DNS still points elsewhere, the Nextcloud timers stay off until the next
  `site.yml` run).
- **Role defaults are not visible outside the role.** A lab value built from `borg_client`'s
  default failed in `restore.yml`, which does not include that role.
- **btrfs maintenance:** a fresh installation runs the maintenance timers with their built-in
  schedules until `btrfsmaintenance-refresh` applies `/etc/sysconfig/btrfsmaintenance`, which it
  only does when that file changes. The production server had it applied, the rebuild did not. →
  the `base` role runs the refresh once.
- **The installer's medium** stays registered as repository `Installation` → removed by `base`.
- Left as it is: `openSUSE-build-key-import.timer` is enabled on production and disabled on a fresh
  16.1 installation, a vendor preset that differs because production was upgraded from 16.0.

Operator notes: start `ssh-keyscan` only once sshd answers (a loop until it returns a key); keys
with a passphrase must be in the agent before Ansible runs (it cannot ask, and the connection just
closes); give `virsh` the connection explicitly (`-c qemu:///system`), as a normal user it
otherwise talks to the per-user session and finds no VMs.

## Runbook: a real loss

Assumes the control node and the home server are fine (if the home server is lost too, the
borg repository is gone: that case needs a second off-site copy, which this setup does not have).

1. **New VPS.** Mount the Leap 16.1 offline installer ISO through the provider's console and
   install with Agama. Unattended with
   [`profile-production.json.example`](../ansible/lab/agama/profile-production.json.example) where
   the provider allows a second ISO (`inst.auto=label://AGAMA/profile.json`), otherwise
   interactively with the same choices: user `ansible` with its key, its password = the become
   password from the vault, `/etc/sudoers.d/50-ansible` as in the profile. Set the provider's
   network configuration if it is not DHCP.
2. **DNS.** A/AAAA records of all names to the new addresses (low TTL beforehand helps).
3. **First run, directly.** The usual path through the home server and the tunnel does not exist
   yet: `ansible-playbook playbooks/site.yml -e ansible_host=<new public IP>` (an address instead
   of the SSH alias, so the jump host configured for the alias is not used). It brings up WireGuard
   with the server's own key from the vault. On the home server, re-activate the tunnel connection
   so it resolves the endpoint name again.
4. **Restore key.** On the home server, a temporary line in the borg user's `authorized_keys`, the
   same restrictions as the server's own key and `from=` the tunnel address.
5. **Restore.** `playbooks/restore.yml -e restore_target=<host>` with the repository over the
   tunnel, the temporary key and, compared to the drill, more paths: `srv`, `etc/letsencrypt`,
   `root/db-dump`, `home`, `etc/ssh` (the old host keys: fingerprints known everywhere stay
   valid) and `root/.ssh` (the backup's own key: the next nightly backup works without touching
   the home server again). Restart sshd for the old host key.
6. **`site.yml` again**, now through the tunnel as always. Then the checks from the drill, a
   browser login, and expect sync clients to report that the server was restored from a backup.
7. **Afterwards.** Remove the temporary key on the home server. The home server's own off-site
   copy lived on the old VPS: initialise a new repository and let its next backup run. Rotate
   whatever may have leaked if the loss was a compromise (passwords in the vault, the WireGuard
   pre-shared key, the backup key).

## Secrets into the vault without displaying them

The passwords the restore depends on (database, Valkey, the admin account's hash) were taken from
the running server into the vault without ever appearing on a screen:

1. the vault password is read with `read -rs` into a file in a `mktemp -d` directory (mode 0700)
2. `ansible -m fetch` copies the file holding the secret into that directory
3. `sed` or `perl` extracts the value into a shell variable; only its length and a character check
   are printed
4. the value reaches `perl`, which quotes it for YAML, through an environment variable, not as an
   argument (arguments are visible in the process list)
5. the decrypted vault goes to the same directory, the new line is appended,
   `ansible-vault encrypt --output` writes it back; the count of `vault_` lines must rise by one
6. `shred -u` on everything in the directory

A secret that was printed anyway (a masking `sed` that missed part of it, a `cat` of the wrong file)
is treated as exposed and replaced, not just deleted.

To repeat the drill: [`tools/gap-report.sh`](../tools/gap-report.sh) on production first (does
the code still cover everything?), then the drill as above, then the report on the rebuild and a
`diff`.
