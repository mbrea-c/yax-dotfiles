{
  kiln.rtl-sdr = {
    nixos = {
      hardware.rtl-sdr.enable = true;
    };
    homeManager =
      { pkgs, ... }:
      {
        home.packages = with pkgs; [ sdrpp ];
      };
  };
}
