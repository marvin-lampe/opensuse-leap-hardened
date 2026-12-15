# Nextcloud (native, no containers)

Nextcloud 35 on nginx + PHP-FPM 8.5 + MariaDB 12, APCu as local cache, Valkey 8
for transactional file locking and the distributed cache, background jobs via a
systemd timer.

| File | Goes to |
|---|---|
| `30-nextcloud.ini` | `/etc/php8/conf.d/` |
| `nextcloud-fpm-pool.conf` | `/etc/php8/fpm/php-fpm.d/nextcloud.conf` |
| `mariadb.cnf` | two drop-ins in `/etc/my.cnf.d/` |
| `nextcloud-update` | `/usr/local/sbin/` (weekly timer, see `systemd/`) |

Base configuration after `occ maintenance:install`:

```
occ config:system:set trusted_domains 0 --value=cloud.example.org
occ config:system:set overwrite.cli.url --value=https://cloud.example.org
occ config:system:set overwriteprotocol --value=https
occ config:system:set memcache.local --value='\OC\Memcache\APCu'
occ config:system:set default_phone_region --value=DE
occ config:system:set maintenance_window_start --type=integer --value=1
occ background:cron
occ maintenance:repair --include-expensive
occ db:add-missing-indices
```

Valkey (Redis-compatible, BSD-licensed) as a systemd template instance:

```
cp /etc/valkey/default.conf.example /etc/valkey/nextcloud.conf   # root:valkey 640, + requirepass
systemctl enable --now valkey@nextcloud
occ config:system:set redis host --value=127.0.0.1
occ config:system:set redis port --type=integer --value=6379
occ config:system:set redis password --value="$P"                # read with: read -rs P
occ config:system:set memcache.locking --value='\OC\Memcache\Redis'
occ config:system:set memcache.distributed --value='\OC\Memcache\Redis'
valkey-cli ping                                                   # NOAUTH -> password protection active
```

Accounts: personal accounts for daily use plus a separate admin; a
group-owned team folder (Team folders app) so shared data doesn't depend on one
person's account; TOTP 2FA enforced for the admin group; app passwords for
clients that can't do 2FA.

Updates: the web updater can't work by design because the code is read-only for the web
process under SELinux. Updates run on the CLI (`updater.phar`), followed by
`restorecon -R` (see the comment in `nextcloud-update`). `updater.phar` needs the
Phar extension, which openSUSE ships as a separate package (`php8-phar`). After
the code swap, `systemctl reload php-fpm` clears OPcache so no request runs old
code against the new version.
