{
  lib,
  rustPlatform,
  imagemagick,
  package ? "tyrian",
}:
rustPlatform.buildRustPackage {
  pname = package;
  cargoBuildFlags = [
    "--package"
    package
  ];
  cargoTestFlags = [
    "--package"
    package
  ];
  version = "0.1.0";
  src = lib.cleanSourceWith {
    src = lib.cleanSource ./.;
    filter = path: _: baseNameOf path != "target";
  };
  cargoLock.lockFile = ./Cargo.lock;
  env.TYRIAN_MAGICK = lib.getExe' imagemagick "magick";
  meta.mainProgram = package;
}
