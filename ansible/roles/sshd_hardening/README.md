# sshd_hardening

Writes `/etc/ssh/sshd_config.d/10-hardening.conf` from `sshd_hardening_options`
(see `defaults/main.yml`): key-only login, no root login, fewer auth attempts,
no X11 forwarding. Crypto settings stay with SUSE's crypto-policies drop-in in
`/usr/etc/ssh/sshd_config.d/`. The SUSE Linux System Roles only ship an SSH
*client* role, so the server side is an own role.

Two safety nets against locking yourself out: the template is only placed if
`sshd -t` accepts it, and a handler checks the complete configuration again
before sshd is reloaded.
