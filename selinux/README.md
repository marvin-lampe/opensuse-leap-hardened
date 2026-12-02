# SELinux (enforcing, targeted policy)

SLES/Leap 16 replaced AppArmor with SELinux. With the targeted policy only the
**type** in `user:role:type:level` matters.

## Toolbox

```
sestatus                                   # enforcing, targeted
ls -Z <path>                               # show context
ausearch -m avc -ts recent [-i]            # denials of the last 10 minutes
ausearch -m avc -ts recent | audit2why
sealert -a /var/log/audit/audit.log        # plain-language explanation (setroubleshoot)
restorecon -Rv <path>                      # reset labels to policy defaults
semanage fcontext -a -t <type> '<regex>'   # persistent rule, then restorecon
semanage fcontext -l -C                    # only locally added rules
setsebool -P <boolean> on
```

Fix order: wrong label → `restorecon`; feature off → `setsebool`; own policy
module (`audit2allow`) only as a last resort. `chcon` is temporary (lost on the
next relabel); `semanage fcontext` + `restorecon` is persistent.

## Nextcloud under httpd_t

On openSUSE, nginx **and** php-fpm both run as `httpd_t`. New files under
`/srv/www` inherit `httpd_sys_content_t` (readable, not writable).

```
semanage fcontext -a -t httpd_sys_rw_content_t '/srv/nextcloud-data(/.*)?'
semanage fcontext -a -t httpd_sys_rw_content_t '/var/www/vhosts/cloud\.example\.org/nextcloud/(config|apps|\.well-known)(/.*)?'
semanage fcontext -a -t httpd_sys_rw_content_t '/var/www/vhosts/cloud\.example\.org/nextcloud/(\.htaccess|\.user\.ini)'
restorecon -Rv /srv/nextcloud-data /srv/www/vhosts/cloud.example.org
setsebool -P httpd_can_network_connect on      # Valkey on TCP, app store
setsebool -P httpd_can_network_connect_db on   # MariaDB on 127.0.0.1:3306
```

Result: only data, config and apps are writable for the web process; the code
stays read-only, so a compromised PHP process can't modify it.

## Pitfalls

- **Path equivalence:** openSUSE's policy declares `/srv/www` = `/var/www`.
  Rules written for `/srv/www/…` are refused; write them for `/var/www/…` and
  they apply to `/srv/www` too (`semanage fcontext -l | grep -A2 equal`).
- **`mv` keeps labels, `cp` doesn't.** A file moved from `/tmp` keeps
  `user_tmp_t` and nginx answers 403; Nextcloud's updater moves files from the
  data directory and leaves code writable until `restorecon -R`. Use `install`
  or `cp` for new files, `restorecon` after updates.
- **PCRE JIT** needs `execmem`. `pcre.jit=0` in PHP avoids the denials without
  allowing `httpd_execmem` for every web process.
- **SSH keys outside `/home`** (e.g. a backup user under `/var/lib`) get
  `var_lib_t`; sshd can't read `authorized_keys` until the `.ssh` directory is
  labelled `ssh_home_t`.
- **Unneeded services instead of policy patches:** a smartd denial on a VM was
  fixed by removing smartmontools, not by writing a module.
