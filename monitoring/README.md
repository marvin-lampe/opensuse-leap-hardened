# monitoring

| Script | Runs on | Purpose |
|---|---|---|
| `vps-alert`, `vps-notify` | vps | failure alert via `OnFailure=` and the reusable sender for the jobs below: now the Ansible role [`notifications`](../ansible/roles/notifications/) |
| `morning-report` | vps, daily 04:45 | sends only if os-update changed packages, an unplanned reboot happened or is pending, or the backup failed |
| `home-watch` | vps, every 2.5 min, alerts after two matching runs | checks the home server: tunnel, SSH, web service, certificate, arrival of its off-site backup |
| `vps-watch` | home server, every 2.5 min, alerts after two matching runs | checks vps: website, Nextcloud, certificates, backup freshness, tunnel |

Design rules:

- **Push on state change only.** Each watcher compares the current problem list
  with the last one it pushed. One message when something breaks, one when it
  recovers.
- **Quiet when the watcher itself is offline.** A failed request to the push
  service means "my own internet is down" no blame on the other side.
- **Know your exceptions.** A short-lived certificate
  needs a 24 h threshold; a planned nightly service stop gets a quiet window
  that keeps the previous result instead of reporting "all OK".
- `OnFailure=` only fires when a unit fails. A job that never runs needs an
  outside watcher hence the mutual checks instead of an external
  dead-man's-switch service.

`morning-report` and `home-watch` are templates in the Ansible role [`monitoring`](../ansible/roles/monitoring/) (real values from the inventory). [`vps-watch`](vps-watch), the only script in this directory, runs on the home server, which Ansible does not manage, and is installed there by hand.
