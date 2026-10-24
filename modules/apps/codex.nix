{ ... }:
{
  kiln.codex.homeManager =
    { pkgs, ... }:
    {
      programs.codex.enable = true;
      home.packages = [ pkgs.codex-acp ];
    };
}
