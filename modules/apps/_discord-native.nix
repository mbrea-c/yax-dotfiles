# Nix expressions used by discord.yax.
{
  "exec" = pkgs: ''${pkgs.chromium}/bin/chromium --app="https://discord.com"'';
}
