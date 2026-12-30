# systemd

All scheduled work runs as oneshot services with timers (no cron). Schedule on vps:

| Time | Job |
|---|---|
| after midnight (random delay) | `os-update` (stock timer) |
| 03:10 (+ up to 15 min) | `borg-backup` with MariaDB dump |
| 03:40-04:25 | `rebootmgr` maintenance window (only if a reboot is needed) |
| 04:45 | `morning-report` |
| Mon 04:55 | `nextcloud-update` |
| 06:00-23:20 hourly (+ up to 5 min) | `borg-offsite` (only if the off-site location is reachable, at most once a day) |
| every 5 min | `nextcloud-cron` |
| every 2.5 min | `home-watch` |

Notes:

- `OnFailure=notify-failure@%n.service`: `%n` expands to the full unit name; the
  double `.service.service` suffix in the instance name is correct.
- Every unit, timer and drop-in is deployed by an Ansible role: `notify-failure@.service` and the
  `50-notify.conf` drop-ins by [`notifications`](../ansible/roles/notifications/), `borg-backup` by
  [`borg_client`](../ansible/roles/borg_client/), `borg-offsite` by [`borg_offsite`](../ansible/roles/borg_offsite/), `morning-report` and `home-watch` by
  [`monitoring`](../ansible/roles/monitoring/), `nextcloud-cron` and `nextcloud-update` by
  [`nextcloud`](../ansible/roles/nextcloud/), the Cockpit socket drop-in by
  [`cockpit_localhost`](../ansible/roles/cockpit_localhost/), `php-fpm`'s socket directory by
  [`php_fpm`](../ansible/roles/php_fpm/).
- `printf` with `%%n` writes a literal `%n` when creating units from the shell.
- Unit runtime properties (`ExecMainStartTimestamp`) reset at boot. Scripts that
  look back across a reboot read the journal instead.
- A long-running first backup needs `TimeoutStartSec=infinity` on the service.

## Sandboxing

Own units get a `20-hardening.conf` drop-in (in the roles' `templates/`): read-only system (`ProtectSystem=strict`) with explicit `ReadWritePaths=`, no new privileges, kernel and cgroup protection, restricted address families, and an empty or minimal capability set. Checked with `systemd-analyze security <unit>`:

| Unit | Before | After |
|---|---|---|
| nextcloud-cron.service | 9.2 UNSAFE | 3.0 OK |
| home-watch.service | 9.0 UNSAFE | 3.6 OK |
| morning-report.service | 9.6 UNSAFE | 3.8 OK |
| nextcloud-update.service | 9.6 UNSAFE | 5.4 MEDIUM |
| borg-backup.service | 9.6 UNSAFE | 3.7 OK |
| borg-offsite.service | (new, sandboxed from the start) | 3.7 OK |
| kernel-mitigations-confusedtcp.service | (new, sandboxed from the start) | 4.4 OK |

Exceptions: units that send mail keep `NoNewPrivileges` off, because sendmail hands mail to the setgid helper postdrop. The update job stays moderate (`ProtectSystem=full`, no capability limits) because it switches users and relabels files owned by the web user.

Distribution units of the web stack (`nginx`, `php-fpm`, `mariadb`, `valkey@`) get a drop-in with only `NoNewPrivileges=yes` (roles nginx, php_fpm, mariadb, valkey): a compromised web service cannot become root through setuid programs, as with the glibc flaw CVE-2026-136270. Their SELinux domains (`httpd_t`, `mysqld_t`, `redis_t`) stayed the same. The roles check `NoNewPrivs` of the running main process and restart only when it is missing. Postfix keeps its unit unchanged (postdrop).
