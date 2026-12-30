# kernel_mitigations

Blocks kernel modules, for example a vulnerable one until the distribution ships a fixed kernel:

- writes `install <module> /bin/false` lines to `/etc/modprobe.d/50-kernel-mitigations.conf`
  (every load attempt fails, autoload included); an empty list removes the file again
- unloads a blocked module that is still loaded. If something still uses it, the task turns red
  and counts as "ignored" in the recap: the block only protects once the module is gone, so find
  the user (for `tls`: `ss -tinp | grep tcp-ulp`), stop it, run again
- with `cve:` set, checks the running kernel's changelog and reports when the block is no longer needed
- removes hand-made block files listed in `kernel_mitigations_legacy_files` after its own file is in place
- `kernel_mitigations_lockdown` (default `none`): kernel lockdown, see `man 7 kernel_lockdown`.
  `integrity` keeps even root from changing the running kernel: no writes to `/dev/mem`, no
  unsigned modules or kexec images, no ACPI table overrides. **Unsigned kernel modules no longer
  load**: SUSE's own modules are signed, but third-party ones (DKMS, NVIDIA, other KMPs) may not be.
  `confidentiality` additionally blocks perf, kprobes and reading kernel memory through BPF, which
  takes away debugging and monitoring tools.
- the boot option is set with SUSE's `pbl` (package `update-bootloader`): `pbl --add-option
  lockdown=<level>` (replaces an existing value) or `--del-option lockdown`, then `pbl --config`,
  because `pbl` itself only changes the default options, not the generated configuration. That
  step is not a handler: a handler is lost when the play stops before its end, and the next run would
  find the option already set and never rebuild. A marker in `/var/lib/kernel-mitigations` keeps the
  rebuild pending until `pbl --config` has succeeded. `pbl`
  works for `grub2`, `grub2-bls` and `systemd-boot`, so the role does not need to know where the
  command line lives (`/etc/default/grub` or `/etc/kernel/cmdline`)
- the running level is raised at once (no reboot needed); a lower level only takes effect at the
  next reboot, which the role reports. As long as `lockdown=<level>` is not in `/proc/cmdline`,
  the role says so: expected after the first run, a warning sign if it still shows after a reboot
- tested on a Leap 16.1 lab node with a real reboot: `/proc/cmdline` has the option, the kernel
  says "locked down from command line"; the only "restricted" message is hibernation, at boot.
  Before switching it on, raise it at runtime (`echo integrity > /sys/kernel/security/lockdown`,
  undone by a reboot), run the host's jobs and look for "is restricted" in `journalctl -k`

- `kernel_mitigations_confusedtcp_drop` (default `false`): ConfusedTCP (CVE-2026-157840), remote
  kernel memory corruption through forged ICMPv4 errors. Exposed are hosts with a global IPv4 and
  IPv6 address and a TCP listener on IPv6 (`ss -Htln6`). The role loads its own nftables table
  (`inet confusedtcp`, raw priority, before conntrack and firewalld) that drops ICMPv4 errors
  (destination unreachable, source quench, redirect, time exceeded, parameter problem) quoting
  127.0.0.6, the placeholder source of IPv6-only sockets; no legitimate error quotes it. A oneshot
  unit loads it at boot, after `soft-reboot-cleanup.service` (aaa_base), which runs `nft flush
  ruleset` on every boot (boo#1297992) and would delete it otherwise, and before
  `network-pre.target`; when stopped it deletes only this table. No handler: the role compares the
  checksum of the loaded file with the file and reloads when they differ or the table is gone. It
  reports when the running kernel's changelog mentions the CVE; `false` removes unit and table again
Mitigations are data: closing one is a one-line inventory change, not a code change.
Current entry: `tls` for "Dirty Wrap" (CVE-2026-145930), see [`kernel/`](../../../kernel/).

Testing: the cloud image's `kernel-default-base` has no `tls` module, so a lab test would
prove nothing. The lab targets are therefore installed from the Leap installer ISO with the full
`kernel-default`, as on production (`lab/install-vm.sh`).
