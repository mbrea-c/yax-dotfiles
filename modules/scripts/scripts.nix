{ lib, ... }: {
  kiln.scripts.homeManager =
    { pkgs, ... }:
    {
      home.packages = [
        (pkgs.writeShellScriptBin "zeddit" (builtins.readFile ./sources/zeddit.sh))
        (pkgs.writeShellScriptBin "show-colors" (builtins.readFile ./sources/show-colors.sh))
        (pkgs.writeShellScriptBin "nxsh" (builtins.readFile ./sources/nxsh.sh))
        (pkgs.writeShellApplication {
          name = "nixupd";
          runtimeInputs = [ pkgs.nvd ];
          text = builtins.readFile ./sources/nixupd.sh;
        })
        (pkgs.writers.writePython3Bin "unipicker" {
          libraries = [ ];
          makeWrapperArgs = [
            "--prefix"
            "PATH"
            ":"
            "${lib.makeBinPath (
              with pkgs;
              [
                fuzzel
                wl-clipboard
                wtype
              ]
            )}"
          ];

        } (builtins.readFile ./sources/unicode_picker.py))
      ];
    };
}
