# systemd

All scheduled work runs as oneshot services with timers (no cron). Night schedule on vps:

| Time | Job |
|---|---|
| after midnight (random delay) | `os-update` (stock timer) |
| 03:10 (+ up to 15 min) | `borg-backup` with MariaDB dump |
| 03:40-04:25 | `rebootmgr` maintenance window (only if a reboot is needed) |
| 04:45 | `morning-report` |
| Mon 04:55 | `nextcloud-update` |
| every 5 min | `nextcloud-cron`, `home-watch` |

Notes:

- `OnFailure=notify-failure@%n.service`: `%n` expands to the full unit name; the
  double `.service.service` suffix in the instance name is correct.
- `printf` with `%%n` writes a literal `%n` when creating units from the shell.
- Unit runtime properties (`ExecMainStartTimestamp`) reset at boot. Scripts that
  look back across a reboot read the journal instead.
- A long-running first backup needs `TimeoutStartSec=infinity` on the service.
