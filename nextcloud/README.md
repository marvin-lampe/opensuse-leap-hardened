# Nextcloud (native, no containers)

Nextcloud 35 on nginx + PHP-FPM 8.5 + MariaDB, APCu as local cache, Valkey for transactional file
locking and the distributed cache, background jobs via a systemd timer.

Everything here is managed by Ansible:

| What | Where |
|---|---|
| PHP extensions, `30-nextcloud.ini` (OPcache, APCu on the CLI, `pcre.jit=0`), the FPM pool | `php_fpm_*` in [`playbooks/group_vars/vps.yml`](../ansible/playbooks/group_vars/vps.yml), role [`php_fpm`](../ansible/roles/php_fpm/) |
| MariaDB settings (`READ-COMMITTED`, `ROW`, `utf8mb4`), database and user | same file, role [`mariadb`](../ansible/roles/mariadb/) |
| Valkey instance `valkey@nextcloud` with a password | role [`valkey`](../ansible/roles/valkey/) |
| SELinux contexts, vhost, `nextcloud-cron` and `nextcloud-update` with their sandboxing, system config and apps via `occ` | role [`nextcloud`](../ansible/roles/nextcloud/) |

The role reads each managed `config.php` key with `occ config:system:get` and writes only the ones
that differ (`occ config:import`); a check run lists them. Valkey's connection is set before the
memcache settings: with `memcache.locking` on Redis and no connection, every `occ` call fails.

Accounts: personal accounts for daily use plus a separate admin; a
group-owned team folder (Team folders app) so shared data doesn't depend on one
person's account; TOTP 2FA enforced for the admin group; app passwords for
clients that can't do 2FA.

Updates: the web updater can't work by design because the code is read-only for the web
process under SELinux. Updates run on the CLI (`updater.phar`) in the weekly `nextcloud-update`,
after a fresh backup and only for patch releases, followed by `restorecon -R`: the updater moves
files out of the data directory, and moved files keep the data directory's writable label.
`updater.phar` needs the Phar extension, which openSUSE ships as a separate package
(`php8-phar`). After the code swap, `systemctl reload php-fpm` clears OPcache so no request runs
old code against the new version.

Restore: [`docs/disaster-recovery.md`](../docs/disaster-recovery.md). The database comes from the
nightly dump (only Nextcloud's own database is imported, the role `mariadb` has already created the
user with the password from the vault), followed by `occ maintenance:data-fingerprint`.
