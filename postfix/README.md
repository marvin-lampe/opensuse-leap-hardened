# Outbound mail relay (postfix)

Server notifications (OnFailure alerts, morning report, Nextcloud update reports, Nextcloud's own mail) leave the server through a local postfix that only listens on localhost and relays everything, authenticated, through the mail provider. SPF and DKIM pass because the provider sends the mail.

## Settings (`postconf -e`)

```
inet_interfaces = loopback-only
relayhost = [smtp.provider.example]:587
smtp_sasl_auth_enable = yes
smtp_sasl_password_maps = lmdb:/etc/postfix/sasl_passwd
smtp_sasl_security_options = noanonymous
smtp_tls_security_level = secure
smtp_tls_CApath = /etc/ssl/certs
sender_canonical_maps = regexp:/etc/postfix/sender_canonical
myhostname = vps.example.org
```

- `/etc/postfix/sasl_passwd` (600, root): `[smtp.provider.example]:587 user@provider.example:<app password>`, then `postmap lmdb:/etc/postfix/sasl_passwd`.
- `/etc/postfix/sender_canonical`: `/.+/ admin@example.org`. The provider only accepts sender addresses that belong to the account.
- `secure`: TLS is mandatory and the provider certificate is verified before the password is sent.
- The app password is limited to SMTP: it can send, but not read the mailbox.
- Nextcloud sends to `127.0.0.1:25` without authentication, so the password exists in one place only, and postfix queues and retries.
- openSUSE needs `cyrus-sasl-plain`, otherwise postfix fails with "No worthy mechs found".

Test:

```
echo -e "Subject: test\n\nrelay works" | sudo /usr/sbin/sendmail admin@example.org
sudo journalctl -u postfix -n 5 --no-pager | grep -E "sent|deferred"
```

Managed by the Ansible role [`mail_relay`](../ansible/roles/mail_relay/) since December 2026; this page documents the settings by hand.
