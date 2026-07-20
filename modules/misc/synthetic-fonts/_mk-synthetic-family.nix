{
  lib,
  runCommand,
  python3,
  writeText,
}:

{
  familyName,
  faces,
  sourcePackages,
}:

let
  pyEnv = python3.withPackages (ps: [ ps.fonttools ]);

  spec = writeText "synthetic-family-spec.json" (
    builtins.toJSON {
      inherit familyName;
      roots = map (pkg: "${pkg}/share/fonts") sourcePackages;
      faces = lib.mapAttrs (_: face: { inherit (face) family style; }) faces;
    }
  );
in
runCommand "synthetic-font-${lib.strings.sanitizeDerivationName familyName}"
  {
    nativeBuildInputs = [ pyEnv ];
    passthru = { inherit familyName; };
  }
  ''
    mkdir -p "$out/share/fonts/truetype"
    python3 ${./mk-synthetic-family.py} ${spec} "$out/share/fonts/truetype"
  ''
