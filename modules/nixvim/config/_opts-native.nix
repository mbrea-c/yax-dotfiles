# Nix expressions used by opts.yax.
{
  "extraConfigLuaPre" = /* lua */ ''
          vim.diagnostic.config({ 
            virtual_text = false,
            virtual_lines = false,
          })
        '';
}
