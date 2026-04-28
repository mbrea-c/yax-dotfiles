{ pkgs, ... }:
{
  extraPackages = with pkgs; [ ripgrep ];
}
