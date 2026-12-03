# Nix expressions used by neogit.yax.
{
  "__raw" = /* lua */ ''
          function()
            require('neogit').open({ cwd = vim.fn.expand("%:p:h") })
          end
        '';
}
