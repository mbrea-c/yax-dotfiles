{
  kiln.nixvim.provides.plugin-tabby.nixvim =
    { pkgs, ... }:
    {
      opts = {
        showtabline = 2;
      };
      extraPlugins = [ { plugin = pkgs.vimPlugins.tabby-nvim; } ];
      extraConfigLua = builtins.readFile ./tabby.lua;
    };
}
