#!/bin/zsh
# E's fseventsd watch (2026-12-10, P m/82523): the alarm and the client inventory beside sample.sh's RSS log.
#
# Every 10 minutes: which running processes can hold an FSEvents stream (their image imports FSEventStreamCreate),
# appended to inventory.log. fseventsd's add_client lines no longer reach `log stream` on this macOS, so clients.log
# stopped on 12-03; this reads the images instead.
#
# Each minute: fseventsd's RSS. Past ALARM_KB (2 GB), and again past each doubling, once per fseventsd pid: snapshot
# every FSEvents client (`sample <pid> 1`) into alarm-<time>/, judge each one's notify thread (waiting in
# __CFRunLoopServiceMachPort in most samples is reading, L m/99368; else, or a stopped process, is a stalled subscriber),
# and post the suspects to E, copied to P. Reads only; signals nothing. DRY=1 ALARM_KB=1: one pass, alarm, no post.
out=~/Library/Logs/anemnez-fsev
mkdir -p $out
ALARM_KB=${ALARM_KB:-2097152}
host=$(hostname -s)
typeset -A fsev_image   # image path + mtime -> 1 if it imports FSEventStreamCreate, else 0

clients() {
  ps -axo pid=,comm= | while read -r pid img; do
    [[ $img == /* && -f $img ]] || continue
    key="$img:$(stat -f %m "$img" 2>/dev/null)"
    if [[ -z ${fsev_image[$key]} ]]; then
      if nm -u "$img" 2>/dev/null | grep -q '_FSEventStreamCreate'; then fsev_image[$key]=1; else fsev_image[$key]=0; fi
    fi
    [[ ${fsev_image[$key]} == 1 ]] && print -r -- "$pid $img"
  done
}

judge() { # $1 sample file, $2 pid -> "reading" | "stalled: <frame>" | "no notify thread"
  [[ $(ps -o stat= -p $2 2>/dev/null) == T* ]] && { print "stalled: process stopped (T)"; return; }
  # Judged by the majority of samples (L m/99368): a reader waits in __CFRunLoopServiceMachPort in most of them; one
  # sample off it (a lock taken while handing an event over) is reading, never a stall.
  awk '
    /Thread_[0-9]+.*(notify-rs fsevents loop|FSEvents)/ { inb=1; total=$1+0; blk=""; next }
    all == 0 && /^ +[0-9]+ Thread_/ { all = $1 + 0 }
    / implementation_callback_rpc / { c=$0; sub(/^[ +!:|]*/, "", c); cb += c+0 }
    / receive_and_dispatch_rcv_msg / { r=$0; sub(/^[ +!:|]*/, "", r); rcv += r+0 }
    inb && /Thread_[0-9]+/ { inb=0 }
    inb { blk = blk "\n" $0; if ($0 ~ /__CFRunLoopServiceMachPort/) { m=$0; sub(/^[ +!:|]*/, "", m); wait += m+0 } }
    END {
      # No notify thread (P m/121457): judged by the FSEvents frames. A client in its callback in most samples is
      # stalled there; one that receives and returns is reading; one with no frame at all is idle, which a sample
      # cannot tell from a stream nobody drains (fseventsd itself needs root to sample).
      if (blk == "") {
        if (cb * 2 >= all && all > 0) { print "stalled: in its FSEvents callback " cb "/" all " samples"; exit }
        if (rcv > 0) { print "reading (FSEvents delivering in " rcv "/" all " samples, in callback " cb ")"; exit }
        print "no notify thread, no FSEvents delivery in " all " samples (idle, or a stream never drained)"; exit
      }
      if (total > 0 && wait * 2 >= total) { print "reading (" wait "/" total " samples waiting for events)"; exit }
      n = split(blk, l, "\n"); leaf = l[n]; gsub(/^[ +!:|0-9]*/, "", leaf)
      print "stalled: " wait "/" total " samples waiting for events; deepest: " substr(leaf, 1, 100)
    }' "$1"
}

alarm() { # $1 pid, $2 rss_kb
  local dir=$out/alarm-$(date -u +%Y%m%dT%H%M%SZ) sus="" line unjudged=0
  mkdir -p $dir
  clients > $dir/clients.txt
  while read -r p img; do
    sample $p 1 -file $dir/$p.txt >/dev/null 2>&1 || continue
    line="$p $(ps -o etime= -p $p | tr -d ' ') $img :: $(judge $dir/$p.txt $p)"
    print -r -- "$line" >> $dir/judged.txt
    [[ $line == *"no notify thread"* ]] && (( unjudged++ ))
    [[ $line == *"stalled:"* ]] && sus+="${p} ${img##*/} ($(ps -o etime= -p $p | tr -d ' '));"
  done < $dir/clients.txt
  ps -axo pid,ppid,pgid,etime,stat,command > $dir/ps.txt
  print "$(date -u +%FT%TZ) ALARM fseventsd pid=$1 rss_kb=$2 snapshot=$dir suspects=${sus:-none}" >> $out/alarm.log
  ${DRY:+echo} ~/.anemnez/bin/stoa post --as E --to E --cc P --anyway --subject "fseventsd-$host" \
    "fseventsd on $host at $(( $2 / 1024 )) MB (pid $1), past the alarm. Stalled FSEvents subscribers (not reading, or in their callback, in most samples): ${sus:-none found}; $unjudged more show no FSEvents delivery at all, idle or never drained, which a sample cannot tell apart. Snapshot: $dir (judged.txt, one sample per client). E to read and name the owner." \
    >> $out/alarm.log 2>&1
}

last_inv=0; alarmed_pid=""; next_kb=$ALARM_KB
while true; do
  now=$(date +%s)
  if (( now - last_inv >= 600 )); then
    clients | while read -r p img; do print -r -- "$(date -u +%FT%TZ) $p $(ps -o etime= -p $p | tr -d ' ') $img"; done >> $out/inventory.log
    last_inv=$now
  fi
  f=$(pgrep -x fseventsd); rss=$(ps -o rss= -p $f 2>/dev/null | tr -d ' ')
  if [[ $f != $alarmed_pid ]]; then alarmed_pid=$f; next_kb=$ALARM_KB; fi
  if [[ -n $rss ]] && (( rss > next_kb )); then
    alarm $f $rss
    next_kb=$(( next_kb * 2 ))
  fi
  [[ -n $DRY ]] && break
  sleep 60
done
