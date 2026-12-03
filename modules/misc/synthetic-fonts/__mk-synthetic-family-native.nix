# Nix expressions used by _mk-synthetic-family.yax.
{
  "roots" = pkg: "${pkg}/share/fonts";
  "value" = spec: /* bash */ ''
    mkdir -p "$out/share/fonts/truetype"
    python3 ${./mk-synthetic-family.py} ${spec} "$out/share/fonts/truetype"
  '';
  "value2" = lib: familyName: "synthetic-font-${lib.strings.sanitizeDerivationName familyName}";
}
