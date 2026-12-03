# Nix expressions used by debug.yax.
{
  "host" = den: hostName: system: den.hosts.${system}.${hostName};
  "mkAspectDag" = hostName: "aspect-dag-${hostName}.dot";
  "hosts" = den: system: den.hosts.${system} or { };
  "name" = hostName: "aspect-dag-${hostName}";
  "text" = dotDrv: /* bash */ ''
            tmp=$(mktemp --suffix=.pdf)
            trap 'rm -f "$tmp"' EXIT
            dot -Tpdf ${dotDrv} -o "$tmp"
            exec zathura "$tmp"
          '';
  "packages" = hostName: "aspect-dag-${hostName}";
  "apps" = hostName: "aspect-dag-${hostName}-preview";
}
