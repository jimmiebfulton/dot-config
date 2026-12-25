{ config, pkgs, inputs, ... }:

let
  # Where screenshots land. screencapture does not make the folder, and none of
  # the four hosts had it, so a screenshot to a file failed: activation makes it.
  screenshots = "/Users/${config.system.primaryUser}/Documents/Screenshots";
in
{
  # Import all darwin system modules
  imports = [
    ./packages.nix
    ./homebrew.nix
    ./fonts.nix
    ./drivable.nix
    ./spotlight.nix
    ./capacity.nix
    ./fsev-sampler.nix
  ];

  nixpkgs.hostPlatform = "aarch64-darwin";
  nix.enable = false;

  # System configuration
  system = {
    # Required for user-specific options (homebrew, system defaults, etc.)
    primaryUser = "jimmie";
    activationScripts.postActivation.text = ''
      /usr/bin/sudo -u ${config.system.primaryUser} /bin/mkdir -p "${screenshots}" \
        || echo "screencapture: could not make ${screenshots}; screenshots to a file fail until it exists" >&2
    '';
    defaults = {
      NSGlobalDomain = {
        AppleShowAllExtensions = true;
        ApplePressAndHoldEnabled = false;
        NSAutomaticCapitalizationEnabled = false;
        NSAutomaticDashSubstitutionEnabled = false;
        NSAutomaticPeriodSubstitutionEnabled = false;
        NSAutomaticQuoteSubstitutionEnabled = false;
        NSAutomaticSpellingCorrectionEnabled = false;
      };
      dock = {
        autohide = true;
        autohide-delay = 0.0;
        show-recents = false;
        orientation = "right";
      };
      finder = {
        AppleShowAllExtensions = true;
        QuitMenuItem = true;
        FXEnableExtensionChangeWarning = false;
      };

      loginwindow = {
        GuestEnabled = false;
      };

      CustomUserPreferences = {
        "com.apple.finder" = {
          # ShowExternalHardDrivesOnDesktop = false;
          # ShowHardDrivesOnDesktop = false;
          ShowMountedServersOnDesktop = true;
          ShowRemovableMediaOnDesktop = true;
          # _FXSortFoldersFirst = true;
          # FXDefaultSearchScope = "SCcf";
          FXICloudDriveEnabled = 1;
          FXICloudDriveDesktop = 1;
          FXICloudDriveDocuments = 1;
        };
        "com.apple.WindowManager" = {
          EnableStandardClickToShowDesktop = 0; # Click wallpaper to reveal desktop
          StandardHideDesktopIcons = 0; # Show items on desktop
          HideDesktop = 0; # Do not hide items on desktop & stage manager
          StageManagerHideWidgets = 0;
          StandardHideWidgets = 0;
        };
        "com.apple.screencapture" = {
          location = screenshots;
          type = "png";
        };
        # Disable Mission Control keyboard shortcuts
        # 32 = Mission Control (Ctrl+Up)
        # 33 = Application Windows (Ctrl+Down)
        # 34 = Move left a space (Ctrl+Left)
        # 35 = Move right a space (Ctrl+Right)
        "com.apple.symbolichotkeys" = {
          AppleSymbolicHotKeys = {
            "32" = { enabled = false; };  # Disable Ctrl+Up (Mission Control)
            "33" = { enabled = false; };  # Disable Ctrl+Down (Application Windows)
            "34" = { enabled = false; };  # Disable Ctrl+Left (Move left a space)
            "35" = { enabled = false; };  # Disable Ctrl+Right (Move right a space)
          };
        };
      };
    };
    stateVersion = 5;

    # Keyboard configuration
    keyboard = {
      enableKeyMapping = true;
      remapCapsLockToEscape = true;
    };
  };

  # User configuration
  users.users.jimmie = {
    name = "jimmie";
    home = "/Users/jimmie";
    uid = 501;
  };

  # Allow unfree packages and accept Android SDK license
  nixpkgs.config.allowUnfree = true;
  nixpkgs.config.android_sdk.accept_license = true;
  
  # Enable Nix command and flakes
  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    trusted-users = [ "root" "jimmie" ];
  };
}