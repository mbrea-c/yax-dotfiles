{ ... }:
{
  kiln.codex.homeManager =
    { pkgs, ... }:
    {
      home.packages = [
        pkgs.codex
        pkgs.codex-acp
      ];
    };
}
