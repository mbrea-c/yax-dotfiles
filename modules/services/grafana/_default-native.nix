# Nix expressions used by default.yax.
{
  "extraConfig" = ''
                client_max_body_size 512M;
              '';
  "proxyPass" = config: "http://${toString config.services.grafana.settings.server.http_addr}:${toString config.services.grafana.settings.server.http_port}";
  "url" = config: "http://${config.services.prometheus.listenAddress}:${toString config.services.prometheus.port}";
}
