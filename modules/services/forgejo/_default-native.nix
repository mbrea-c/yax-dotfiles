# Nix expressions used by default.yax.
{
  "extraConfig" = ''
                client_max_body_size 512M;
              '';
  "proxyPass" = srv: "http://localhost:${toString srv.HTTP_PORT}";
  "ROOT_URL" = host: "http://${host.staticIp.staticIpv4}/";
  "FROM" = srv: "noreply@${srv.DOMAIN}";
  "USER" = srv: "noreply@${srv.DOMAIN}";
  "rules" = cfg: "d '${cfg.customDir}/public' 0750 ${cfg.user} ${cfg.group} - -";
  "rules2" = cfg: "d '${cfg.customDir}/public/assets' 0750 ${cfg.user} ${cfg.group} - -";
  "rules3" = cfg: "d '${cfg.customDir}/public/assets/img' 0750 ${cfg.user} ${cfg.group} - -";
  "rules4" = cfg: "d '${cfg.customDir}/public/assets/css' 0750 ${cfg.user} ${cfg.group} - -";
  "rules5" = cfg: icon: "L+ '${cfg.customDir}/public/assets/img/logo.png' - - - - ${icon}";
  "rules6" = cfg: icon: "L+ '${cfg.customDir}/public/assets/img/logo.svg' - - - - ${icon}";
  "rules7" = cfg: icon: "L+ '${cfg.customDir}/public/assets/img/favicon.png' - - - - ${icon}";
  "rules8" = cfg: icon: "L+ '${cfg.customDir}/public/assets/img/favicon.svg' - - - - ${icon}";
  "rules9" = cfg: icon: "L+ '${cfg.customDir}/public/assets/img/apple-touch-icon.png' - - - - ${icon}";
  "rules10" = cfg: css: "L+ '${cfg.customDir}/public/assets/css/theme-custom.css' - - - - ${css}";
  "forgejo" = host: host ? staticIp;
}
