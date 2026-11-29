{ inputs, ... }:
{
  kiln.nixvim.provides.plugin-lsp.nixvim =
    { config, lib, pkgs, ... }:
    {
      filetype.extension.ox = "nix-oxide";
      nixvim-conf.lsp-format-filter = [
        "kotlin_language_server"
        "jdtls"
        # "ts_ls"
        "nil_ls"
        "lua_ls"
      ];
      lsp = {

        servers = {
          nix_oxide = {
            enable = true;
            package = inputs.nix-oxide.packages.${pkgs.stdenv.hostPlatform.system}.default;
            config = {
              cmd = [
                (lib.getExe config.lsp.servers.nix_oxide.package)
                "lsp"
              ];
              filetypes = [ "nix-oxide" ];
              root_markers = [
                "flake.ox"
                "flake.nix"
                ".git"
              ];
            };
          };
          nil_ls.enable = true;
          # nixd.enable = true;
          rust_analyzer = {
            enable = true;
            # Only use nix-managed RA as last-resort
            packageFallback = true;
          };
          # wgsl_analyzer.enable = true;
          taplo.enable = true;
          bashls.enable = true;
          jsonls.enable = true;
          qmlls.enable = true;
          # basedpyright.enable = true;
          ty.enable = true;
          marksman.enable = true;
          # Temporarily disabled until the pnpm hash fix reaches nixos-unstable:
          # https://github.com/NixOS/nixpkgs/issues/573730
          # https://github.com/NixOS/nixpkgs/pull/572951
          # https://nixpk.gs/pr-tracker.html?pr=572951
          # ts_ls.enable = true;
          # sqls.enable = true;
          cssls.enable = true;
          tinymist.enable = true;
          lemminx.enable = true;
          lua_ls = {
            enable = true;
            config = {
              settings = {
                Lua = {
                  workspace = {
                    # hyprland doesn't build on darwin; only add its stubs on Linux
                    library.__raw =
                      let
                        hyprStubs =
                          if pkgs.stdenv.hostPlatform.isLinux then ''"${pkgs.hyprland}/share/hypr/stubs",'' else "";
                      in
                      ''
                        {
                          ${hyprStubs}
                          unpack(vim.api.nvim_get_runtime_file("", true))
                        }
                      '';
                    checkThirdParty = false;
                  };
                };
              };
            };
          };
          kotlin_language_server = {
            enable = true;
            config = {
              kotlin.formatting.formatter = "none";
            };
          };
          metals.enable = true;
          # nushell.enable = true;
          yamlls.enable = true;
          # Groovy LSP does not work
          # groovyls.enable = true;
          ron_lsp = {
            enable = true;
            package = pkgs.ron-lsp;
            config = {
              cmd = [ "ron-lsp" ];
              filetypes = [ "ron" ];
              root_markers = [
                "Cargo.toml"
                ".git"
              ];
            };
          };
        };
      };
      plugins = {
        lsp.enable = true;
        none-ls = {
          enable = true;
          sources = {
            formatting = {
              prettier = {
                enable = true;
                package = pkgs.prettier;
                # I have my own mechanism for disabling this
                disableTsServerFormatter = false;
                # Let mdformat own markdown instead of prettier
                settings = {
                  disabled_filetypes = [
                    "markdown"
                    "markdown.mdx"
                  ];
                };
              };
              typstyle.enable = true;
              sql_formatter = {
                enable = true;
                package = pkgs.sql-formatter;
              };
              # sqlfmt.enable = true;
              # sqlfluff.enable = true;
              nixfmt = {
                enable = true;
                package = pkgs.nixfmt;
              };
              stylua.enable = true;
              black.enable = true;
              ktlint = {
                enable = true;
                settings = {
                  timeout = 50000;
                };
              };
              shfmt.enable = true;
              mdformat = {
                enable = true;
                # GFM support (tables, strikethrough, task lists, autolinks)
                package = pkgs.mdformat.withPlugins (ps: [
                  ps.mdformat-gfm
                  ps.mdformat-footnote
                  # Dollar-math support ($...$ / $$...$$) so LaTeX isn't escaped
                  ps.mdformat-myst
                ]);
                settings = {
                  extra_args = [
                    "--wrap"
                    "80"
                  ];
                };
              };
              google_java_format.enable = true;
            };
            diagnostics = {
              # checkstyle = {
              #   enable = true;
              #   settings = { extra_args = [ "-c" "/google_checks.xml" ]; };
              # };
            };
          };
        };
      };

      keymaps = [
        {
          action = "<cmd>lua expand_macro_rust()<CR>";
          key = "<leader>rme";
        }
      ];

      extraConfigLuaPre = ''
        function expand_macro_rust()
          local params = vim.lsp.util.make_position_params()
          vim.lsp.buf_request_all(0, "rust-analyzer/expandMacro", params, function(results)
            for _, result in ipairs(results) do 
              if result.error then
                local err = result.error
                vim.notify("Error expanding macro" .. err.message, vim.log.levels.ERROR)
              end
              if result.result and result.result.expansion then
                local result = result.result
                local buf = vim.api.nvim_create_buf(false, true)  -- Create a new buffer, non-listed and scratch
                -- Set the lines (text) in the buffer
                vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(result.expansion, '\n'))
                vim.api.nvim_set_option_value("filetype", "rust", {buf = buf})
                -- Define window options (position, size, etc.)
                local width = 80
                local height = 30 
                local opts = {
                    style = "minimal",    -- "minimal" style to avoid extra UI elements
                    relative = "editor",  -- Position relative to the editor
                    width = width,
                    height = height,
                    row = (vim.o.lines - height) / 2,     -- Center the floating window vertically
                    col = (vim.o.columns - width) / 2,    -- Center the floating window horizontally
                    border = "rounded"    -- Rounded border for aesthetics
                }
                vim.api.nvim_open_win(buf, true, opts)
                return
              end
            end
          end)
        end
      '';
    };
}
