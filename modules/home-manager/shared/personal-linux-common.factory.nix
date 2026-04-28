# This is a module factory
params@{
  blender-autorender,
  nix-colors,
  nix-color-utils,
  nixvim,
  ...
}:
{
  pkgs,
  lib,
  config,
  ...
}:
let
  flakeRoot = ../../../.;
  scripts = (import ../../../scripts/scripts.nix) { inherit pkgs; };
in
{
  imports = [
    nix-colors.homeManagerModules.default
    (import ./hyprland.factory.nix params)
    # ./sway/swayx.nix
    # ./sway/sway-home-deps.nix
    ./virtual-machines.nix
    (import ./vim.factory.nix params)
    ./swayimg.nix
    ./opencode.nix
    (import (flakeRoot + /modules/shared/dotcolors.factory.nix) params)
  ];
  home.packages = lib.lists.unique scripts;
}
