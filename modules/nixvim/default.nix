{
  inputs,
  den,
  lib,
  __findFile,
  ...
}:
{
  den.lib.nixvim.package =
    pkgs: vimAspect: ctx:
    inputs.nixvim.legacyPackages."${pkgs.stdenv.hostPlatform.system}".makeNixvimWithModule {
      inherit pkgs;
      module = den.lib.nixvim.module vimAspect ctx;
    };

  den.lib.nixvim.module =
    nixvimAspect: ctx:
    let
      inherit (den.lib.aspects.fx.handlers) constantHandler;

      nixvimClass =
        { class, aspect-chain }:
        den.provides.forward {
          each = lib.singleton true;
          fromClass = _: "nixvim"; # your custom class name in aspects
          intoClass = _: "nixvimModule"; # whatever class nixvim uses internally
          intoPath = _: [ ]; # or a subpath if needed
          fromAspect = _: lib.head aspect-chain;
        };

      # Provide ctx to the aspect's parametric includes via scope handlers — the
      # way den.lib.aspects.resolve reads context now (it derives ctx from the
      # aspect's __scopeHandlers via ctxFromHandlers). Replaces the deprecated
      # den.lib.parametric.fixedTo, which did exactly this under the hood.
      aspect = {
        includes = [
          nixvimClass
          nixvimAspect
        ];
        __scopeHandlers = constantHandler ctx;
      };

      nixvimModule = den.lib.aspects.resolve "nixvimModule" aspect;
    in
    nixvimModule;

  kiln.nixvim =
    ctx@{ user, ... }:
    {
      homeManager =
        { pkgs, ... }:
        let
          vimPkg = (den.lib.nixvim.package pkgs <kiln/nixvim-config> ctx);
          envVars = {
            EDITOR = "${vimPkg}/bin/nvim";
          };
        in
        {
          home.packages = [
            vimPkg
          ];

          home.sessionVariables = envVars;
          systemd.user.sessionVariables = lib.mkIf pkgs.stdenv.hostPlatform.isLinux envVars;
        };
    };

  perSystem =
    { pkgs, system, ... }:
    {
      packages.nixvim = (den.lib.nixvim.package pkgs <kiln/nixvim-config> { });
    };
}
