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
      };
      lfs.enable = true;
      signing.format = "openpgp";
    };
  };
}
