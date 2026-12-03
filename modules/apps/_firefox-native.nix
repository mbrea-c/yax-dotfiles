# Nix expressions used by firefox.yax.
{
  "configPath" = config: "${config.xdg.configHome}/mozilla/firefox";
  "packages" = pkgs: with pkgs.nur.repos.rycee.firefox-addons; [
              ublock-origin
              bitwarden
              return-youtube-dislikes
              zotero-connector
              tree-style-tab
              improved-tube
              tridactyl
            ];
  "icon" = pkgs: "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
}
