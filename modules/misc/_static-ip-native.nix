# Nix expressions used by static-ip.yax.
{
  "Address" = host: "${host.staticIp.staticIpv4}/24";
  "static-ip" = host: host ? staticIp;
}
