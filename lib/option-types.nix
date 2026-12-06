# Structural write contracts for custom option types in the pinned inputs.
# The owning module still applies its predicate and merge function.
{ lib }:
let
  inherit (lib) mkOption types;
  either = xs: builtins.foldl' types.either (builtins.head xs) (builtins.tail xs);
  fields = attrs: types.submodule { options = lib.mapAttrs (_: type: mkOption { inherit type; }) attrs; };
  inline = fields { _type = types.str; expr = types.str; };
  rawLua = either [ (fields { __raw = types.str; }) (fields { __empty = types.anything; }) inline ];
  scalar = either [ types.bool types.int types.float types.str ];
  gvariant = either [ scalar (types.listOf gvariant) (fields { _type = types.str; type = types.str; value = types.anything; __toString = types.functionTo types.str; }) ];
in {
  "systemd option" = _: types.anything;
  nixpkgs-overlay = _: types.functionTo (types.functionTo types.attrs);
  nixpkgs-config = _: types.either types.attrs (types.functionTo types.attrs);
  rawLua = _: rawLua;
  luaInline = _: inline;
  strLua = _: types.either types.str rawLua;
  gvariant = _: gvariant;
  dagOf = t: let
    value = t.functor.wrapped;
    names = types.listOf types.str;
  in types.attrsOf (types.either value (fields { data = value; before = names; after = names; }));
}
