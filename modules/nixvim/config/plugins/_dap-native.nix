# Nix expressions used by dap.yax.
{
  "__raw" = /* lua */ ''
            function()
                return vim.fn.input("Path to executable: ", vim.fn.getcwd() .. '/', "file")
            end'';
  "cwd" = "\${workspaceFolder}";
  "__raw2" = /* lua */ ''
            function()
              -- Find out where to look for the pretty printer Python module.
              local rustc_sysroot = vim.fn.trim(vim.fn.system 'rustc --print sysroot')
              assert(
                vim.v.shell_error == 0,
                'failed to get rust sysroot using `rustc --print sysroot`: '
                  .. rustc_sysroot
              )
              local script_file = rustc_sysroot .. '/lib/rustlib/etc/lldb_lookup.py'
              local commands_file = rustc_sysroot .. '/lib/rustlib/etc/lldb_commands'

              -- The following is a table/list of lldb commands, which have a syntax
              -- similar to shell commands.
              --
              -- To see which command options are supported, you can run these commands
              -- in a shell:
              --
              --   * lldb --batch -o 'help command script import'
              --   * lldb --batch -o 'help command source'
              --
              -- Commands prefixed with `?` are quiet on success (nothing is written to
              -- debugger console if the command succeeds).
              --
              -- Prefixing a command with `!` enables error checking (if a command
              -- prefixed with `!` fails, subsequent commands will not be run).
              --
              -- NOTE: it is possible to put these commands inside the ~/.lldbinit
              -- config file instead, which would enable rust types globally for ALL
              -- lldb sessions (i.e. including those run outside of nvim). However,
              -- that may lead to conflicts when debugging other languages, as the type
              -- formatters are merely regex-matched against type names. Also note that
              -- .lldbinit doesn't support the `!` and `?` prefix shorthands.
              return {
                ([[!command script import '%s']]):format(script_file),
                ([[command source '%s']]):format(commands_file),
              }
            end
          '';
  "pathBashdb" = lib: pkgs: "${lib.getExe pkgs.bashdb}";
  "pathBashdbLib" = pkgs: "${pkgs.bashdb}/share/basdhb/lib/";
  "file" = "\${file}";
  "program" = "\${file}";
  "pathBash" = lib: pkgs: "${lib.getExe pkgs.bash}";
  "__raw3" = /* lua */ ''
              function()
                require("dap").toggle_breakpoint()
              end
            '';
  "__raw4" = /* lua */ ''
              function()
                require("dap").continue()
              end
            '';
  "__raw5" = /* lua */ ''
              function() require("dap-view").add_expr() end
            '';
  "__raw6" = /* lua */ ''
              function()
                vim.ui.input({ prompt = "Expression: " }, function(expr)
                  if expr then require("dap-view").add_expr(expr) end
                end)
              end
            '';
  "__raw7" = /* lua */ ''
              function() require("dap.ui.widgets").hover() end
            '';
  "__raw8" = /* lua */ ''
              function()
                require("dap").step_out()
              end
            '';
  "__raw9" = /* lua */ ''
              function()
                require("dap").step_over()
              end
            '';
  "__raw10" = /* lua */ ''
              function()
                require("dap").step_into()
              end
            '';
  "__raw11" = /* lua */ ''
              function() require("dap").terminate() end
            '';
  "__raw12" = /* lua */ ''
              function()
                require('dap.ext.vscode').load_launchjs(nil, {})
                require("dap-view").toggle()
              end
            '';
}
