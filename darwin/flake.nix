{
  description = "Jimmie's nix-darwin system flake";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

    darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-homebrew.url = "github:zhaofengli-wip/nix-homebrew";

    # Optional: Declarative tap management
    homebrew-core = {
      url = "github:homebrew/homebrew-core";
      flake = false;
    };
    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };
    archetect-tap = {
      url = "github:archetect/homebrew-tap";
      flake = false;
    };
    nikitabobko-tap = {
        url = "github:nikitabobko/homebrew-tap";
        flake = false;
    };
    p6m-tap = {
      url = "github:p6m-dev/homebrew-tap";
      flake = false;
    };
    atlassian-acli-tap = {
      url = "github:atlassian/homebrew-acli";
      flake = false;
    };
  };

  outputs = inputs@{ self, darwin, nixpkgs, home-manager, nix-homebrew, homebrew-core, homebrew-cask, archetect-tap, nikitabobko-tap, p6m-tap, atlassian-acli-tap }:
  let
    # Common configuration shared across all hosts
    mkDarwinSystem = hostConfig: darwin.lib.darwinSystem {
      modules = [
        hostConfig
        home-manager.darwinModules.home-manager
        {
          home-manager.useGlobalPkgs = true;
          home-manager.useUserPackages = true;
          # Back up (rather than abort on) pre-existing files that
          # home-manager wants to manage, e.g. a stray ~/.zprofile.
          home-manager.backupFileExtension = "hm-backup";
          home-manager.users.jimmie = import ./modules/home.nix;
        }
        nix-homebrew.darwinModules.nix-homebrew
        {
          nix-homebrew = {
            enable = true;
            enableRosetta = false;
            user = "jimmie";
            # Fully declarative (symlinked) taps. macOS 26 Tahoe ships
            # openrsync as /usr/bin/rsync, which exits 23 syncing the
            # read-only nix-store tap sources; with mutableTaps = true
            # that aborts `setup-homebrew` (set -euo pipefail), which
            # aborts the whole darwin activation before /run/current-system
            # and home-manager are updated. Immutable taps skip rsync.
            mutableTaps = false;
            taps = {
              "homebrew/homebrew-core" = homebrew-core;
              "homebrew/homebrew-cask" = homebrew-cask;
              "archetect/homebrew-tap" = archetect-tap;
              "atlassian/homebrew-acli" = atlassian-acli-tap;
              "nikitabobko/homebrew-tap" = nikitabobko-tap;
              "p6m-dev/homebrew-tap" = p6m-tap;
            };
            autoMigrate = true;
          };
        }
      ];
      specialArgs = { inherit inputs; };
    };
  in
  {
    # Entries are named by each host's LocalHostName, which darwin-rebuild
    # looks up (hosts renamed 2026-12-06).
    darwinConfigurations = {
      "Jimmie-MB16M4" = mkDarwinSystem ./hosts/macbook16.nix;
      "Jimmie-MB14M3" = mkDarwinSystem ./hosts/macbook14.nix;
      "Jimmie-MSM3" = mkDarwinSystem ./hosts/mac-studio.nix;
      "Jimmie-MB14M1" = mkDarwinSystem ./hosts/macbook14-m1.nix;
    };
  };

}
