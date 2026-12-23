{ config, pkgs, inputs, ... }:

{
  # Host-specific configuration for Jimmie-Mac-Studio
  
  imports = [
    ../configuration.nix
  ];

  # The person's own seat: keep the display on longer before it sleeps.
  anemnez.drivable.displaySleep = 30;

  # One name per host (the User, 2026-12-06): HostName, LocalHostName and
  # ComputerName all match the flake entry darwin-rebuild picks by name.
  networking.hostName = "Jimmie-MSM3";
  networking.computerName = "Jimmie-MSM3";

  # Developer Tools roots this host runs beyond the shared ones (E's
  # responsible-pid sweep, 2026-12-22; `drivable-roots` lists them live).
  anemnez.drivable.developerToolsExtra = [
    "ai.anemnez.substrated" # lane sessions
    "/Users/${config.system.primaryUser}/Library/Application Support/Anemnez/fabricd/tools/horai/bin/horai" # sweeps, git, ssh
  ];

  # The host's capacity (modules/darwin/capacity.nix), as L wrote and read it
  # back on 2026-12-23 (L m/117331): 28 cores: load sat at 49-54 with 6 of 6 taken (E, 12-23), so 4 until load holds near the core count.
  anemnez.capacity = { machine = 4; swarm = 2; };
}
