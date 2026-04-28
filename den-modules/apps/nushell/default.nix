{
  kiln.nushell.homeManager = {
    programs.nushell = {
      enable = true;
      extraConfig = builtins.readFile ./config.nu;

      shellAliases = {
        gst = "git status";
        vim = "nvim";
        glog = "git log --oneline";
      };
    };
  };
}
