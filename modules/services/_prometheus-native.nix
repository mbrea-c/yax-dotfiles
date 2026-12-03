# Nix expressions used by prometheus.yax.
{
  "targets" = config: "127.0.0.1:${toString config.services.prometheus.exporters.node.port}";
}
