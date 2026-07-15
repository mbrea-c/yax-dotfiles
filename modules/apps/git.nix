{
  kiln.git.homeManager = {
    programs.git = {
      enable = true;
      settings = {
        user = {
          name = "Manuel Brea Carreras";
          email = "m.brea.carreras@gmail.com";
        };
        pull = {
          rebase = true;
        };
        push = {
          recurseSubmodules = "check";
        };
      };
      lfs.enable = true;
      signing.format = "openpgp";
    };
  };
}
