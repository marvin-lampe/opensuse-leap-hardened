# valkey

Valkey (the BSD-licensed Redis fork) as systemd template instances `valkey@<name>`, one per application.

- each instance starts from the package example (`/etc/valkey/default.conf.example`, copied once,
  `root:valkey 0640`); the role manages only `bind` (localhost), `port`, `supervised systemd`,
  `daemonize no`, `requirepass` and the instance's own `pidfile`, `logfile` and `dir`. The example's
  `default` paths would clash as soon as a second instance runs
- the password is written without log or diff, unquoted: 16+ characters from `A-Z a-z 0-9 + / = _ -`
  (`openssl rand -base64 32`). It must equal the password the application uses (Nextcloud:
  `redis` → `password` in `config.php`, set by the nextcloud role from the same variable)
- `valkey@<name>.service` is enabled (`WantedBy=multi-user.target`). `valkey.target` is static and left alone: started by a run, it would count as a change again after every reboot

Check: `valkey-cli -p 6379 ping` answers `NOAUTH` – the password protection is active.

Here Valkey is a cache and lock store (`appendonly no`): after a restart it starts empty, and
Nextcloud rebuilds what it needs.

`valkey@.service.d/20-hardening.conf`: `NoNewPrivileges=yes`, so a compromised Valkey instance cannot become root
through setuid or setgid programs (such as with CVE-2026-136270 in glibc). Dropping privileges to
its own user is unaffected. The role checks the running process (`NoNewPrivs` in
`/proc/<MainPID>/status`) and restarts the service when it does not have it yet, instead of relying
on a handler.
