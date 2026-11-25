{ inputs, ... }:
{
  perSystem =
    { pkgs, lib, system, ... }:
    lib.optionalAttrs (system == "x86_64-linux") {
      packages.vm = pkgs.writeShellApplication {
        name = "vm";
        text =
          let
            host = inputs.self.nixosConfigurations.nixframe.config;
          in
          ''
            ${host.system.build.vm}/bin/run-${host.networking.hostName}-vm "$@"
          '';
      };
    };
}
