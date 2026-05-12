{ lib, ... }:
{
  kiln.nixvim-conf = {
    nixvim = {
      options = {
        nixvim-conf = {
          border =
            with lib;
            mkOption {
              type = types.either types.str (types.listOf types.str);
              default = "rounded";
              # Other options:
              # █▔▔▔▔▔▔▔▔▔▔▔▔█
              # ▏  Testing   ▕
              # █▁▁▁▁▁▁▁▁▁▁▁▁█

              # 🬕🬂🬂🬂🬂🬂🬂🬂🬂🬂🬂🬂🬂🬨
              # ▌  Testing   ▐
              # 🬲🬭🬭🬭🬭🬭🬭🬭🬭🬭🬭🬭🬭🬷
              #      vvv
              # default = [
              #   "🬕"
              #   "🬂"
              #   "🬨"
              #   "▐"
              #   "🬷"
              #   "🬭"
              #   "🬲"
              #   "▌"
              # ];
              description = "Border used for nvim_open_win throughout my config (for consistency)";
            };
          lsp-format-filter =
            with lib;
            mkOption {
              type = types.listOf types.str;
              default = [ ];
              description = "LSP servers to ignore when formatting. Usually used when LSPs provide subpar formatting capabilities and you prefer to use a custom formatting tool.";
            };
        };
      };

    };
  };
}
