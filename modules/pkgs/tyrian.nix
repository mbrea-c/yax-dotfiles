{
  perSystem = { pkgs, ... }: {
    packages.tyrian = pkgs.callPackage ../../packages/tyrian { };
    packages.tyrian-ui = pkgs.callPackage ../../packages/tyrian { package = "tyrian-ui"; };
  };
}
