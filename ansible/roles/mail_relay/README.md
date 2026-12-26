# mail_relay

Outbound-only postfix: listens on localhost (`inet_interfaces = loopback-only`) and relays every
mail, authenticated, through a provider. The provider sends the mail, so SPF and DKIM pass.

- `main.cf` through `suse.linux_system_roles.postfix`, with **only** the keys of this role:
  `inet_interfaces`, `myhostname`, the relay (`relayhost`, SMTP AUTH, `smtp_tls_security_level = secure`)
  and `sender_canonical_maps`. Everything else stays the package default (on Leap 16.1 that already
  includes `inet_protocols = ipv4`, `disable_vrfy_command`, `smtpd_helo_required`). The SUSE role
  compares each key with `postconf` and changes only what differs: a server set up by hand with the
  same values stays unchanged
- the credentials file `/etc/postfix/sasl_passwd` (root, 0600) and `sender_canonical` are written by
  this role, not by the SUSE role's `postfix_files` (which would force mode 0640). The app password
  comes from ansible-vault and is written without log or diff; `postmap` (lmdb) runs on a change or
  when the map is missing
- `cyrus-sasl-plain` provides the PLAIN mechanism (without it: "No worthy mechs found")
- `smtp_tls_security_level = secure`: TLS is mandatory and the provider's certificate is verified
  before the password is sent. Use an app password limited to SMTP: it can send, not read the mailbox
- applications (e.g. Nextcloud) send to `127.0.0.1:25` without authentication, so the password
  exists in one place only, and postfix queues and retries

Lab: the relay host is `[smtp.lab.invalid]:587`, which cannot exist. The whole role runs, and a test
mail stays deferred with "Host or domain name not found" – proof that postfix tries the relay.
The real relay is proven on production:

```
printf 'Subject: relay test\n\nrelay works\n' | sudo /usr/sbin/sendmail admin@example.org
sudo journalctl -u postfix --since -2min --no-pager | grep -oE 'status=[a-z]+.*'    # status=sent
```

Changing the app password: put the new one into the vault and run the role. Never print
`sasl_passwd`: a masking `sed` fails as soon as the password contains the separator character.
