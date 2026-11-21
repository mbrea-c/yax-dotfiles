{ inputs, ... }: {
  kiln.nixvim.provides.plugin-perijove.nixvim =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    {
      imports = [
        (lib.nixvim.plugins.mkNeovimPlugin {
          name = "perijove";
          url = "https://github.com/mbrea-c/perijove.nvim";
          maintainers = [ "mbrea-c" ];
          package = lib.mkOption {
            type = lib.types.package;
            default = inputs.perijove.packages."${pkgs.stdenv.hostPlatform.system}".perijove.overrideAttrs (old: {
              # Match the standalone and weave dependency variants, preserving
              # any non-Fibrous dependencies provided by the package.
              dependencies = map (plugin:
                if (plugin.pname or "") == "fibrous" then
                  inputs.fibrous.packages.${pkgs.stdenv.hostPlatform.system}.default.override {
                    withRustMarkdown = true;
                  }
                else plugin
              ) (old.dependencies or [ ]);
            });
          };
        })
      ];

      config = {
        plugins.perijove = {
          enable = true;
          settings = {
            # Notebook LSP (LSP 3.17 notebookDocument sync; perijove drives
            # the protocol itself). Without a cmd it stays off and perijove
            # hints about it on the first notebook open.
            lsp.cmd = [
              (lib.getExe' pkgs.basedpyright "basedpyright-langserver")
              "--stdio"
            ];
          };
        };
      };
    };
}
