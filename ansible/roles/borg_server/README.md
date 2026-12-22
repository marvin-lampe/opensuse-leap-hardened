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
