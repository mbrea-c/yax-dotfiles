# Nix expressions used by weave.yax.
{
  "default" = inputs: pkgs: inputs.weave.packages."${pkgs.stdenv.hostPlatform.system}".weave.override;
  "type" = lib: with lib.types; nullOr str;
  "type2" = lib: with lib.types;
                listOf (submodule {
                  options = {
                    name = lib.mkOption { type = str; };
                    command = lib.mkOption { type = str; };
                    args = lib.mkOption {
                      type = listOf str;
                      default = [ ];
                    };
                    env = lib.mkOption {
                      type = listOf (submodule {
                        options = {
                          name = lib.mkOption { type = str; };
                          value = lib.mkOption { type = str; };
                        };
                      });
                      default = [ ];
                    };
                  };
                });
}
