# borg_server

Receiving side of an append-only borg backup:

- system user with `/bin/sh` (sshd runs the forced command through the user's shell),
  home, `.ssh` and repository at 0700
- `.ssh` outside `/home` labelled `ssh_home_t` through `suse.linux_system_roles.selinux`,
  otherwise sshd refuses to read `authorized_keys`
- every client key restricted to
  `command="/usr/bin/borg serve --append-only --restrict-to-path <repo>",restrict,from="<client>"`

Clients that are not managed by the same Ansible run are listed in
`borg_server_authorized_keys`. `borg compact` stays a manual job on this side,
after checking that nothing was deleted maliciously.

## Freeing space: `borg compact`

`borg prune` from an append-only client only marks archives as deleted; the
space is freed when `borg compact` runs on this host, directly on the repository
path (not through the forced command, so no extra key is involved). There is
deliberately no timer: a compromised client can prune every archive, and an
automatic compact would make that deletion final. Monthly, on this host:

```
sudo -H -u borg-incoming borg list /var/lib/borg-incoming/repo      # expected archives still there?
sudo -H -u borg-incoming borg compact /var/lib/borg-incoming/repo
```

Run borg as the repository's owner, not as root: files root creates in the
repository would lock the borg user out of its own repository.
