# A hardened open-source server on openSUSE Leap 16

> **Primary repository: [codeberg.org/marvin-lampe/opensuse-leap-hardened](https://codeberg.org/marvin-lampe/opensuse-leap-hardened).**
> The GitHub copy is a read-only mirror. Issues and contributions are welcome on Codeberg.
> Hosting the original on a non-profit, EU-based forge is part of the same idea as the
> server itself: avoiding single-vendor lock-in.

A production VPS I designed, built, and run for a small creative business: website,
shared file storage with calendar and contacts, encrypted off-site backups, and
self-built monitoring. Everything runs on open-source software and EU-based
providers. The project also serves as my hands-on preparation for the SUSE
Certified Administrator (SCA) exam.

This repository contains sanitized configuration excerpts, scripts, and notes.
Hostnames, addresses, and secrets are replaced with placeholders
(`example.org`, `cloud.example.org`, `home.example.net`, `<SSH_PORT>`, ...).

## Architecture

    Internet ──► provider firewall ──► firewalld ──► nginx (TLS)
                                                      ├─ static website
                                                      └─ Nextcloud (PHP-FPM, MariaDB, Valkey)
    vps ◄──── WireGuard ────► home server
       └─ nightly borg backup (append-only) ──►┘
       ┌◄── off-site copy of the home server's config (append-only) ──┘
       └─ mutual health checks every few minutes ◄──►┘
    vps ◄──── WireGuard ────► third location (switched on now and then)
       └─ daily copy when reachable (append-only) ──►┘

## Design decisions

**SELinux stays enforcing.** Leap 16 ships with SELinux enforcing by default.
Instead of switching it off when something breaks, I fix file contexts
(`semanage fcontext`, `restorecon`), set booleans, and read AVC denials. The web
process can write only to data, config, and app directories; the code itself
stays read-only. See [`selinux/`](selinux/).

**Backups a compromised server can't delete.** Nightly borg backups go to my home
server in append-only mode, through an SSH key restricted in `authorized_keys`
by a forced command and source IP. A consistent MariaDB dump runs before each
backup. The home server sends its own configuration back the same way, so each
machine holds an off-site copy of the other. A third copy goes to a PC at a different place
that is switched on only now and then: a daily copy whenever it is reachable, behind its own
tunnel, firewall zone and restricted key ([`docs/disaster-recovery.md`](docs/disaster-recovery.md)).

**Defense in depth.** Two firewall layers (provider network firewall plus firewalld
zones), key-only SSH without root login, Cockpit bound to localhost and reachable
only through an SSH tunnel, a catch-all nginx server that drops scanners and
rejects the TLS handshake for unknown names.

**Updates without surprises.** `os-update` and `rebootmgr` install updates and
reboot inside a maintenance window. Btrfs snapshots via Snapper allow rollback.
Nextcloud patch releases are applied automatically after a fresh backup; apps
that an update disables are re-enabled or reported; major upgrades are flagged
for manual handling.

**Mitigate before the patch arrives.** When "Dirty Wrap" (CVE-2026-145930), a kernel
flaw that lets any local user become root, was published with a working exploit and no
fixed openSUSE kernel yet, I blocked the vulnerable `tls` kernel module within two days.
That also meant finding why it couldn't be unloaded: nginx's OpenSSL attached it to every
HTTPS connection without using it. See [`kernel/`](kernel/). Two weeks later came
"ConfusedTCP" (CVE-2026-157840), a remote memory corruption through forged ICMP errors: it got a
drop rule in its own nftables table, tested with forged packets. Finding out why that table vanished at
every boot led to a bug report against openSUSE (boo#1297992). For a local root in glibc
(CVE-2026-136270), the internet-facing services got `NoNewPrivileges`, checked on the running
processes.

**Alert on change, not on noise.** systemd `OnFailure=` hooks on critical services
send notifications via ntfy and email. The VPS and the home server check each other
(websites, Nextcloud status, certificate expiry, backup freshness, tunnel) and
alert only when a state changes. The home side confirms a change over two consecutive runs, so the provider's nightly snapshot (filesystem frozen for under a minute) does not trigger an alert. A morning report is sent only if something
happened overnight (automatic updates, an unplanned reboot, a failed backup).

**Privacy by default.** Access logs store shortened IP addresses and are deleted
after 7 days, the website sets no cookies and loads nothing from third parties,
and known AI crawlers are blocked.

**Config the SUSE way.** Vendor defaults stay in `/usr/etc`, my changes live as
drop-ins in `/etc`, so updates never overwrite them.

**Configuration as code, tested before production.** The setup has been rewritten as
Ansible roles ([`ansible/`](ansible/)), run from a Leap 16.1 control node with SUSE's own
Ansible packages and Linux System Roles. Every role is tested on a fresh Leap 16.1 VM from
the official cloud image: lint at the `production` profile, the real run, and a
second run that must change nothing (check mode is for hosts that are already configured, such as production before a change). The whole production server is managed this way: the baseline (zypper policy, updates and reboot
window, time), the admin accounts, the firewall and SELinux (SUSE's system roles), sshd hardening, kernel module blocks, the WireGuard tunnel, the outbound mail relay, Cockpit on localhost, failure alerts, the backup in both directions (with an automated restore smoke test), the monitoring timers and the web stack (MariaDB, Valkey, PHP-FPM, certbot, nginx, Nextcloud). A check run against production reports no change.

**Post-quantum where it is available.** SSH uses the hybrid key exchange mlkem768x25519 (OpenSSH default), HTTPS negotiates X25519MLKEM768 (OpenSSL 3.5), and the WireGuard tunnel adds a pre-shared key, so recorded traffic stays protected even if X25519 falls. Host and user keys are still Ed25519 and move to hybrid ML-DSA keys once the distribution ships OpenSSH 10.6. Data at rest (borg, LUKS) uses symmetric cryptography and is not affected.

**Licensing and providers chosen on purpose.** The stack is built from GPL, AGPL,
BSD, and Apache-licensed software. Valkey (BSD) replaces Redis, which left open
source in 2024 and only partly returned under AGPL in 2025. DNS, mail, and
hosting come from EU-based providers.

## Results (December 2026)

- SSL Labs: A+ · securityheaders.com: A+ (IPv4 and IPv6)
- systemd-analyze security: own timer jobs sandboxed from 9.x (UNSAFE) to between 3.0 (OK) and 5.4 (MEDIUM)
- DNSSEC: chain from the root zone validates (`delv`: fully validated)
- Post-quantum key exchange verified: SSH `mlkem768x25519-sha256`, TLS `X25519MLKEM768`
- SPF, DKIM, and DMARC set up and verified (aggregate reports: pass)
- Disaster-recovery drill: from an empty disk to the running server, restored from the off-site
  backup and verified, in about 16 minutes ([`docs/disaster-recovery.md`](docs/disaster-recovery.md))

## Repository layout

    docs/         disaster recovery: the drill, its findings and the runbook
    nginx/        server blocks, TLS and security headers, log anonymization (files: Ansible role nginx)
    systemd/      timers, OnFailure hooks, sandboxing scores (units: Ansible roles)
    monitoring/   health checks and alerting; the home server's watcher script
    backup/       restricted-key setup and lessons (script and units: Ansible role borg_client)
    nextcloud/    native Nextcloud on PHP-FPM, MariaDB and Valkey (managed by the web stack roles)
    postfix/      authenticated outbound mail relay, localhost only
    selinux/      notes on contexts, booleans, and pitfalls
    kernel/       kernel mitigations (Dirty Wrap, ConfusedTCP, lockdown) and their status (Ansible role kernel_mitigations)
    ansible/      the setup as Ansible roles, tested on a fresh Leap 16.1 VM
    tools/        gap-report.sh: what on a server is not from a package default (compare original and rebuild)
    notes/        SCA study notes written while building this

## Status

Running in production since late November 2026, managed entirely by Ansible since December 2026. DNSSEC is active: the DNS host signs the zone, the DS record is at the registry.

## License

[MIT](LICENSE). Use anything here freely; no warranty.
