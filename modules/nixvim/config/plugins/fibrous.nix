{ inputs, ... }:
{
  # fibrous.nvim ships a global registry of the interactive widgets currently on
  # screen (require("fibrous.targets").targets()), shaped like flash matches. This
  # is a USER-level keybind, not an app's job: because the registry spans every
  # live mount, one keymap makes ANY fibrous UI (weave, etc.) flash-navigable for
  # free.
  #
  # We install fibrous as its own plugin rather than leaning on weave's bundled
  # copy, so the keybind keeps working even if weave is removed. When weave IS
  # present, use the same Rust-enabled variant as weave and perijove so dependency
  # flattening does not put competing Lua-only and native packages on runtimepath.
  kiln.nixvim.provides.plugin-fibrous.nixvim =
    { pkgs, ... }:
    {
      extraPlugins = [
        (inputs.fibrous.packages.${pkgs.stdenv.hostPlatform.system}.default.override {
          withRustMarkdown = true;
        })
      ];

      keymaps = [
        {
          mode = [
            "n"
            "x"
          ];
          key = "<C-.>";
          action.__raw = ''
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
          options = {
            desc = "Flash to fibrous widget";
          };
        }
      ];
    };
}
