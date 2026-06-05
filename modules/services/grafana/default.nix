{
  kiln.grafana =
    { host, ... }:
    {
      nixos =
        { config, ... }:
        {
          services.nginx = {
            enable = true;
            virtualHosts."_default_" = {
              listen = [
                {
                  addr = host.staticIp.staticIpv4;
                  port = 80;
                }
              ];
              forceSSL = false;
              enableACME = false;
              extraConfig = ''
                client_max_body_size 512M;
              '';
              locations."/" = {
                proxyPass = "http://${toString config.services.grafana.settings.server.http_addr}:${toString config.services.grafana.settings.server.http_port}";
                proxyWebsockets = true;
                recommendedProxySettings = true;
              };
            };
          };

          services.grafana = {
            enable = true;
            settings = {
              security.secret_key = "SW2YcwTIb9zpOOhoPsMm";
              server = {
                protocol = "http";
                http_addr = "127.0.0.1";
                http_port = 1337;
                domain = host.staticIp.staticIpv4;
              };
            };
            provision = {
              enable = true;
              datasources.settings.datasources = [
                # Provisioning a built-in data source
                {
                  name = "Prometheus";
                  type = "prometheus";
                  url = "http://${config.services.prometheus.listenAddress}:${toString config.services.prometheus.port}";
                  isDefault = true;
                  editable = false;
                }
              ];
            };
          };
        };
    };
}
