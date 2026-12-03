# Nix expressions used by default.yax.
{
  "package" = inputs: pkgs: inputs.nixvim.legacyPackages."${pkgs.stdenv.hostPlatform.system}".makeNixvimWithModule;
  "EDITOR" = vimPkg: "${vimPkg}/bin/nvim";
}
