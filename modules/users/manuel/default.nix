{
  inputs,
  __findFile,
  ...
}:
{
  # user aspect
  den.aspects.manuel =
    { user, ... }:
    {
      includes = [
        <den/primary-user>

        <kiln/hyprland>
        <kiln/git>
        <kiln/direnv>
        <kiln/flatpak>
        <kiln/zsh>
        <kiln/nushell>
        <kiln/aibox>
        <kiln/opencode>
        <kiln/codex>
        <kiln/nixvim>
        <kiln/neovide>

        <kiln/fonts>
        <kiln/xdg>
        <kiln/tyrian>
        <kiln/gtk>
        <kiln/qt>
        <kiln/virtual-machines>

        <kiln/gaming>

        <kiln/ghostty>
        <kiln/alacritty>
        <kiln/kitty>

        <kiln/discord>

        <kiln/firefox>

        <kiln/swayimg>
        <kiln/zathura>

        <kiln/scripts>

        <kiln/rtl-sdr>
      ];

      nixos =
        { lib, pkgs, ... }:
        {
          # Define a user account. Don't forget to set a password with ‘passwd’.
          users.users."${user.userName}" = {
            isNormalUser = true;
            extraGroups = [
              "wheel"
              "networkmanager"
              "video"
              "input"
              "audio"
              "libirtd"
              "plugdev"
            ]; # Enable ‘sudo’ for the user.
            shell = pkgs.zsh;
            packages = [ ];
            # password = lib.mkForce "test";
          };
        };

      homeManager =
        { pkgs, ... }:
        {

          home.username = "manuel";
          home.homeDirectory = "/home/manuel";
          programs.tyrian.enable = true;

          home.packages =
            (with pkgs; [
              strawberry
              chromium
              thunderbird
              mpv
              obs-studio
              tree
              zed-editor
              pavucontrol
              amdgpu_top
              mission-center
              gnome-system-monitor
              seahorse
              gcc
              rustup
              xrandr
              python314
              fastfetch
              lf
              yazi
              trash-cli
              vulkan-tools
              brightnessctl
              ripgrep
              graphviz
              libheif
              typst
              d-spy
              # TODO(upstream): Re-enable when the fix reaches nixos-unstable.
              # https://github.com/NixOS/nixpkgs/issues/568692
              # https://github.com/NixOS/nixpkgs/pull/569006
              # zotero
              neovide
              teamtype
              transmission_4-gtk

              just

              # xfce.thunar
              # xfce.thunar-archive-plugin
              nemo
              file-roller
              zip
              unzip

              bottom
              shotman

              # ---- Art stuff ----
              blender
              gimp
              libresprite
              # krita # currently failing to build on unstable
              inkscape
            ])
            ++ [
              # inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.tracy
              inputs.blender-autorender.packages.${pkgs.stdenv.hostPlatform.system}.default
              inputs.nix-oxide.packages.${pkgs.stdenv.hostPlatform.system}.default
            ];
          home.sessionPath = [
            "$HOME/.cargo/bin"
            "$HOME/scripts"
          ];
          home.sessionVariables = {
            NIX_CONFIG_PATH = "$HOME/src/nix-dotfiles";
            NIXOS_OZONE_WL = "1";
          };
        };
    };
}
