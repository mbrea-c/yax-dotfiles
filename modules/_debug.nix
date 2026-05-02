{
  den,
  lib,
  inputs,
  ...
}:
let
  mkAspectDag =
    {
      hostName,
      system,
      class ? "nixos",
      pkgs,
    }:
    let
      diag = den.lib.diag;

      host = den.hosts.${system}.${hostName};
      graph = diag.graph.simplified (diag.hostContext { inherit host; });

      dot = diag.toMermaid graph;
    in
    pkgs.writeText "aspect-dag-${hostName}-${class}.dot" dot;

  system = "x86_64-linux";
  pkgs = import (inputs.nixpkgs) { inherit system; };

  # Compute each .dot derivation once
  dagDrvs = lib.mapAttrs (
    hostName: _:
    mkAspectDag {
      inherit hostName system pkgs;
      class = "nixvim";
    }
  ) (den.hosts.${system} or { });
  mkApp =
    hostName: dotDrv:
    pkgs.writeShellApplication {
      name = "aspect-dag-${hostName}";
      runtimeInputs = [
        pkgs.graphviz
        pkgs.zathura
      ];
      text = ''
        tmp=$(mktemp --suffix=.pdf)  
        trap 'rm -f "$tmp"' EXIT  
        dot -Tpdf ${dotDrv} -o "$tmp"  
        exec zathura "$tmp"  
      '';
    };
in
{
  # den.stages.flake-packages.includes = [ den.aspects.debug ];
  # den.aspects.debug = {
  #   packages =
  #     { pkgs, ... }:
  #     {
  #       inherit (pkgs) hello;
  #     };
  # };

  flake.packages.${system} = lib.mapAttrs' (
    hostName: dotDrv: lib.nameValuePair "aspect-dag-${hostName}" dotDrv
  ) dagDrvs;

  flake.apps.${system} = lib.mapAttrs' (
    hostName: dotDrv:
    lib.nameValuePair "aspect-dag-${hostName}-preview" {
      type = "app";
      program = lib.getExe (mkApp hostName dotDrv);
    }
  ) dagDrvs;

  # systems = [ "x86_64-linux" ];
  # perSystem =
  #   { pkgs, system, ... }:
  #   let
  #     hosts = den.hosts.${system} or { };

  #     # Compute each .dot derivation once
  #     dagDrvs = lib.mapAttrs (
  #       hostName: _:
  #       mkAspectDag {
  #         inherit hostName system pkgs;
  #         class = "nixvim";
  #       }
  #     ) hosts;

  #     mkApp =
  #       hostName: dotDrv:
  #       pkgs.writeShellApplication {
  #         name = "aspect-dag-${hostName}";
  #         runtimeInputs = [
  #           pkgs.graphviz
  #           pkgs.zathura
  #         ];
  #         text = ''
  #           tmp=$(mktemp --suffix=.pdf)
  #           trap 'rm -f "$tmp"' EXIT
  #           dot -Tpdf ${dotDrv} -o "$tmp"
  #           exec zathura "$tmp"
  #         '';
  #       };
  #   in
  #   {
  #     packages = lib.mapAttrs' (
  #       hostName: dotDrv: lib.nameValuePair "aspect-dag-${hostName}" dotDrv
  #     ) dagDrvs;

  #     apps = lib.mapAttrs' (
  #       hostName: dotDrv:
  #       lib.nameValuePair "aspect-dag-${hostName}-preview" {
  #         type = "app";
  #         program = lib.getExe (mkApp hostName dotDrv);
  #       }
  #     ) dagDrvs;
  #   };

  # flake.den = den;
}
