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
#   - spotlight-volumes-off, a root daemon that wakes on every change to
#     /Volumes and turns indexing off on each mounted volume that is not
#     internal: `mdutil -i off`, the mechanism that keeps /Volumes/AIML off
#     today. It holds before mds rereads its preferences.
#   - Neither writes a .metadata_never_index: mdutil's own state is kept on the
#     volume and needs no marker.
#
# Folders in the Data volume (`exclusions`): Spotlight's Search Privacy list,
# the Exclusions array of the Data volume's VolumeConfiguration.plist. The file
# is root's, under a folder TCC guards, so the write needs darwin-rebuild run as
# root from a terminal with Full Disk Access (WezTerm, or Remote Login, both of
# which hold it). When it cannot read the file, activation names each folder to
# add by hand in System Settings > Spotlight > Search Privacy. Folder markers
# (.metadata_never_index below a volume root, a .noindex name) are not used:
# the first is read only at a volume root, and the second renames the folder.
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
        *disabled*) ;;
        *)
          bounded /usr/bin/mdutil -i off "$mp" >/dev/null 2>&1 || true
          after="$(bounded /usr/bin/mdutil -s "$mp" 2>&1 || true)"
          case "$after" in
            *disabled*) say "off: $mp" ;;
            *) say "still on: $mp: $(printf '%s' "$after" | /usr/bin/tr '\n' ' ')" ;;
          esac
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
        "${home}/anemnez"
        "${home}/work"
        "${home}/.anemnez" # Horai homes and build dirs, Herald state, the build root when there is no AIML
        "${home}/.cargo"
        "${home}/.rustup"
        "${home}/Library/Developer"
        "${home}/Library/Caches"
      ];
      description = "Data-volume folders in Spotlight's Search Privacy list. A folder that does not exist yet is named and skipped.";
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
        WatchPaths = [ "/Volumes" ];
        RunAtLoad = true;
        ThrottleInterval = 10;
        StandardOutPath = "/var/log/spotlight-volumes-off.log";
        StandardErrorPath = "/var/log/spotlight-volumes-off.log";
      };
    };

    system.activationScripts.postActivation.text = lib.mkAfter ''
      echo "spotlight: off for every external volume (ExternalVolumesIgnore, spotlight-volumes-off)" >&2
      plist=/System/Volumes/Data/.Spotlight-V100/VolumeConfiguration.plist
      pb=/usr/libexec/PlistBuddy
      if ! $pb -c 'Print' "$plist" >/dev/null 2>&1; then
        echo "spotlight: cannot read $plist (run darwin-rebuild from a terminal with Full Disk Access); add each of these in System Settings > Spotlight > Search Privacy (+):" >&2
        for p in ${lib.escapeShellArgs cfg.exclusions}; do echo "spotlight:   $p" >&2; done
      else
        $pb -c 'Print :Exclusions' "$plist" >/dev/null 2>&1 || $pb -c 'Add :Exclusions array' "$plist"
        have="$($pb -c 'Print :Exclusions' "$plist" 2>/dev/null | /usr/bin/sed -n 's/^ *\(\/.*\)$/\1/p')"
        added=0
        for p in ${lib.escapeShellArgs cfg.exclusions}; do
          if [ ! -e "$p" ]; then echo "spotlight: $p does not exist here, not excluded" >&2; continue; fi
          if printf '%s\n' "$have" | /usr/bin/grep -qxF "$p"; then continue; fi
          $pb -c "Add :Exclusions: string $p" "$plist" && added=$((added + 1)) \
            || echo "spotlight: could not add $p; add it in System Settings > Spotlight > Search Privacy" >&2
        done
        if [ "$added" != 0 ]; then
          # mds reads the list when it starts: restart it once so the new
          # entries take, and it purges what they cover from the index.
          echo "spotlight: $added folders added to Search Privacy; restarting mds" >&2
          /bin/launchctl kickstart -k system/com.apple.metadata.mds 2>/dev/null \
            || echo "spotlight: mds would not restart; the exclusions take at the next restart" >&2
        fi
      fi
    '';
  };
}
