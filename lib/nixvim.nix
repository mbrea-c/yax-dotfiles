# Adapt the Nixvim package constructor to Yax’s checked modules/options interface.
{ inputs, system, modules }:
inputs.nixvim.legacyPackages.${system}.makeNixvimWithModule {
  module = modules;
  pkgs = inputs.nixpkgs.legacyPackages.${system};
  extraSpecialArgs = { inherit inputs; };
}
