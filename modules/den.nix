{
  inputs,
  den,
  lib,
  ...
}:
{
  imports = [
    inputs.den.flakeModule
    (inputs.den.namespace "kiln" true)
  ];

  den.schema.host.includes = [ den.batteries.user-aspects ];

  _module.args.__findFile = den.lib.__findFile;

  den.lib.parametricExtra.expandsDefault =
    attrs:
    den.lib.parametric.withOwn (
      aspect: ctx: den.lib.parametric.atLeast aspect (lib.recursiveUpdate attrs ctx)
    );
}
