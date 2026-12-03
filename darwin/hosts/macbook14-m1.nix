{ config, pkgs, inputs, ... }:

{
  # Host-specific configuration for Jimmie-MB14M1: a MacBook 14 M1 on its
  # internal drive only (no /Volumes/AIML), the swarm's first non-voter
  # build host (ergon:P/host-m1-nonvoter).

  imports = [
    ../configuration.nix
  ];

  # The flake entry darwin-rebuild picks by hostname. A fresh macOS calls
  # itself MacBookPro.localdomain; this names it to match its entry.
  networking.hostName = "Jimmie-MB14M1";
  networking.computerName = "Jimmie's MB14M1";

  # launchd hands every job a soft open-files limit of 256. A build's
  # sccache server keeps the limit of whatever first started it, and ~50
  # rustc jobs pass 256 (EMFILE, ergon:E/sccache-server-fd-limit, 12-03).
  # Raise it at boot, before any build.
  launchd.daemons.limit-maxfiles = {
    serviceConfig = {
      Label = "limit.maxfiles";
      ProgramArguments = [ "/bin/launchctl" "limit" "maxfiles" "524288" "524288" ];
      RunAtLoad = true;
    };
  };
}
