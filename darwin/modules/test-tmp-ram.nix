{ config, pkgs, lib, ... }:

# Test scratch in memory. cargo-config.nix sends every test's TMPDIR to
# ~/.cache/test-tmp; this mounts a RAM disk over that same folder, so no path
# changes and nothing else needs to know.
#
# Why: a test daemon's stores flush the drive, and the drives stall (both of
# the Studio's for 15 s at once, 2026-12-14). cos-daemon's 2,652 tests took
# 436 and 581 s on the drive, 192 and 132 s in memory (B, the same day).
#
# - Gone is safe: not mounted (a restart, a failed attach), the folder is the
#   plain one on the drive, and the log says so.
# - Bounded: a sixteenth of the host's memory, and test-tmp-sweep keeps
#   emptying it. Memory is used only as files are written.
# - Never under /Volumes, so macOS asks for no removable-volume grant.
# - It mounts only over an empty folder nothing holds open, and looks again
#   each minute until it has, so nothing is left hidden underneath.
let
  root = "${config.home.homeDirectory}/.cache/test-tmp";
  log = "${config.home.homeDirectory}/Library/Logs/test-tmp-ram.log";
  mount = pkgs.writeShellScript "test-tmp-ram" ''
    set -eu
    root="''${TEST_TMP_ROOT:-${root}}"
    say() { echo "$(date '+%F %T') $*"; }
    mkdir -p "$root"
    if /sbin/mount | /usr/bin/grep -q " on $root (apfs"; then exit 0; fi
    if [ -n "$(/usr/sbin/lsof -Fn 2>/dev/null | /usr/bin/grep "^n$root/" | /usr/bin/head -1)" ]; then
      say "on the drive: the folder is in use, looking again in a minute"; exit 0
    fi
    # What the mount would cover is hidden from the cleanup and keeps its space,
    # so the folder is emptied first. What no test can still want goes: untouched
    # for an hour (test-tmp-sweep's rule), or from before this boot. Anything
    # newer keeps the folder on the drive, unless TEST_TMP_QUIET=1 vouches that
    # no test is running on this host.
    if [ "''${TEST_TMP_QUIET:-0}" != 1 ]; then
      boot=$(/usr/sbin/sysctl -n kern.boottime | /usr/bin/sed 's/.*{ sec = \([0-9]*\),.*/\1/')
      hour=$(( $(/bin/date +%s) - 3600 ))
      keep=$(( hour > boot ? hour : boot ))
      # Read by value, and a read that fails keeps the folder: never "nothing new".
      times=$(/usr/bin/find -x "$root" -mindepth 1 -maxdepth 1 -exec /usr/bin/stat -f %m {} +) \
        || { say "on the drive: the folder would not read"; exit 1; }
      new=$(echo "$times" | /usr/bin/awk -v k="$keep" '$1 > k {n++} END {print n+0}')
      if [ "$new" != 0 ]; then say "on the drive: $new entries are too new to clear, looking again in a minute"; exit 0; fi
    fi
    /usr/bin/find -x "$root" -mindepth 1 -maxdepth 1 -exec /bin/rm -rfx {} + || true
    if [ -n "$(/bin/ls -A "$root")" ]; then say "on the drive: the folder would not empty"; exit 1; fi
    sectors=$(( $(/usr/sbin/sysctl -n hw.memsize) / 16 / 512 ))
    dev=$(/usr/bin/hdiutil attach -nomount "ram://$sectors" 2>/dev/null | /usr/bin/awk '/^\/dev\//{print $1; exit}')
    [ -n "$dev" ] || { say "on the drive: no RAM disk was made"; exit 1; }
    undo() { /usr/bin/hdiutil detach "$dev" -force >/dev/null 2>&1 || true; say "on the drive: $1"; exit 1; }
    /sbin/newfs_apfs -v test-tmp-ram "$dev" >/dev/null 2>&1 || undo "the RAM disk would not format"
    vol=""
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      cont=$(/usr/sbin/diskutil info "$dev" 2>/dev/null | /usr/bin/awk '/APFS Container:/{print $3}')
      [ -n "$cont" ] && [ -e "/dev/''${cont}s1" ] && { vol="/dev/''${cont}s1"; break; }
      sleep 1
    done
    [ -n "$vol" ] || undo "its volume never appeared"
    /sbin/mount -t apfs -o nobrowse,noatime "$vol" "$root" || undo "it would not mount"
    # Never indexed: Spotlight would read every small file a test writes (D). Said by value, and never a reason to
    # go without.
    /usr/bin/mdutil -i off "$root" >/dev/null 2>&1 || true
    /usr/bin/mdutil -s "$root" 2>&1 | /usr/bin/grep -q 'disabled' || say "Spotlight may index $root: it did not say disabled"
    say "in memory: $(( sectors / 2097152 )) GiB at $root ($dev, $vol)"
  '';
in
{
  launchd.agents.test-tmp-ram = {
    enable = true;
    config = {
      ProgramArguments = [ "${mount}" ];
      StartInterval = 60;
      RunAtLoad = true;
      StandardOutPath = log;
      StandardErrorPath = log;
    };
  };
}
