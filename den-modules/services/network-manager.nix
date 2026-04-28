{
  kiln.network-manager = {
    nixos =
      { pkgs, ... }:
      {
        networking.networkmanager = {
          enable = true;
          plugins = with pkgs; [ networkmanager-openvpn ];
        };
      };
  };
}
