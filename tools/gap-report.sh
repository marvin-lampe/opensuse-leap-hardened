#!/bin/bash
# gap-report: what on this server was set up outside the packages' defaults - the list a rebuild
# must cover. Read-only; run with sudo. Output is sorted and free of dates, so the reports of two
# servers can be compared with diff:
#   sudo ./gap-report.sh > old.txt     (on the original)
#   sudo ./gap-report.sh > new.txt     (on the rebuilt server)
#   diff old.txt new.txt               (whatever is left is not yet in the code)
set -uo pipefail
[ "$(id -u)" -eq 0 ] || { echo "run with sudo" >&2; exit 1; }

section() { printf '\n=== %s\n' "$1"; }

section "users (uid >= 1000): name home shell groups"
getent passwd | awk -F: '$3 >= 1000 && $3 < 60000 {print $1, $6, $7}' | sort | while read -r u h s; do
    printf '%s %s %s %s\n' "$u" "$h" "$s" "$(id -nG "$u" | tr ' ' '\n' | sort | tr '\n' ',' | sed 's/,$//')"
done

section "sudoers.d (active lines)"
grep -rvhE '^\s*(#|$)' /etc/sudoers.d/ 2>/dev/null | sort

section "packages installed on request (not as a dependency)"
zypper -q packages --userinstalled 2>/dev/null | awk -F'|' 'NR > 2 {gsub(/ /, "", $3); print $3}' | sort -u

section "enabled units"
systemctl list-unit-files --state=enabled --no-legend | awk '{print $1}' | sort

section "/usr/local and /opt"
find /usr/local/bin /usr/local/sbin /opt -maxdepth 1 -mindepth 1 2>/dev/null | sort

section "files in /etc owned by no package"
find /etc -xdev -type f -print0 | xargs -0 rpm -qf 2>/dev/null | sed -n 's/^file \(.*\) is not owned by any package$/\1/p' | sort

section "files of packages changed in /etc (rpm -V: size, digest or mode)"
rpm -Va --nomtime --nouser --nogroup 2>/dev/null | awk '$NF ~ /^\/etc\// && $1 ~ /[S5M]/ {print $NF}' | sort -u

section "SELinux: local file contexts and booleans"
semanage fcontext -l -C 2>/dev/null | awk 'NR > 2 && NF' | sort
semanage boolean -l -C 2>/dev/null | awk 'NR > 1 && NF {print $1, $2, $3, $4}' | sort

section "firewalld: active zones"
firewall-cmd --get-active-zones 2>/dev/null
for z in $(firewall-cmd --get-active-zones 2>/dev/null | awk '!/^ / {print $1}'); do
    firewall-cmd --zone="$z" --list-all 2>/dev/null | grep -E '^\s+(services|ports|rich rules|interfaces):'
done
