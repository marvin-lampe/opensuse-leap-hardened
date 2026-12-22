# base

Baseline for openSUSE Leap 16 / SLES 16 hosts:

- zypper installs only hard dependencies (`solver.onlyRequires`)
- base packages and optional admin tools
- timezone
- automatic updates (`os-update`) with reboots in a maintenance window (`rebootmgr`)
- fstrim, chrony; snapper timers only on a Btrfs root

All values are variables, see `defaults/main.yml`. Site-specific values belong in the inventory.
