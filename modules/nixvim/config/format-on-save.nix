{
  kiln.nixvim.provides.format-on-save = {
    nixvim =
      let
        augroupEnabler = "FormatOnSaveForFiletypesEnabler";
        augroupFormatter = "FormatOnSaveForFiletypesFormatter";
        setFormatOnSaveForFiletype =
          {
            filetype,
          }:
          {
            group = augroupEnabler;
            event = "Filetype";
            callback.__raw = ''
              function(ev) 
                local augroup = vim.api.nvim_create_augroup("${augroupFormatter}${filetype}" .. ev.buf, { clear = true })
                vim.api.nvim_create_autocmd("BufWritePre", {
                  group = augroup,
                  buffer = ev.buf,
                  callback = function()
                    require("manulib").filtered_format()
                  end,
                })
              end
            '';

            pattern = [ filetype ];
          };
      in
      {
        autoCmd = map (f: setFormatOnSaveForFiletype { filetype = f; }) [
          "nix"
          "rust"
          "toml"
        ];

        autoGroups = {
          "${augroupEnabler}" = {
            clear = true;
          };
          "${augroupFormatter}" = {
            clear = true;
          };
        };
      };
  };
}
