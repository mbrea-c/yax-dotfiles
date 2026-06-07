{
  inputs,
  den,
  lib,
  ...
}:
let
  mkAspectDag =
    {
      hostName,
      system,
      pkgs,
    }:
    let
      diag = inputs.den-diagram.lib;

      host = den.hosts.${system}.${hostName};
      # 1. Capture — runs in den, produces trace data
      captured = den.lib.capture.captureWithPathsWith {
        classes = [
          "nixos"
          "homeManager"
          "nixvim"
        ];
        root = den.lib.resolveEntity "host" { inherit host; };
        ctx = { inherit host; };
      };

      # 2. Graph — builds format-agnostic IR from trace entries
      g = diag.context {
        entries = captured.entries;
        ctxTrace = captured.ctxTrace;
        name = host.name;
      };

      dot = diag.toDot g;
    in
    pkgs.writeText "aspect-dag-${hostName}.dot" dot;
in
{
  systems = [ "x86_64-linux" ];
  perSystem =
    { pkgs, system, ... }:
    let
      hosts = den.hosts.${system} or { };

      # Compute each .dot derivation once
      dagDrvs = lib.mapAttrs (
        hostName: _:
        mkAspectDag {
          inherit hostName system pkgs;
        }
      ) hosts;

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
      packages = lib.mapAttrs' (
        hostName: dotDrv: lib.nameValuePair "aspect-dag-${hostName}" dotDrv
      ) dagDrvs;

      apps = lib.mapAttrs' (
        hostName: dotDrv:
        lib.nameValuePair "aspect-dag-${hostName}-preview" {
          type = "app";
          program = lib.getExe (mkApp hostName dotDrv);
        }
      ) dagDrvs;
    };
}
