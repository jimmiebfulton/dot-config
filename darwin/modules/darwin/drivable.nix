{ config, lib, ... }:

# The drivable-host baseline: every swarm Mac, laptops included, can be
# driven by automation (Minion, UI tests) with its console unlocked.
# This is the baseline until Minion's own `host status` / `host prepare`
# affordance owns it (ergon:P/hosts-drivable, asked of K).
#
# What it sets, on AC power only (battery keeps macOS's defaults):
#   the Mac never sleeps; disks never sleep; no standby or Power Nap;
#   wake for network access; the display turns off after `displaySleep`.
# No screen saver. Agents wake the display while they drive
# (caffeinate -du -w <pid>), so no hand-run caffeinate is needed.
#
# What it can't set, only read and name: "require password after the
# display turns off" (sysadminctl -screenLock fails with
# MKBDeviceSetGracePeriod -14 on macOS 26), and Screen Sharing, which
# macOS permits only when turned on in System Settings at the keyboard.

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

      # macOS permits Screen Sharing only when it is turned on in System
      # Settings: a daemon loaded by launchctl listens but refuses every
      # viewer ("Screen Sharing is not permitted"), so this only reads it.
      if /bin/launchctl print system/com.apple.screensharing >/dev/null 2>&1; then
        echo "drivable: Screen Sharing is loaded; if a viewer is refused, turn it off and on in System Settings > General > Sharing" >&2
      else
        echo "drivable: Screen Sharing is off: turn it on in System Settings > General > Sharing (at the keyboard)" >&2
      fi

      lock="$(/usr/bin/sudo -u ${config.system.primaryUser} /usr/sbin/sysadminctl -screenLock status 2>&1 | /usr/bin/sed 's/.*] //')"
      case "$lock" in
        *"is off"*) echo "drivable: screen lock on idle is off" >&2 ;;
        *) echo "drivable: $lock; turn it off in System Settings > Lock Screen > Require password after screen saver begins or display is turned off > Never" >&2 ;;
      esac
    '';
  };
}
