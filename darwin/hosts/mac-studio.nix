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
}
