# mariadb

MariaDB for local applications, listening on `127.0.0.1` only.

- server settings as drop-ins in `/etc/my.cnf.d/` from `mariadb_config_files` (the playbook adds
  the settings Nextcloud asks for: `READ-COMMITTED`, `ROW` binlog, `utf8mb4`); a change restarts MariaDB
- one database per application with its own user `user@localhost` (privileges on that database
  only), from `mariadb_databases`. Missing parts are created; **an existing user's password is never
  changed**, so a server set up by hand stays as it is
- root works through the Unix socket (`unix_socket` authentication), so the role needs no root password
- the application password reaches MariaDB on stdin, base64-encoded and quoted by `QUOTE()`:
  never on the command line, and any character is safe
- existence is checked in `information_schema` and `mysql.user`/`mysql.db`, not with
  `SHOW GRANTS`, which prints the password hash

Backups: `borg_client` dumps all databases (`mariadb-dump --single-transaction`) before each run;
the raw files in `/var/lib/mysql` are excluded.

`mariadb.service.d/20-hardening.conf`: `NoNewPrivileges=yes`, so a compromised MariaDB cannot become root
through setuid or setgid programs (such as with CVE-2026-136270 in glibc). Dropping privileges to
its own user is unaffected. The role checks the running process (`NoNewPrivs` in
`/proc/<MainPID>/status`) and restarts the service when it does not have it yet, instead of relying
on a handler.
If PAM authentication (`auth_pam` v2) is ever enabled, its helper `auth_pam_tool` is setuid root
and stops working under NoNewPrivileges. The unix_socket authentication used here is not affected.
