{ config, lib, pkgs, ... }:

# The host's capacity, declared once per host (P's resource grant, 2026-12-23):
# ~/.anemnez/etc/capacity.toml, the one file every taker reads its pool sizes
# from (anemnez-layout capacity/config.rs). `machine` is the slots Herald's
# gates, Horai's sweeps and builds share; `swarm` is the real-swarm slot pool.
# Each host names both in its own hosts/*.nix, sized to its cores and memory,
# and there is no default: a host that says neither is refused at evaluation,
# never left on a one-slot fallback with no word said.
#
# The file is written whole (temp, then rename) as the user at activation, so
# a reader never sees half of it. It is a real file, not a link into the store,
# and nothing else writes it: change a host's values here.
#
# Until the machine-slot pool reads capacity.toml itself, it reads
# /tmp/anemnez-capacity/slots, which macOS clears at boot. A user agent writes
# that count from the same value at load, and activation writes it too.

let
  cfg = config.anemnez.capacity;
  user = config.system.primaryUser;
  home = "/Users/${user}";
  etc = "${home}/.anemnez/etc";
  file = pkgs.writeText "capacity.toml" ''
    # The host's capacity config (anemnez-layout capacity/config.rs), declared in
    # ~/.config/darwin (hosts/*.nix, anemnez.capacity): change it there, never here.
    schema = 1
    # The machine slots Herald's gates, Horai's sweeps and builds share.
    machine = ${toString cfg.machine}
    # The real-swarm slot pool.
    swarm = ${toString cfg.swarm}
  '';
  # The legacy machine-slot count, kept beside the config until the pool reads it.
  slots = pkgs.writeShellScript "capacity-slots" ''
    set -eu
    dir=/tmp/anemnez-capacity
    /bin/mkdir -p "$dir"
    tmp=$(/usr/bin/mktemp "$dir/.slots.XXXXXX")
    printf '%s\n' ${toString cfg.machine} > "$tmp"
    /bin/chmod 644 "$tmp"
    /bin/mv -f "$tmp" "$dir/slots"
  '';
in
{
  options.anemnez.capacity = {
    machine = lib.mkOption {
      type = lib.types.ints.positive;
      description = "The host's machine slots: Herald's gates, Horai's sweeps and builds, at once.";
    };
    swarm = lib.mkOption {
      type = lib.types.ints.positive;
      description = "The host's real-swarm slots.";
    };
  };

  config = {
    system.activationScripts.postActivation.text = lib.mkAfter ''
      /usr/bin/sudo -u ${user} /bin/sh -c '
        set -eu
        /bin/mkdir -p "${etc}"
        tmp=$(/usr/bin/mktemp "${etc}/.capacity.toml.XXXXXX")
        /bin/cat ${file} > "$tmp"
        /bin/chmod 644 "$tmp"
        /bin/mv -f "$tmp" "${etc}/capacity.toml"
      ' || echo "capacity: could not write ${etc}/capacity.toml; the host keeps what it had" >&2
      /usr/bin/sudo -u ${user} ${slots} \
        || echo "capacity: could not write /tmp/anemnez-capacity/slots" >&2
    '';

    launchd.user.agents.capacity-slots.serviceConfig = {
      Label = "ai.anemnez.capacity-slots";
      ProgramArguments = [ "${slots}" ];
      RunAtLoad = true;
    };
  };
}
