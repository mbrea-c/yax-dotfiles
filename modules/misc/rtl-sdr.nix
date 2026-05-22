{
  kiln.rtl-sdr.nixos =
    { pkgs, ... }:
    {
      hardware.rtl-sdr.enable = true;
    };
}
