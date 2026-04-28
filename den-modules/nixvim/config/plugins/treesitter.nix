{
  kiln.nixvim.provides.plugin-treesitter.nixvim = {
    plugins = {
      treesitter = {
        enable = true;
        settings = {
          highlight.enable = true;
        };
      };
    };
  };
}
