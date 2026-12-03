# Nix expressions used by neominimap.yax.
{
  "default" = inputs: pkgs: inputs.neominimap.packages."${pkgs.stdenv.hostPlatform.system}".neominimap;
  "__raw" = /* lua */ ''
              function()
                return vim.o.columns >= 100
              end
            '';
}
