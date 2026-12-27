# base

Baseline for openSUSE Leap 16 / SLES 16 hosts:

- zypper installs only hard dependencies (`solver.onlyRequires`)
- base packages and optional admin tools
- timezone
- automatic updates (`os-update`) with reboots in a maintenance window (`rebootmgr`)
- additional patterns (`base_patterns`), e.g. ones the installer medium cannot provide, and
  `x86_64_v3` where the CPU supports x86-64-v3 (checked per host with the dynamic loader)
- fstrim, chrony; snapper timers only on a Btrfs root
- btrfs maintenance: `btrfsmaintenance-refresh` runs once, so `/etc/sysconfig/btrfsmaintenance`
  applies from the start (a fresh installation has the timers' built-in schedules until that
  file is saved; periods `none` disable defrag and trim)
- the offline installer's medium (repository `Installation`) is removed

All values are variables, see `defaults/main.yml`. Site-specific values belong in the inventory.

os-update runs with its distribution defaults (`UPDATE_CMD=auto`): the role does not write
`/etc/os-update.conf`, matching the production server, which has none.
