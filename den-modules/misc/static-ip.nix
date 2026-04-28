{ lib, ... }:
{
  kiln.static-ip =
    { host, ... }:
    lib.attrsets.optionalAttrs (host ? staticIp) {
      nixos = {
        networking.useNetworkd = true;
        networking.firewall = {
          enable = false;
        };
        systemd.network = {
          enable = true;
          networks."myvmnetwork" = {
            enable = true;
            matchConfig = {
              Type = "ether";
              Driver = "virtio_net";
            };
            networkConfig = {
              Address = "${host.staticIp.staticIpv4}/24";
              Gateway = host.staticIp.gatewayIpv4;
            };
            linkConfig = {
              RequiredForOnline = "routable";
            };
          };
        };
      };
    };
}
