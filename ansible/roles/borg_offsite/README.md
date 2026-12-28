# borg_offsite

Second borg copy to an off-site location that is only switched on now and then
(a third copy next to the live data and the nightly `borg_client` backup):

- its own SSH key (generated on this host, `regenerate: never`) and its own repository;
  the same passphrase file as `borg_client` (`/root/.config/borg/passphrase`)
- the location only accepts `borg serve --append-only --restrict-to-path <repo>`,
  `restrict`, `from=<this host>`; the script never prunes
- `borg-offsite.timer` tries hourly during the day. The script exits 0 without doing
  anything while the location is not reachable, and makes at most one archive per day.
  An interrupted copy resumes from its last checkpoint (one every 30 minutes) or starts again.
- no alert for being switched off (the normal state of this location, also in the middle of a copy);
  an error while the location is reachable fails the unit and alerts (`OnFailure=`, role
  `notifications`). After every successful copy
  the script touches `/var/lib/borg-offsite/last-archive`; the morning report (role `monitoring`)
  warns once that stamp is older than `monitoring_offsite_max_age_days`, so a copy that silently
  stopped working is noticed. The database is in the nightly dump `/root/db-dump/all.sql` (role `borg_client`), which is part of `/root`.
- sandboxed `borg-offsite.service` (see `files/20-hardening.conf`)

Run it in the same play after `borg_client`, only where `borg_offsite_server_address` is set.
`borg_offsite_init_repo` and `borg_offsite_server_inventory_host` are for the lab, as in
`borg_client`. In production the repository is created by hand once; when `borg info` fails,
the role prints the `authorized_keys` line the location needs.

The repository is `repokey`: keep `borg key export --paper` and the passphrase off-line,
next to the ones for the first repository.
