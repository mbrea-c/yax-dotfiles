{ den, lib, ... }:
let
  mkAspectDag =
    {
      hostName,
      system,
      class ? "nixos",
      pkgs,
    }:
    let
      host = den.hosts.${system}.${hostName};
      aspect = den.ctx.host { inherit host; };

      result =
        den.lib.aspects.fx.pipeline.mkPipeline
          {
            class = class;
            extraHandlers = den.lib.aspects.fx.trace.tracingHandler class;
          }
          {
            self = aspect;
            ctx = { };
          };

      entries = result.state.entries or [ ];

      q = s: "\"${lib.replaceStrings [ "\"" "\\" ] [ "\\\"" "\\\\" ] s}\"";
      # Full provider/name path — matches what chainParent puts in e.parent
      nodeId =
        e:
        let
          provPath = lib.concatStringsSep "/" e.provider;
        in
        if provPath != "" then "${provPath}/${e.name}" else e.name;

      # Deduplicate nodes by full path
      nodeById = builtins.foldl' (
        acc: e: if acc ? ${nodeId e} then acc else acc // { ${nodeId e} = e; }
      ) { } entries;

      nodeLines = lib.concatMapStrings (
        id:
        let
          e = nodeById.${id};
          attrs = lib.concatStringsSep "," (
            lib.optional (e.excluded == true) "style=dashed,color=gray,fontcolor=gray"
            ++ lib.optional (e.hasClass or false) "penwidth=2"
            ++ lib.optional (e.isParametric or false) "shape=ellipse"
            ++ [ "label=${q e.name}" ] # display label is still the bare name
          );
        in
        "  ${q id} [${attrs}];\n"
      ) (builtins.attrNames nodeById);

      # e.parent is already a full path — use nodeId for the child side
      edgeKey = e: "${e.parent}->${nodeId e}";
      seenEdges = builtins.foldl' (
        acc: e: if e.parent != null then acc // { ${edgeKey e} = e; } else acc
      ) { } entries;

      edgeLines = lib.concatMapStrings (e: "  ${q e.parent} -> ${q (nodeId e)};\n") (
        builtins.attrValues seenEdges
      );

      dot = ''
        digraph "aspects_${hostName}_${class}" {  
          rankdir=LR;  
          node [shape=box, fontname="monospace"];  
          // bold border  = aspect contributes a ${class} module  
          // dashed/gray  = excluded (tombstone)  
          // ellipse      = parametric (takes context args)  
        ${nodeLines}  
        ${edgeLines}  
        }  
      '';
    in
    pkgs.writeText "aspect-dag-${hostName}-${class}.dot" dot;

in
{
  perSystem =
    { pkgs, system, ... }:
    let
      hosts = den.hosts.${system} or { };

      # Compute each .dot derivation once
      dagDrvs = lib.mapAttrs (
        hostName: _:
        mkAspectDag {
          inherit hostName system pkgs;
          class = "nixvim";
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

  flake.den = den;
}
