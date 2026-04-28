{ pkgs, ... }:
{
  rust-bevy = pkgs.mkShell rec {
    nativeBuildInputs = with pkgs; [
      pkg-config
      ldtk
      # (pkgs.rust-bin.stable.latest.default.override {
      #   extensions = [ "rust-src" ];
      # })
    ];

    buildInputs = with pkgs; [
      udev
      alsa-lib
      vulkan-loader
      # X11
      libx11
      libxcursor
      libxi
      libxrandr
      # Wayland
      libxkbcommon
      wayland
    ];

    LD_LIBRARY_PATH = pkgs.lib.makeLibraryPath buildInputs;

  };
}
