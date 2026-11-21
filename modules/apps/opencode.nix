{
  kiln.opencode.homeManager = {
    programs.opencode = {
      enable = true;
      settings = {
        permission = {
          "*" = "ask";
        };
      };
      cli = {
        theme = {
          name = "system";
          mode = "system";
        };
      };
    };
  };
}
