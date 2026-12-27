# nginx

| File | Purpose |
|---|---|
| `conf.d/05-anon-log.conf` | access log with shortened IPs (privacy) |
| `conf.d/10-hardening.conf` | no version number in headers and error pages |
| `conf.d/15-no-ktls.conf` | no kernel TLS (keeps the `tls` module unloaded) |
| `conf.d/20-charset.conf` | UTF-8 for static files |
| `conf.d/30-ai-bots.conf` + `snippets/block-ai-bots.conf` | 403 for known AI crawlers |
| `conf.d/40-html-nocache.conf` | HTML is revalidated on every visit |
| `snippets/security-headers.conf` | headers for the static site |
| `snippets/nextcloud-headers.conf` | headers for Nextcloud |
| `vhosts.d/00-default.conf` | catch-all that drops scanners |
| `vhosts.d/example.org.conf` | static site pattern |

The Nextcloud vhost follows the reference configuration from the Nextcloud admin
manual (PHP-FPM via Unix socket, `client_max_body_size 16G`, `.mjs` MIME type,
deny rules, `.well-known` redirects).

Lessons learned:

- `systemctl reload nginx` returns before the new workers take over; a `curl`
  right after can still hit the old config. Use `reload && sleep 1 && curl …`.
- `default_server` only decides for *unknown* names. The stock
  `server_name localhost` block in openSUSE's `nginx.conf` still answered
  `Host: localhost` until it was commented out.
- Ports published by Docker containers bypass firewalld zones, so I always have to check what
  they bind to.
