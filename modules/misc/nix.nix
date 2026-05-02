{
  kiln.nix = {
    nixos = {
      nix.settings.experimental-features = [
        "nix-command"
        "flakes"
        "pipe-operators"
      ];

      # Issues with dynamically linked libraries
      programs.nix-ld.enable = true;
      # programs.nix-ld.libraries = with pkgs; [
      #   xorg.libX11
      #   xorg.libXcursor
      #   xorg.libxcb
      #   xorg.libXi
      #   libxkbcommon
      # ];
    };
  };
}
