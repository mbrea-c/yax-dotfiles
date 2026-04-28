{
  kiln.nixvim.provides.plugin-aerial = {
    nixvim =
      { lib, config, ... }:
      {
        plugins = {
          aerial = {
            enable = true;
            settings = {
              nav = {
                preview = true;
              };
              autojump = false;
              highlight_on_jump = 600;
              layout = {
                max_width = [
                  70
                  0.4
                ];
                min_width = 70;
              };
              float = {
                border.__raw = lib.nixvim.lua.toLuaObject config.nixvim-conf.border;
                relative = "editor";
                max_height = 0.75;
                min_height = 0.75;
              };
              filter_kind = [
                "Class"
                "Constructor"
                "Enum"
                "Function"
                "Interface"
                "Module"
                "Method"
                "Struct"
                "Property"
                "Constant"
                "Field"
              ];
              icons = {
                rust = {
                  "Struct" = "";
                  "Class" = "";
                  "Function" = "󰊕";
                };
              };
            };
          };
        };
      };
  };
}
