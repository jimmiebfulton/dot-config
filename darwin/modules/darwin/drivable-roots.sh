#!/bin/sh
# drivable-roots: each process of this user, grouped by the process TCC holds
# responsible for it (responsibility_get_pid_responsible_for_pid), so a root
# missing from Developer Tools is found by what it launches. Read only.
set -eu
d=$(/usr/bin/mktemp -d /tmp/drivable-roots.XXXXXX)
trap '/bin/rm -rf "$d"' EXIT
cat > "$d/resp.c" <<'C'
#include <stdio.h>
#include <stdlib.h>
#include <libproc.h>
#include <sys/types.h>
extern pid_t responsibility_get_pid_responsible_for_pid(pid_t);
int main(int argc, char **argv) {
  for (int i = 1; i < argc; i++) {
    pid_t p = atoi(argv[i]);
    pid_t r = responsibility_get_pid_responsible_for_pid(p);
    char a[PROC_PIDPATHINFO_MAXSIZE] = "?", b[PROC_PIDPATHINFO_MAXSIZE] = "?";
    proc_pidpath(p, a, sizeof a);
    proc_pidpath(r, b, sizeof b);
    printf("%s\t%s\n", b, a);
  }
}
C
/usr/bin/cc -O1 -o "$d/resp" "$d/resp.c"
# shellcheck disable=SC2046
"$d/resp" $(/bin/ps -axo pid= -U "$(/usr/bin/id -u)") 2>/dev/null \
  | /usr/bin/awk -F'\t' -v home="$HOME" '
      { gsub(home, "~") }
      $1 ~ /^~|WezTerm|Terminal/ {
        n[$1]++; k = split($2, a, "/"); c = a[k]
        if (!(($1, c) in seen)) { seen[$1, c] = 1; ex[$1] = ex[$1] " " c }
      }
      END { for (r in n) printf "%4d  %s  |%s\n", n[r], r, substr(ex[r], 1, 140) }' \
  | /usr/bin/sort -rn
