# Nix expressions used by perijove.yax.
{
  "dependencies" = old: old.dependencies or [ ];
  "dependencies2" = plugin: plugin.pname or "";
  "dependencies3" = inputs: pkgs: inputs.fibrous.packages.${pkgs.stdenv.hostPlatform.system}.default.override;
  "default" = inputs: pkgs: inputs.perijove.packages."${pkgs.stdenv.hostPlatform.system}".perijove.overrideAttrs;
}
