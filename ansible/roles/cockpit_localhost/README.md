# cockpit_localhost

Cockpit web console bound to localhost only, reached through an SSH tunnel:

```
ssh -L 9090:127.0.0.1:9090 <host>    # then https://localhost:9090
```

- socket drop-in `cockpit.socket.d/50-localhost.conf`: `ListenStream=` (resets the vendor list),
  then `ListenStream=127.0.0.1:9090`
- packages and service through `suse.linux_system_roles.cockpit`, with an explicit package list
  instead of its `default` set (which adds machines, packagekit, podman and subscriptions)
- the firewall stays with the firewall role (cockpit disabled in `public`); the SUSE role's
  firewall and SELinux management stay off
- `cockpit-firewalld` (Cockpit's firewall page) is removed: its `posttrans` script runs
  `firewall-cmd --permanent --add-service=cockpit` on every install **and update**, so each update
  reopened the port in `public` until the next Ansible run. Reported as
  [boo#1297685](https://bugzilla.opensuse.org/show_bug.cgi?id=1297685), reproduced on Leap 16.1 and
  SLES 16.1 and confirmed by SUSE. The firewall is managed by the firewall
  role anyway; nothing requires the package (`cockpit` only recommends it, and the `base` role
  installs no recommends)
- **own file name on purpose:** the SUSE role deletes `cockpit.socket.d/listen.conf` whenever
  `cockpit_port` is not set – exactly the name a hand-made localhost binding usually has. This role
  writes its own file first, so the socket is never restarted without the binding
- at the end the role checks with `ss` that the port listens on `127.0.0.1` only and fails
  otherwise (read-only, also in check mode)

Login is PAM (password, not the SSH key); "administrative access" is sudo. `root` is in
`/etc/cockpit/disallowed-users` (package default).
