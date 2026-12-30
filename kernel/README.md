# Kernel

| File | Goes to | Purpose |
|---|---|---|
| Ansible role [`kernel_mitigations`](../ansible/roles/kernel_mitigations/) | `/etc/modprobe.d/50-kernel-mitigations.conf` | **temporary:** blocks the `tls` module ("Dirty Wrap", CVE-2026-145930) until a fixed kernel is available |
| same role | boot option `lockdown=integrity` (through `pbl`) | **permanent:** kernel lockdown, even root cannot change the running kernel |
| same role | `/etc/kernel-mitigations/confusedtcp.nft`, `kernel-mitigations-confusedtcp.service` | **temporary:** drops forged ICMP errors ("ConfusedTCP", CVE-2026-157840) until a fixed kernel is available |

## Dirty Wrap (CVE-2026-145930), December 2026

A local privilege escalation in kTLS, the kernel's TLS module: any local user, for example
a compromised web application, could become root. Disclosed on 16 December 2026 with a public
exploit. SUSE lists its 16.x kernels, openSUSE Leap 16.1 included, as affected
([SUSE CVE page](https://www.suse.com/security/cve/CVE-2026-145930.html)); no fixed kernel was
available yet.

Mitigation on this server:

~~~
echo "install tls /bin/false" | sudo tee /etc/modprobe.d/dirtywrap.conf
sudo modprobe -r tls                       # failed: module still in use
sudo ss -tinp | grep -B1 tcp-ulp-tls       # nginx (OpenSSL) attached it to every HTTPS connection
# -> ssl_conf_command Options -KTLS (Ansible role nginx: `conf.d/15-no-ktls.conf`), nginx restart
sudo modprobe -r tls
lsmod | grep -w tls || echo "tls not loaded"
sudo modprobe tls; echo "exit $?"          # must fail (exit 1)
~~~

Since 23 December 2026 the block comes from the Ansible role [`kernel_mitigations`](../ansible/roles/kernel_mitigations/), which replaced the hand-made `/etc/modprobe.d/dirtywrap.conf`. It also unloads the module if something loaded it, and reports when the running kernel's changelog mentions the CVE.

Once `os-update` has installed the fixed kernel and `rebootmgr` has rebooted into it
(`uname -r`), the `tls` entry is removed from `kernel_mitigations_blocked_modules`; the role then deletes its file. The nginx setting stays: kernel TLS isn't needed.

How to tell the fix has arrived:

~~~
zypper lp --cve=CVE-2026-145930                                     # patch listed as needed / applied
rpm -qf /boot/vmlinuz-$(uname -r) --changelog | grep -m1 CVE-2026-145930   # running kernel mentions the CVE
~~~

Status 20 December 2026: a kernel update (`6.12.0-160100.10`) arrived without the fix: no
patch listed by `zypper lp`, no CVE line in the changelog. The block stays and survived the
reboot into the new kernel.

## ConfusedTCP (CVE-2026-157840), December 2026

A type confusion in the IPv4 ICMP error handling: forged ICMPv4 errors can make the kernel treat
an IPv6-only socket as an IPv4 one and corrupt kernel memory, remotely and without a login. Exposed
are hosts with a global IPv4 and IPv6 address and a TCP listener on IPv6, which this server has
(nginx and sshd on `[::]`). Disclosed on 29 December 2026; fixed upstream in 7.4, 7.3.11 and
6.18.71, but not yet for the 6.12 line that Leap 16.1 uses.

Mitigation on this server: the forged errors quote 127.0.0.6, the placeholder IPv4 source of an
IPv6-only socket, which no legitimate ICMP error does. An own nftables table at raw priority drops
every ICMPv4 error type that quotes it (destination unreachable, source quench, redirect, time
exceeded, parameter problem; the finder's rule only covers the first). Tested with forged packets
from a second machine (`nping`): every forged type counted and dropped, harmless errors passed.

The table vanished after every reboot although its unit reported success. `nft monitor tables` in
a temporary unit from early boot found the cause: openSUSE's `soft-reboot-cleanup.service`
(package aaa_base) runs `nft flush ruleset` on every boot, not only after soft reboots. The unit is
now ordered after it. Reported with a reproduction and a tested patch:
[boo#1297992](https://bugzilla.opensuse.org/show_bug.cgi?id=1297992) (SLES 16.1 ships the same
package).

How to tell the fix has arrived (the role reports it as well):

~~~
zypper lp --cve=CVE-2026-157840
rpm -qf /boot/vmlinuz-$(uname -r) --changelog | grep -m1 CVE-2026-157840
~~~

Then `kernel_mitigations_confusedtcp_drop: false` removes the table and its unit.

Status 30 December 2026: no fixed kernel for Leap 16.1; the drop rule is active.
