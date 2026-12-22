{ config, lib, pkgs, ... }:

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
#
# Developer tools (the User's policy, 2026-12-21 via P: macOS permissions
# and grants the swarm relies on are declared here once, never granted by
# hand on one host): developer mode is turned on (DevToolsSecurity), and
# every launcher of builds and tests is expected in Privacy & Security >
# Developer Tools, so what it starts runs without a Gatekeeper assessment
# on its first exec. That list lives in TCC's database, which SIP keeps from
# any process without Full Disk Access, and TCC charges a read made from
# darwin-rebuild to the terminal it runs in. Full Disk Access for the
# terminal would pass to every session run from it, so no read is made here
# (D, 2026-12-22): the grant is proven by behaviour, first-exec reds and
# syspolicyd's assessments per minute on each host (E,
# ergon:E/first-exec-waits-on-gatekeeper). This names the launchers and the
# click that adds each one.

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
    developerTools = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      # The roots, never their children (D, 2026-12-22, from E's sweep): TCC
      # charges an exec to its responsible process, and every launchd-started
      # process is its own, so a granted root covers what it starts (cargo,
      # rustc, prova, sccache) and a child's own row is never read. Each is a
      # team build named by bundle id or installed path; its grant lasts once
      # the house requirement (team OU) is in its signature. `drivable-roots`
      # lists this host's live roots, to find one missing here.
      default = let
        support = "/Users/${config.system.primaryUser}/Library/Application Support/Anemnez/fabricd";
      in [
        "com.github.wez.wezterm" # the terminal every lane session runs under
        "ai.anemnez.herald" # gates: cargo, rustc, prova, sccache, horai
        "ai.anemnez.agora" # archetect, prova, stoad
        "ai.anemnez.horaid" # horai
        "${support}/bin/fabricd"
      ];
      description = "Roots expected in Privacy & Security > Developer Tools, by bundle id or path.";
    };
    developerToolsExtra = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "This host's further roots, from `drivable-roots` run on it (substrated, the horai tool where they run).";
    };
  };

  config = lib.mkIf cfg.enable {
    # Each live root and what it launches, by TCC's own attribution: read
    # only, run as the user, signals nothing (D, 2026-12-22).
    environment.systemPackages = [ (pkgs.writeShellScriptBin "drivable-roots" (builtins.readFile ./drivable-roots.sh)) ];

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

      echo "drivable: developer mode on" >&2
      /usr/sbin/DevToolsSecurity -enable >/dev/null 2>&1 || echo "drivable: DevToolsSecurity -enable refused" >&2

      # Remote Login keeps Full Disk Access (the User, 2026-12-22): agents in
      # this private swarm deploy, troubleshoot and rescue over ssh, including
      # /Volumes/AIML (Herald's work, gate trees, the build root), and Remote
      # Login offers nothing narrower. Lanes under WezTerm hold the same reach
      # locally. Products still narrow to named services. It is a TCC grant,
      # so it is named here, never read or written.
      echo "drivable: Remote Login: keep \"Allow full disk access for remote users\" on in System Settings > General > Sharing > Remote Login (i)" >&2

      # Never read here: a read needs Full Disk Access in the terminal, which
      # the standard refuses (D, 2026-12-22). Proven by behaviour instead.
      echo "drivable: Developer Tools is proven by behaviour (first-exec reds, syspolicyd per minute), not read here; each of these belongs in System Settings > Privacy & Security > Developer Tools (+, then turn it on):" >&2
      for client in ${lib.escapeShellArgs (cfg.developerTools ++ cfg.developerToolsExtra)}; do
        echo "drivable:   $client" >&2
      done
    '';
  };
}
