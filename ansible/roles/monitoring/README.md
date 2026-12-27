# monitoring

Two sandboxed systemd timers on the VPS (scripts documented in [`monitoring/`](../../../monitoring/)):

- `morning-report` (default 04:45, after the backup and the reboot window): one message per day,
  only if os-update changed packages, an automatic or unexpected reboot happened or is pending, or
  the backup failed or did not run, or the last off-site copy (role `borg_offsite`) is older than
  `monitoring_offsite_max_age_days` (default 30). Sends through `<prefix>-notify` from the `notifications` role
- `home-watch` (every 2.5 min): is the home server up and healthy – tunnel (ping), SSH, web service
  (`status.php`) and its certificate, further TLS ports, and the arrival of its off-site backup in the
  local borg repository. Pushes only on **confirmed** state changes (two matching runs), stays quiet
  when this server's own internet connection is down, and keeps the previous web results during the
  home server's own nightly maintenance window
- further TLS ports (`monitoring_home_watch_extra_tls`, e.g. `{port: 8448, label: Matrix}`) are
  checked every `monitoring_home_watch_extra_tls_minutes` (30); in between, the last result counts
- without a push URL (lab) each change is logged once to `/var/log/<name>.log`; with a URL the state
  is saved only after the push worked, so a failed push is retried on the next run
- the name is a variable (`monitoring_home_watch_name`): script, units, state directory and log follow
  it, so a watcher set up by hand under another name is taken over without renaming
- `ReadWritePaths=` fails a unit if the path is missing: the role creates both log files first
  (an existing file is left untouched)

Test without waiting for the timer: `systemctl start <name>.service` twice (the second run confirms a
change), then `tail /var/log/<name>.log`. `morning-report -n` prints the report instead of sending it.

The opposite direction – the home server watching the VPS – is `monitoring/vps-watch`. The home server
is not managed by this playbook, so that script is installed there by hand.
