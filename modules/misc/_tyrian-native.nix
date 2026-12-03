# Nix expressions used by tyrian.yax.
{
  "packages" = inputs: pkgs: inputs.self.packages.${pkgs.stdenv.hostPlatform.system};
  "color" = role: "@tyrian(${role})@";
  "tyrianTargets" = config: lib: packages: ''
              run env XDG_CONFIG_HOME=${lib.escapeShellArg config.xdg.configHome} \
                XDG_STATE_HOME=${lib.escapeShellArg config.xdg.stateHome} \
                ${lib.getExe packages.tyrian} sync --targets-only
            '';
  "tyrianTargets2" = cfg: cfg.config.targets or { };
}
