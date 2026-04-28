{
  kiln.basehost =
    { host, ... }:
    {
      networking.hostName = host.hostName;
      environment.sessionVariables = {
        # For `nixupd`
        NIXOS_CONFIG_NAME = host.hostName;
      };

    };
}
