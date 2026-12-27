# Kernel

| File | Goes to | Purpose |
|---|---|---|
| Ansible role [`kernel_mitigations`](../ansible/roles/kernel_mitigations/) | `/etc/modprobe.d/50-kernel-mitigations.conf` | **temporary:** blocks the `tls` module ("Dirty Wrap", CVE-2026-145930) until a fixed kernel is available |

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
