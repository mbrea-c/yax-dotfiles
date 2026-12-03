# Nix expressions used by default.yax.
{
  "clankbox-plugin" = inputs: pkgs: inputs.clankbox.packages."${pkgs.stdenv.hostPlatform.system}".clankbox;
  "shimPath" = clankbox-plugin: "${clankbox-plugin}/shim.lua";
  "type" = lib: with lib.types; attrsOf bool;
  "description" = ''
            Store path of the clankbox stdio shim, for passing to an MCP client
            as `nvim -l <shimPath>`. Read by the toggleterm AI-CLI keymaps.
          '';
}
