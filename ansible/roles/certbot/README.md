# certbot

Let's Encrypt certificates with the webroot method.

- nginx serves `/.well-known/acme-challenge/` on port 80 from `/srv/www/acme`, so renewals need no
  downtime and no open port besides 80
- `certbot-renew.timer` (package `certbot-systemd-timer`) renews; the deploy hook
  `/etc/letsencrypt/renewal-hooks/deploy/reload-nginx` reloads nginx after each renewed certificate.
  Without it, nginx keeps serving the old certificate until something else reloads it
- ECDSA keys (`key_type = ecdsa` in the renewal configuration)

The role does not request certificates. A new site: add it to the inventory, run the playbook
(nginx then serves the ACME path for it), request the certificate once, run the playbook again
(nginx then gets the site's HTTPS blocks):

```
sudo certbot certonly --webroot -w /srv/www/acme --key-type ecdsa \
  --cert-name example.org -d example.org -d www.example.org
```

After a restore, `/etc/letsencrypt` comes from the backup with the account and the renewal
configuration.

Lab: `certbot_self_signed: true` creates self-signed ECDSA certificates at the same paths
(`/etc/letsencrypt/live/<name>/fullchain.pem`, `privkey.pem`), so the nginx configuration is
identical to production. Never in production: certbot cannot take over a `live/<name>/` directory
it did not create.
