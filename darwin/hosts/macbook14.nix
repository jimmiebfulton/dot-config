{ config, pkgs, inputs, ... }:

{
  # Host-specific configuration for Jimmie-Macbook14-M3
  # Currently no host-specific settings, but this provides a place for them
  
  # Example host-specific settings that could be added:
  # - Hardware-specific optimizations
  # - Display scaling settings
  # - Performance profiles
  # - Host-specific environment variables
  
  imports = [
    ../configuration.nix
  ];

  # One name per host (the User, 2026-12-06): HostName, LocalHostName and
  # ComputerName all match the flake entry darwin-rebuild picks by name.
  networking.hostName = "Jimmie-MB14M3";
  networking.computerName = "Jimmie-MB14M3";

  # Developer Tools roots this host runs beyond the shared ones (E's
  # responsible-pid sweep, 2026-12-22; `drivable-roots` lists them live).
  anemnez.drivable.developerToolsExtra = [
    "ai.anemnez.substrated" # lane sessions
    "/Users/${config.system.primaryUser}/Library/Application Support/Anemnez/fabricd/tools/horai/bin/horai" # sweeps, git, ssh
  ];

  # The host's capacity (modules/darwin/capacity.nix), as L wrote and read it
  # back on 2026-12-23 (L m/117331): as its slots file said; swarm 2 (P m/117319).
  anemnez.capacity = { machine = 3; swarm = 2; };
}
