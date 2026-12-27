# nextcloud

Nextcloud from the official release on nginx, PHP-FPM, MariaDB and Valkey (roles `nginx`,
`php_fpm`, `mariadb`, `valkey`). Documented in [`nextcloud/`](../../../nextcloud/README.md) and
[`selinux/`](../../../selinux/README.md).

On an existing server the role installs nothing. It compares and sets:

- **SELinux file contexts:** data, `config/`, `apps/`, `.well-known/`, `.htaccess`, `.user.ini`
  writable for the web process (`httpd_sys_rw_content_t`); the code stays read-only. The rules are
  written for `/var/www/…`, because openSUSE's policy declares `/srv/www` equivalent and refuses
  rules for `/srv/www/…`. `restorecon` runs only after a rule change (the data directory can hold
  millions of files)
- **the vhost**, following the Nextcloud admin manual (PHP-FPM socket, 16 GB uploads, `.mjs`,
  deny rules, `.well-known` redirects); HTTPS only once the certificate exists
- **units:** `nextcloud-cron` every 5 minutes, `nextcloud-update` weekly (core patch releases after
  a fresh backup, app updates, re-enabling apps a core update disabled), both sandboxed
- **system config** via `occ`: each managed key is read with `config:system:get` and only the ones
  that differ are written with `config:import`. Check mode lists the keys a real run would change.
  The Valkey connection (with its password) is read and written without log
- **apps:** the listed apps installed and enabled; background jobs in `cron` mode

Every `occ` call runs as the web user (`runuser`), never as root.

Without the code (a fresh server before the restore), the role prepares contexts, vhost and units
and leaves the timers off; the run after the restore completes it.

Lab: `nextcloud_install: true` downloads `latest-<major>`, checks it against the published
`.sha256`, unpacks it and runs `maintenance:install`. Never in production: there the code, the
data and `config.php` come from the backup.

The secrets must equal the running setup: `nextcloud_db_password` (MariaDB user, `dbpassword` in
`config.php`) and `nextcloud_redis_password` (`requirepass` of the Valkey instance, `redis` →
`password` in `config.php`).
