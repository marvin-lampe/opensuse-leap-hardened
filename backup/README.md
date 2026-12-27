# backup

vps backs up nightly to the home server; the home server sends its own system
configuration back to vps the same way. A third copy goes from vps to a PC at a different
place whenever that PC is switched on. All of them use the same pattern:

1. **Dedicated user** on the receiving side (`useradd -r -m -s /bin/sh`; `/bin/sh`,
   not `nologin`, because sshd runs the forced command through the user's shell).
2. **Restricted key** in `authorized_keys`: forced `borg serve --append-only
   --restrict-to-path …`, `restrict`, `from=` the tunnel address
   ([`authorized_keys.example`](authorized_keys.example)). Test: `ssh home-borg id`
   must print borg's usage text, not `uid=…`.
3. **Encrypted repository** (`borg init --encryption=repokey-blake2`), passphrase
   and exported key stored in a password manager and on paper outside the house
   ([`docs/disaster-recovery.md`](../docs/disaster-recovery.md#keys-on-paper)). Without the
   passphrase the backup is worthless.
4. **Script + timer**: now the Ansible roles [`borg_client`](../ansible/roles/borg_client/) (sending side) and [`borg_server`](../ansible/roles/borg_server/) (receiving side), with an automated restore smoke test (`ansible/playbooks/restore-test.yml`); the third copy is the role [`borg_offsite`](../ansible/roles/borg_offsite/).

Details that mattered:

- If the repository's parent directory belongs to another user, the borg user
  only needs the traverse right: `setfacl -m u:borg-vps:x /parent` (x = enter,
  r = list).
- A home directory outside `/home` on an SELinux system: `authorized_keys` gets
  `var_lib_t` and sshd refuses to read it →
  `semanage fcontext -a -t ssh_home_t '/var/lib/borg-incoming/\.ssh(/.*)?'` + `restorecon`.
- Opening a tunnel zone that is `drop` by design: exactly one rich rule, e.g.
  `rule family="ipv4" source address="10.10.10.2/32" service name="ssh" accept`.
- On the receiving side sshd can admit the borg user from one address only:
  `AllowUsers borg-incoming@10.10.10.1` in a drop-in (`AllowUsers` lines add up; check with
  `sshd -T | grep -i allowusers`).
- Pasting the key **fingerprint** (`SHA256:…`) instead of the `.pub` line gives
  "Permission denied (publickey)" with nothing useful in the server log.
- borg exit code 1 is a warning (a file changed while reading); scripts that
  run with `set -e` should still count it as success.
- Append-only mode never frees space: run `borg compact` (and occasionally
  `borg check`) on the receiving side, after verifying nothing was deleted
  maliciously.

Restore test:

```
d=$(mktemp -d) && cd "$d"
borg extract ::<archive> etc/nginx etc/ssh/sshd_config.d
diff -r etc/nginx /etc/nginx          # identical
cd / && rm -rf "$d"
```
