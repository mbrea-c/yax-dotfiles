# Nix expressions used by default.yax.
{
  "tyrian" = inputs: pkgs: inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.tyrian;
}
