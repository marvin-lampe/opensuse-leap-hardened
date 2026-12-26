# kernel_mitigations

Blocks kernel modules, for example a vulnerable one until the distribution ships a fixed kernel:

- writes `install <module> /bin/false` lines to `/etc/modprobe.d/50-kernel-mitigations.conf`
  (every load attempt fails, autoload included); an empty list removes the file again
- unloads a blocked module that is still loaded. If something still uses it, the task turns red
  and counts as "ignored" in the recap: the block only protects once the module is gone, so find
  the user (for `tls`: `ss -tinp | grep tcp-ulp`), stop it, run again
- with `cve:` set, checks the running kernel's changelog and reports when the block is no longer needed
- removes hand-made block files listed in `kernel_mitigations_legacy_files` after its own file is in place

Mitigations are data: closing one is a one-line inventory change, not a code change.
Current entry: `tls` for "Dirty Wrap" (CVE-2026-145930), see [`kernel/`](../../../kernel/).

Testing: the cloud image's `kernel-default-base` has no `tls` module, so a lab test would
prove nothing. The lab targets are therefore installed from the Leap installer ISO with the full
`kernel-default`, as on production (`lab/install-vm.sh`).
