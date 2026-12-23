{ config, lib, pkgs, ... }:

# Spotlight indexes what the person searches, and nothing the swarm writes
# (the User, 2026-12-22 via P: "I RARELY use it... we definitely don't want it
# indexing external volumes, or my project directories"). Spotlight stays on
# for the system, /Applications, ~/Documents and Dropbox: Raycast and file
# search read them.
#
# External volumes, today's and any attached later, three ways:
#   - ExternalVolumesIgnore in /Library/Preferences/com.apple.SpotlightServer:
#     mds on macOS 27 carries the key and logs '"ExternalVolumesIgnore" is set.
#     All external volumes (except backup) will be ignored' when it reads it.
#     Read at mds start, so it holds from the next restart of mds.
#   - spotlight-volumes-off, a root daemon that wakes on every mount
#     (StartOnMount) and turns indexing off on each mounted volume that is not
#     internal and says "Indexing enabled": `mdutil -i off`, the mechanism that
#     keeps /Volumes/AIML off today. It holds before mds rereads its
#     preferences. It never wakes on /Volumes changing (WatchPaths): woken that
#     way it ran every 10 s, its throttle, on the three hosts with AIML
#     (2026-12-22), each run trying `mdutil -i off` on a volume mdutil can't
#     resolve from launchd's context.
#   - Neither writes a .metadata_never_index: mdutil's own state is kept on the
#     volume and needs no marker.
#
# Folders in the Data volume (`exclusions`): Spotlight's Search Privacy list,
# the Exclusions array of the Data volume's VolumeConfiguration.plist. macOS
# refuses root's write there even with Full Disk Access, so the list is the
# person's: activation names each folder still to add in System Settings >
# Spotlight > Search Privacy, reading the file when it can to skip the ones in.
# Folder markers (.metadata_never_index below a volume root, a .noindex name)
# are not used: the first is read only at a volume root, and the second renames
# the folder.
#
# Not touched here: corespotlightd, the CoreSpotlight index of what apps donate.
# Its load on the Studio is Apple Intelligence's knowledge updater and Shortcuts'
# App Intents index re-reading every newly registered .app bundle (E,
# 2026-12-22); no path or volume setting reaches it.

let
  cfg = config.anemnez.spotlight;
  home = "/Users/${config.system.primaryUser}";

  volumesOff = pkgs.writeShellScript "spotlight-volumes-off" ''
    set -u
    say() { echo "$(/bin/date '+%F %T') $*"; }
    # A sleeping or failing disk can hold mdutil: give each call 30 s.
    bounded() { /usr/bin/perl -e 'alarm shift; exec @ARGV or exit 127' 30 "$@"; }
    /sbin/mount | /usr/bin/sed -n 's#^.* on \(/Volumes/[^(]*\) (.*$#\1#p' | while IFS= read -r mp; do
      mp="''${mp% }"
      [ -d "$mp" ] || continue
      info="$(bounded /usr/sbin/diskutil info "$mp" 2>/dev/null || true)"
      # Internal volumes (Recovery, the boot disk's own) keep Spotlight's default;
      # everything else (USB, Thunderbolt, network, disk images) goes off.
      if printf '%s\n' "$info" | /usr/bin/grep -Eq '^ *Device Location: *Internal'; then continue; fi
      status="$(bounded /usr/bin/mdutil -s "$mp" 2>&1 || true)"
      case "$status" in
        *"Indexing enabled"*)
          bounded /usr/bin/mdutil -i off "$mp" >/dev/null 2>&1 || true
          after="$(bounded /usr/bin/mdutil -s "$mp" 2>&1 || true)"
          case "$after" in
            *disabled*) say "off: $mp" ;;
            *) say "still on: $mp: $(printf '%s' "$after" | /usr/bin/tr '\n' ' ')" ;;
          esac
          ;;
        *disabled*) ;;
        *)
          # An answer that is neither (mdutil can't resolve the path from here):
          # nothing to turn off, said once until it changes.
          line="unread: $mp: $(printf '%s' "$status" | /usr/bin/tr '\n' ' ')"
          if [ "$line" != "$(/usr/bin/tail -1 /var/log/spotlight-volumes-off.log 2>/dev/null | /usr/bin/cut -d' ' -f3-)" ]; then say "$line"; fi
          ;;
      esac
    done
  '';
in
{
  options.anemnez.spotlight = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Keep Spotlight off external volumes and the swarm's folders.";
    };
    exclusions = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "${home}/personal" # project checkouts, their target/ and .build/
        "${home}/work"
        "${home}/.anemnez" # Horai homes and build dirs, Herald state, the build root when there is no AIML
        "${home}/.cargo"
        "${home}/.rustup"
        "${home}/Library/Developer"
        "${home}/Library/Caches"
      ];
      description = "Data-volume folders for Spotlight's Search Privacy list, each without a space. Activation names the ones on this host until the list it named is unchanged.";
    };
  };

  config = lib.mkIf cfg.enable {
    system.defaults.CustomSystemPreferences."/Library/Preferences/com.apple.SpotlightServer" = {
      ExternalVolumesIgnore = true;
    };

    launchd.daemons.spotlight-volumes-off = {
      serviceConfig = {
        Label = "ai.anemnez.spotlight-volumes-off";
        ProgramArguments = [ "${volumesOff}" ];
        StartOnMount = true;
        RunAtLoad = true;
        ThrottleInterval = 10;
        StandardOutPath = "/var/log/spotlight-volumes-off.log";
        StandardErrorPath = "/var/log/spotlight-volumes-off.log";
      };
    };

    system.activationScripts.postActivation.text = lib.mkAfter ''
      echo "spotlight: off for every external volume (ExternalVolumesIgnore, spotlight-volumes-off)" >&2
      # The Search Privacy list can't be declared: root's write to
      # .Spotlight-V100 is refused even from a terminal with Full Disk Access
      # ("Operation not permitted", MB14M3 2026-12-22). Activation only reads it,
      # and names each folder still to add by hand. PlistBuddy's Print says
      # "Will Create" and succeeds on a missing file, so readability is tested
      # with -r, never with Print.
      plist=/System/Volumes/Data/.Spotlight-V100/VolumeConfiguration.plist
      # What was last named, so a host whose list is unchanged reads quiet.
      named=/var/db/anemnez-spotlight-named
      want=""
      for p in ${lib.escapeShellArgs cfg.exclusions}; do
        if [ -e "$p" ]; then want="$want $p"; fi
      done
      want="''${want# }"
      todo=""
      if [ -r "$plist" ]; then
        have="$(/usr/libexec/PlistBuddy -c 'Print :Exclusions' "$plist" 2>/dev/null | /usr/bin/sed -n 's/^ *\(\/.*\)$/\1/p')"
        for p in $want; do
          if ! printf '%s\n' "$have" | /usr/bin/grep -qxF "$p"; then todo="$todo $p"; fi
        done
      elif [ "$(cat "$named" 2>/dev/null)" != "$want" ]; then
        todo=" $want"
      fi
      if [ -n "$todo" ]; then
        echo "spotlight: add each of these in System Settings > Spotlight > Search Privacy (+), if not there yet:" >&2
        for p in $todo; do echo "spotlight:   $p" >&2; done
        printf '%s\n' "$want" > "$named"
      fi
    '';
  };
}
