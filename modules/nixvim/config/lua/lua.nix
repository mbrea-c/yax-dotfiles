# This module just imports all of the active plugin modules
{ den, ... }:
{
  kiln.nixvim.provides.lua = {
    nixvim =
      { lib, ... }:

      let
        directory = ./files;
        files = den.lib.misc.allFilesInDir ".lua" directory;
      in
      {
        extraFiles = builtins.listToAttrs (
          map (file: {
            name = "lua/" + (builtins.baseNameOf file);
            value = {
              source = file;
            };
          }) files
        );

        extraConfigLuaPre = builtins.readFile ./pre.lua;
        extraConfigLua = builtins.readFile ./mid.lua;
        extraConfigLuaPost = builtins.readFile ./post.lua;
      };
  };
}
