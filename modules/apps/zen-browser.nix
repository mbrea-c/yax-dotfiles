{ inputs, ... }:
{
  kiln.zen-browser.homeManager = {
    imports = [ inputs.zen-browser.homeModules.beta ];
    programs.zen-browser = {
      enable = true;
    };
  };
}
