# borg_restore

The data half of a disaster recovery, run through `playbooks/restore.yml` on a server that
`site.yml` has already set up. Never part of `site.yml`.

1. a temporary SSH key for the repository is copied from the control node (removed again at the
   end, also after a failure), and the repository host's key is pinned
2. `borg list` finds the newest archive matching the glob: this step proves that repository, key
   and passphrase work before anything is written
3. `borg extract` writes the listed paths to `/` (default: `/srv`, `/etc/letsencrypt`, the
   database dump). Owners are restored **by name**, so a user with another UID on the new server
   still owns its files
4. each listed database is imported from the dump of all databases: the dump's header plus
   that database's section, cut out with `perl`. The `mysql` system database is not imported:
   the role `mariadb` has already created the users, with the passwords from the vault (the same
   as in the restored `config.php`)
5. `restorecon -R` on the restored paths
6. `occ maintenance:data-fingerprint` (sync clients compare against the server instead of
   uploading their old state)
7. drill only: `has_internet_connection = false`, so a copy of production does not contact the
   app store or send push notifications to real phones

No maintenance mode around the import: `occ` cannot even start against an empty database (it
reads its app configuration first), and nothing uses Nextcloud at this point. DNS still points
elsewhere, and the Nextcloud timers stay off until the next `site.yml` run.

The passphrase is read from the file the role `borg_client` writes (`BORG_PASSCOMMAND`): it never
appears on a command line or in a process environment.

Then `site.yml` again: nginx finds the restored certificates and adds HTTPS, the nextcloud role
finds the code and enables its timers. The whole procedure, with measured times, is in
`docs/disaster-recovery.md`.
