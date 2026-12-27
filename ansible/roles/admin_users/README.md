# admin_users

The people who administer the server: accounts and sudoers drop-ins. The account Ansible itself
connects with is created by the installer (Agama profile), so a fresh server is reachable before
this role runs.

- each user from `admin_users_accounts`: login shell, extra groups (added; memberships the role does not
  list stay), and the password **hash** from ansible-vault (`update_password: always`, so a hash
  that already matches changes nothing). A server rebuilt from the backup keeps the same `sudo`
  password. `"!"` creates an account without a password (key login only, no `sudo`)
- `authorized_keys` holds exactly the listed keys (`exclusive`): a key removed from the inventory
  is removed from the server
- sudoers drop-ins from `admin_users_sudoers`, written with mode `0440` and checked with
  `visudo -cf` before they are put in place: a syntax error fails the run instead of locking
  `sudo`
- UIDs are not pinned. Files restored from borg get their owner by **name**, so a user with a
  different UID on the new server still owns its files

Why this role exists: the disaster recovery gap report found the admin account and two sudoers
files that only existed on the server, made by hand. A rebuilt server would have had the
services, but nobody to log in as.

Getting the hash of an existing account into the vault without displaying it: fetch `/etc/shadow`
into a private temporary directory, take the second field of the user's line, append it to the
vault, shred the copy (same procedure as for the other secrets, see `docs/disaster-recovery.md`).
