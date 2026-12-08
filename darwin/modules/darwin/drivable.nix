{ config, lib, ... }:

# The drivable-host baseline: every swarm Mac, laptops included, can be
# driven by automation (Minion, UI tests) with its console unlocked.
# This is the baseline until Minion's own `host status` / `host prepare`
# affordance owns it (ergon:P/hosts-drivable, asked of K).
#
# What it sets, on AC power only (battery keeps macOS's defaults):
#   the Mac never sleeps; disks never sleep; no standby or Power Nap;
#   wake for network access; the display turns off after `displaySleep`.
# No screen saver. Screen Sharing is on, so a locked screen can be
# unlocked from another host. Agents wake the display while they drive
# (caffeinate -du -w <pid>), so no hand-run caffeinate is needed.
#
# What it can't set: "require password after the display turns off"
# needs the person's password (sysadminctl -screenLock off -password -).
# Activation reads it and says so, by host.

let
  cfg = config.anemnez.drivable;
in
{
  options.anemnez.drivable = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Apply the drivable-host baseline.";
    };
    displaySleep = lib.mkOption {
      type = lib.types.int;
      default = 10;
      description = "Minutes on AC before the display turns off (0 = never).";
    };
  };

  config = lib.mkIf cfg.enable {
    system.activationScripts.postActivation.text = lib.mkAfter ''
      echo "drivable: AC power: never sleep, display off after ${toString cfg.displaySleep} min" >&2
      /usr/bin/pmset -c sleep 0 disksleep 0 standby 0 powernap 0 womp 1 tcpkeepalive 1 \
        displaysleep ${toString cfg.displaySleep} || echo "drivable: pmset refused" >&2

      echo "drivable: no screen saver" >&2
      /usr/bin/sudo -u ${config.system.primaryUser} \
        /usr/bin/defaults -currentHost write com.apple.screensaver idleTime -int 0 || true

      if /bin/launchctl print system/com.apple.screensharing >/dev/null 2>&1; then
        echo "drivable: Screen Sharing is on" >&2
      else
        /bin/launchctl enable system/com.apple.screensharing 2>/dev/null
        /bin/launchctl bootstrap system /System/Library/LaunchDaemons/com.apple.screensharing.plist 2>/dev/null
        if /bin/launchctl print system/com.apple.screensharing >/dev/null 2>&1; then
          echo "drivable: Screen Sharing turned on" >&2
        else
          echo "drivable: Screen Sharing is off: turn it on in System Settings > General > Sharing" >&2
        fi
      fi

      lock="$(/usr/bin/sudo -u ${config.system.primaryUser} /usr/sbin/sysadminctl -screenLock status 2>&1 | /usr/bin/sed 's/.*] //')"
      case "$lock" in
        *"is off"*) echo "drivable: screen lock on idle is off" >&2 ;;
        *) echo "drivable: $lock; to turn it off (your password): sysadminctl -screenLock off -password -" >&2 ;;
      esac
    '';
  };
}
