# php_fpm

PHP-FPM 8.5 with one pool per application.

- each pool runs as its own system user (no login shell; the role creates user and group) and
  listens on a Unix socket owned by nginx (`0660`), not on TCP: only nginx can talk to it
- the package's stock pool `www` (TCP `127.0.0.1:9000`) is disabled: `www.conf` is replaced by a
  comment, unless it has no active line anyway (a file commented out by hand stays as it is)
- `99-hardening.ini`: `expose_php = Off` (no `X-Powered-By: PHP/…`)
- application ini drop-ins in `/etc/php8/conf.d/` from `php_fpm_ini_files`; on openSUSE both CLI and
  FPM read that directory
- `php-fpm.service.d/runtime.conf`: `RuntimeDirectory=php-fpm`, so systemd creates `/run/php-fpm`
  for the sockets on every start
- changes are applied with `systemctl reload php-fpm`, which finishes requests in flight

The extensions and the Nextcloud pool are set in `playbooks/group_vars/vps.yml`. With SELinux,
nginx and php-fpm both run as `httpd_t`; `pcre.jit=0` avoids the `execmem` denials of PCRE JIT.

`php-fpm.service.d/20-hardening.conf`: `NoNewPrivileges=yes`, so a compromised PHP process cannot become root
through setuid or setgid programs (such as with CVE-2026-136270 in glibc). Dropping privileges to
its own user is unaffected. The role checks the running process (`NoNewPrivs` in
`/proc/<MainPID>/status`) and restarts the service when it does not have it yet, instead of relying
on a handler. Postfix keeps its unit as it is: its `sendmail` needs the setgid `postdrop`.
Nextcloud sends mail by SMTP to the local relay (`mail_smtpmode: smtp`), so PHP does not need it.
