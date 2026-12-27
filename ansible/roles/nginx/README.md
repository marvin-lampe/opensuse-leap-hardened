# nginx

nginx with the configuration documented in [`nginx/`](../../../nginx/README.md):

- `nginx.conf`: the package file with its stock `localhost` server commented out (`default_server`
  only decides for unknown names; that block still answered `Host: localhost`)
- `conf.d/`: anonymised access log (IPv4 /24, IPv6 /48), `server_tokens off`, no kernel TLS,
  UTF-8, AI crawler map, HTML revalidation
- `snippets/`: security headers for static sites and for Nextcloud, AI crawler block
- `vhosts.d/00-default.conf`: catch-all that closes connections to the bare IP or unknown names
  (`return 444`, `ssl_reject_handshake on`)
- static sites from `nginx_static_sites`: ACME and redirect on port 80, aliases redirect to the
  site's name, the site on 443. Content is not managed; it comes from the backup
- `/etc/logrotate.d/nginx`: daily, 6 rotations, at most 7 days (package default: 365 days)

A site's HTTPS blocks are written only once its certificate exists in
`/etc/letsencrypt/live/<name>/`. On a fresh server before the restore, nginx starts with port 80
only instead of failing on a missing certificate; the next run after the restore adds HTTPS.

Every change goes through `nginx -t` before the reload: a broken configuration fails the run, and
the running nginx keeps the old one. Other roles (nextcloud) notify `nginx configuration changed`
for their own vhosts.
