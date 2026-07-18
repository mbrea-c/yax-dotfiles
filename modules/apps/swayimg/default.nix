{
  kiln.swayimg.homeManager = {
    programs.swayimg = {
      enable = true;
      initLua = builtins.readFile ./init.lua;
    };
  };
}
