# nginx

The configuration lives in the Ansible role [`nginx`](../ansible/roles/nginx/) (base configuration,
snippets, catch-all, static sites) and the role [`nextcloud`](../ansible/roles/nextcloud/) (the
Nextcloud vhost). This page explains what the files do.

| File in the role | Purpose |
|---|---|
| `conf.d/05-anon-log.conf` | access log with shortened IPs (IPv4 /24, IPv6 /48), kept 7 days |
| `conf.d/10-hardening.conf` | no version number in headers and error pages |
| `conf.d/15-no-ktls.conf` | no kernel TLS (keeps the `tls` module unloaded, see [`kernel/`](../kernel/)) |
| `conf.d/20-charset.conf` | UTF-8 for static files |
| `conf.d/30-ai-bots.conf` + `snippets/block-ai-bots.conf` | 403 for known AI crawlers |
| `conf.d/40-html-nocache.conf` | HTML is revalidated on every visit |
| `snippets/security-headers.conf` | headers for the static sites |
| `snippets/nextcloud-headers.conf` | headers for Nextcloud |
| `00-default.conf` | catch-all that drops scanners (`return 444`, `ssl_reject_handshake on`) |
| `templates/static-site.conf.j2` | static site: ACME + redirect on 80, aliases → name, the site on 443 |

The Nextcloud vhost follows the reference configuration from the Nextcloud admin
manual (PHP-FPM via Unix socket, `client_max_body_size 16G`, `.mjs` MIME type,
deny rules, `.well-known` redirects).

Lessons learned:

- `systemctl reload nginx` returns before the new workers take over; a `curl`
  right after can still hit the old config. Use `reload && sleep 1 && curl …`.
- `default_server` only decides for *unknown* names. The stock
  `server_name localhost` block in openSUSE's `nginx.conf` still answered
  `Host: localhost` until it was commented out.
- `add_header` inside a `location` drops every header set at server level, so the header
  snippets are included again where a location sets its own (Nextcloud's static assets).
  `expires` is not `add_header`, which is why HTML revalidation uses it.
- A site's HTTPS block refers to its certificate; on a server rebuilt before the certificates are
  restored, `nginx -t` would fail. The role writes HTTPS blocks only once the certificate exists.
- Ports published by Docker containers bypass firewalld zones, so I always have to check what
  they bind to.
