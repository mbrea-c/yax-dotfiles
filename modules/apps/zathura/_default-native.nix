# Nix expressions used by default.yax.
{
  "path" = config: "${config.xdg.configHome}/zathura/tyrian";
  "mkKeyValue" = k: v: ''set ${k} "${v}"'';
  "onChange" = python: "${python}/bin/python3";
  "onChange2" = "${./reload.py}";
}
