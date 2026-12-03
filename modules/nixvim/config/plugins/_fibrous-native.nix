# Nix expressions used by fibrous.yax.
{
  "extraPlugins" = inputs: pkgs: inputs.fibrous.packages.${pkgs.stdenv.hostPlatform.system}.default.override;
  "__raw" = /* lua */ ''
            function()
              require("flash").jump({
                -- wrap=true labels matches before the cursor too (else forward-only
                -- in the current window); let flash's default labeler assign labels.
                search = {
                  multi_window = true,
                  wrap = true,
                  incremental = false,
                  max_length = 0,
                },
                matcher = function(win)
                  local Pos = require("flash.search.pos")
                  local out = {}
                  for _, t in ipairs(require("fibrous.targets").targets({ winid = win })) do
                    out[#out + 1] = { win = win, pos = Pos(t.pos), end_pos = Pos(t.end_pos) }
                  end
                  return out
                end,
              })
            end
          '';
}
