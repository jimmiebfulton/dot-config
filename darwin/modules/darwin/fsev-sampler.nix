{ config, lib, pkgs, ... }:

# fseventsd names its own cause, sampled as root at each alarm (P m/0000000000121696).
#
# Two halves, declared together (P m/0000000000121718), so one drs gives every
# host both:
#
# fsev-watch is a user agent, run as the person from the nix store
# (fsev-watch.zsh, so no agent can edit what runs), kept alive by launchd. It
# writes ~/Library/Logs/anemnez-fsev: inventory.log, alarm.log and each
# alarm-<time>/ snapshot. It reads fseventsd's RSS each minute, and past 2 GB, then at each doubling, samples
# every FSEvents client and judges each one. It can't sample fseventsd itself,
# because that needs root. So each growth case ended in a restart that took the
# evidence with it.
#
# fsev-sampler is a root daemon woken when the watch's alarm.log changes
# (WatchPaths on that one file, which is written only at an alarm, never on the
# busy directory, which fires every 10 s, its throttle, as spotlight.nix found).
# For the newest alarm-<time> snapshot made within the last 15 minutes, once
# each, it writes /var/db/anemnez-fsev/alarm-<time>/fseventsd-sample.txt
# (`sample fseventsd 10`) and fseventsd-heap.txt (`heap -s --forkCorpse`, what
# its growth is made of, read from a corpse fork so the live process isn't
# paused), each bounded, mode 0644 so the person reads them.
#
# Root writes only into that directory of its own (P m/0000000000121711). The
# person's directory is written by every agent, so a root write there, or a
# chown, would follow a planted link to any file on the host. From it the daemon
# takes one name, matched against ^alarm-[0-9TZ]+$, and that entry's
# modification time, and nothing else. It reads fseventsd only. It never
# signals it, and it never writes alarm.log, which would wake itself. What it
# did is said in /var/log/fsev-sampler.log.

let
  cfg = config.anemnez.fsevSampler;
  user = config.system.primaryUser;
  dir = "/Users/${user}/Library/Logs/anemnez-fsev";
  # Root's own, readable by the person: never the person's directory, which any agent can write.
  out = "/var/db/anemnez-fsev";

  # The watch, run as the person: zsh, read verbatim from beside this file.
  watch = pkgs.writeScript "fsev-watch" (builtins.readFile ./fsev-watch.zsh);

  sampler = pkgs.writeShellScript "fsev-sampler" ''
    set -u
    set -C # noclobber: no redirect here writes over a file, or through a link, that is already there
    umask 022
    say() { echo "$(/bin/date -u '+%FT%TZ') $*"; }
    # sample takes its 10 s; a wedged fseventsd can hold either tool: 60 s each. heap reads a
    # corpse fork, so the live fseventsd, which every FSEvents client waits on, is never held
    # for the length of a scan of its heap.
    bounded() { /usr/bin/perl -e 'alarm shift; exec @ARGV or exit 127' 60 "$@"; }
    # Root writes only under ${out}, a directory of its own in /var/db. From the person's
    # directory it reads one name, checked, and one modification time: it never writes, follows
    # or changes ownership of anything there, since every agent can write there as the person.
    /bin/mkdir -p -m 0755 ${out} || exit 1
    if [ -L ${out} ] || [ "$(/usr/bin/stat -f %u ${out})" != 0 ]; then
      say "refused: ${out} isn't a directory root owns"; exit 1
    fi
    [ -d ${dir} ] || exit 0
    name="$(/bin/ls -1t ${dir} 2>/dev/null | /usr/bin/grep -E '^alarm-[0-9TZ]+$' | /usr/bin/head -1)"
    [ -n "$name" ] || exit 0
    # Only a fresh alarm: a snapshot from an earlier fseventsd says nothing of this one. find
    # reads the entry itself, never what a link names.
    if [ -z "$(/usr/bin/find ${dir}/"$name" -maxdepth 0 -mmin -15 2>/dev/null)" ]; then exit 0; fi
    # Once per alarm: mkdir makes the alarm's own directory or fails, the mark and the lock both.
    to=${out}/"$name"
    /bin/mkdir -m 0755 "$to" 2>/dev/null || exit 0
    pid="$(/usr/bin/pgrep -x fseventsd)"
    [ -n "$pid" ] || { say "no fseventsd running for $name"; exit 0; }
    rss="$(/bin/ps -o rss= -p "$pid" | /usr/bin/tr -d ' ')"
    got=""
    if bounded /usr/bin/sample "$pid" 10 -file "$to/fseventsd-sample.txt" >/dev/null 2>&1; then got="sample"
    else say "sample of fseventsd $pid failed or passed 60 s ($name)"; fi
    if bounded /usr/bin/heap -s -H --forkCorpse "$pid" > "$to/fseventsd-heap.txt" 2>&1; then got="$got heap"
    else say "heap of fseventsd $pid failed or passed 60 s ($name)"; fi
    /bin/chmod 0644 "$to"/* 2>/dev/null
    say "fseventsd $pid at rss_kb=$rss: took ''${got:-nothing} into $to"
  '';
in
{
  options.anemnez.fsevSampler.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Watch fseventsd's growth as the person, and sample fseventsd as root at each alarm.";
  };

  config = lib.mkIf cfg.enable {
    launchd.user.agents.fsev-watch = {
      serviceConfig = {
        Label = "ai.anemnez.fsev-watch";
        ProgramArguments = [ "${watch}" ];
        RunAtLoad = true;
        KeepAlive = true;
        # A watch that exits at once is restarted no more than once a minute.
        ThrottleInterval = 60;
        # In Logs itself, which always exists: launchd makes no directory for a log path.
        StandardOutPath = "/Users/${user}/Library/Logs/fsev-watch.log";
        StandardErrorPath = "/Users/${user}/Library/Logs/fsev-watch.log";
      };
    };

    launchd.daemons.fsev-sampler = {
      serviceConfig = {
        Label = "ai.anemnez.fsev-sampler";
        ProgramArguments = [ "${sampler}" ];
        WatchPaths = [ "${dir}/alarm.log" ];
        ThrottleInterval = 30;
        StandardOutPath = "/var/log/fsev-sampler.log";
        StandardErrorPath = "/var/log/fsev-sampler.log";
      };
    };
  };
}
