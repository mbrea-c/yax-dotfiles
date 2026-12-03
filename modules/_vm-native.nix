# Nix expressions used by vm.yax.
{
  "text" = host: ''
            ${host.system.build.vm}/bin/run-${host.networking.hostName}-vm "$@"
          '';
}
