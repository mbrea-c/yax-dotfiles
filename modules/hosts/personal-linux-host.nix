{ __findFile, ... }:
{
  kiln.personal-linux-host =
    { host, ... }:
    {
      includes = [
        <kiln/basehost>
        <kiln/nix>
        <kiln/network-manager>
      ];

      nixos =
        { pkgs, ... }:
        {
          # Use the systemd-boot EFI boot loader.
          boot.loader.systemd-boot.enable = true;
          boot.loader.systemd-boot.configurationLimit = 16;
          boot.loader.efi.canTouchEfiVariables = true;

          # Kernel package version
          boot.kernelPackages = pkgs.linuxPackages_latest;

          # Set your time zone.
          time.timeZone = "Europe/London";

          hardware = {
            bluetooth = {
              enable = true;
              powerOnBoot = true;
            };
          };

          services = {
            # locate command
            locate = {
              enable = true;
              package = pkgs.plocate;
              # To disable auto updating of db, set to "never"
              interval = "02:15";
            };

            displayManager.ly = {
              enable = true;
              settings = {
                animation = "colormix";
                bigclock = "en";
              };
            };

            avahi = {
              enable = true;
              nssmdns4 = true;
              openFirewall = true;
            };

            # TODO: Do we still need this?
            xserver.enable = true;

            gvfs = {
              # Mount, trash, and other functionality for file managers
              enable = true;
            };

            # Cosmic greeter and DE
            # desktopManager.cosmic.enable = true;
            # displayManager.cosmic-greeter.enable = true;

            # Enable sound.
            pipewire = {
              enable = true;
              pulse.enable = true;
            };

            flatpak.enable = true;
            fwupd.enable = true;
            power-profiles-daemon.enable = true;
            upower = {
              enable = true;
              percentageLow = 15;
              percentageCritical = 5;
              percentageAction = 3;
              criticalPowerAction = "HybridSleep";
            };

            # Enable touchpad support (enabled default in most desktopManager).
            # libinput.enable = true;

            # Enable CUPS to print documents.
            # printing.enable = true;
          };

          # List packages installed in system profile. To search, run:
          # $ nix search wget
          environment.systemPackages = with pkgs; [
            wget
            git
            nix-index
            man-pages
            man-pages-posix
            man-db
          ];

          environment.sessionVariables = {
            EDITOR = "nvim";
          };

          documentation = {
            enable = true;
            dev.enable = true;
            man = {
              enable = true;
              mandoc.enable = false;
              man-db.enable = true;
              cache.enable = true;
            };
            info.enable = true;
            doc.enable = true;
            nixos.enable = true;
          };

          # environment.variables = {
          #   XDG_RUNTIME_DIR = "/run/user/$UID";
          # };

          programs.ssh.startAgent = true;
          programs.zsh.enable = true;
          # Some programs need SUID wrappers, can be configured further or are
          # started in user sessions.
          # programs.mtr.enable = true;
          # programs.gnupg.agent = {
          #   enable = true;
          #   enableSSHSupport = true;
          # };

          networking.firewall = {
            enable = false;
            allowedTCPPorts = [ 7943 ];
            allowedUDPPorts = [
              1337
              34197
            ];
          };

          programs.dconf.enable = true;
        };
    };
}
