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
}
