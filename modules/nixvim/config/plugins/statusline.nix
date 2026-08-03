{
  kiln.nixvim.provides.plugin-statusline.nixvim = {
    plugins.mini.modules.statusline = {
      use_icons = true;
      set_vim_settings = false;
      content = {
        active.__raw = # lua
          ''
            function()
              local sl = MiniStatusline

              local mode, mode_hl = sl.section_mode({ trunc_width = 80 })
              local git = sl.section_git({ trunc_width = 40 })
              local diff = sl.section_diff({ trunc_width = 60 })
              local gitcheck = require("gitcheck").statusline()
              local diag = sl.section_diagnostics({ trunc_width = 60 })
              local filename = sl.section_filename({ trunc_width = 100 })

              -- Right side: search count, filetype, location. Bare %-items
              -- (%l:%c) are expanded natively at draw time — always fresh,
              -- no refresh machinery needed.
              local search = sl.section_searchcount({ trunc_width = 75 })
              local filetype = vim.bo.filetype ~= "" and vim.bo.filetype or vim.bo.buftype

              -- Join non-empty parts with a center dot.
              local function dotted(parts)
                local out = {}
                for _, p in ipairs(parts) do
                  if p ~= nil and p ~= "" then
                    out[#out + 1] = p
                  end
                end
                return table.concat(out, " · ")
              end

              -- Slant separators between the mode-colored blocks and the dark
              -- middle. The transition group carries fg = mode bg over the
              -- dark bg; one group per mode (defined in the colorscheme).
              local trans = "%#" .. mode_hl .. "Trans#"
              local slant_r = "\u{e0b8}" -- lower-left to upper-right slant
              local slant_l = "\u{e0ba}" -- upper-left to lower-right slant

              return sl.combine_groups({
                { hl = mode_hl, strings = { mode } },
                trans .. slant_r,
                { hl = "MiniStatuslineDevinfo", strings = { dotted({ git, diff, gitcheck, diag }) } },
                "%<",
                { hl = "MiniStatuslineFilename", strings = { filename } },
                "%=",
                { hl = "MiniStatuslineDevinfo", strings = { dotted({ search, filetype }) } },
                trans .. slant_l,
                { hl = mode_hl, strings = { "%l:%c" } },
              })
            end
          '';
        inactive.__raw = # lua
          ''
            function()
              return MiniStatusline.combine_groups({
                { hl = "MiniStatuslineInactive", strings = { "%f" } },
                "%=",
                { hl = "MiniStatuslineInactive", strings = { "%l:%c" } },
              })
            end
          '';
      };
    };
  };
}
