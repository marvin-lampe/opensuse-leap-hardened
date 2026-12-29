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
  unsigned modules or kexec images, no ACPI table overrides. The role writes `lockdown=<level>`
  into `GRUB_CMDLINE_LINUX_DEFAULT` (and rebuilds `grub.cfg`) and raises the running level at
  once, so no reboot is needed; a lower level only takes effect at the next reboot, which the role
  reports. Needs classic GRUB 2 (`/etc/default/grub`) and a kernel with the lockdown LSM; with
  `none`, hosts without them are left alone. Before switching it on, raise it at runtime
  (`echo integrity > /sys/kernel/security/lockdown`, undone by a reboot), run the host's jobs and
  look for "is restricted" in `journalctl -k`

Mitigations are data: closing one is a one-line inventory change, not a code change.
Current entry: `tls` for "Dirty Wrap" (CVE-2026-145930), see [`kernel/`](../../../kernel/).

Testing: the cloud image's `kernel-default-base` has no `tls` module, so a lab test would
prove nothing. The lab targets are therefore installed from the Leap installer ISO with the full
`kernel-default`, as on production (`lab/install-vm.sh`).
