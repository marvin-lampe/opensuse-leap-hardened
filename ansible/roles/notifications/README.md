# notifications

Alerts when a systemd unit fails, plus a reusable sender for other jobs:

- `/usr/local/sbin/<prefix>-alert <unit>`: called by `notify-failure@.service`
  via `OnFailure=`; writes the unit status to `/var/log/<prefix>-alerts.log`,
  pushes via ntfy and mails if enabled
- `/usr/local/sbin/<prefix>-notify <title> <body> [priority]`: the same
  channels for scripts such as the morning report or the update job
- a drop-in `50-notify.conf` (`OnFailure=notify-failure@%n.service`) for every
  unit in `notifications_on_failure_units`

The ntfy topic URL is a secret: it comes from ansible-vault, is written root-only
(0600) and never shown (`no_log`, no diff). Without it the scripts only log.
Mail is switched on with `notifications_mail_enabled` once a relay works.

With `notifications_push_required: true` (production) the role stops instead of
removing the push URL when the inventory or vault lacks it.
