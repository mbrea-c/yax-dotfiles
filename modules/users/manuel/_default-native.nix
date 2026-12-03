# Nix expressions used by default.yax.
{
  "nixos" = user: pkgs: {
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
  "packages" = inputs: pkgs: inputs.blender-autorender.packages.${pkgs.stdenv.hostPlatform.system}.default;
  "packages2" = inputs: pkgs: inputs.yax.packages.${pkgs.stdenv.hostPlatform.system}.default;
}
