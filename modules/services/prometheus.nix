let
  exporterPort = 9925;
  prometheusPort = 9090;
in
{
  kiln.prometheus =
    { host, ... }:
    {
      nixos =
        { config, ... }:
        {
          # =========================================================================
          # 2. Containerized Exporter Layer (Rust shelly-exporter)
          # =========================================================================
          virtualisation.oci-containers = {
            backend = "docker";
            containers.shelly-exporter = {
              image = "ghcr.io/rvben/shelly-exporter:latest";
              # Shares host network namespace to enable local mDNS packet routing
              extraOptions = [ "--network=host" ];
              environment = {
                SHELLY_HOSTS = "http://192.168.1.70";
                SHELLY_EXPORTER_PORT = toString exporterPort;
                SHELLY_POLL_INTERVAL = "15";
                SHELLY_LOG_LEVEL = "info";
              };
            };
          };
          services.prometheus = {
            enable = true;
            port = prometheusPort;

            # Export metrics for own node
            exporters = {
              node = {
                enable = true;
                enabledCollectors = [
                  "cpu"
                  "cpufreq"
                  "systemd"
                  "diskstats"
                ];
                port = 9002;
              };
            };

            # Storage retention policy configured to prune samples older than 7 days
            retentionTime = "7d";

            scrapeConfigs = [
              {
                job_name = "shelly";
                scrape_interval = "15s"; # Matches the exporter poll interval to minimize latency
                static_configs = [
                  {
                    targets = [ "127.0.0.1:9925" ];
                  }
                ];
              }

              # From this node
              {
                job_name = "panopticon";
                static_configs = [
                  {
                    targets = [ "127.0.0.1:${toString config.services.prometheus.exporters.node.port}" ];
                  }
                ];
              }
            ];
          };

        };
    };
}
