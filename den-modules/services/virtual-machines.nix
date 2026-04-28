{
  kiln.virtual-machines = {
    nixos = {
      programs.virt-manager.enable = true;

      virtualisation = {
        libvirtd = {
          enable = true;
        };
        spiceUSBRedirection.enable = true;
      };
    };
    homeManager = {
      dconf.settings = {
        "org/virt-manager/virt-manager/connections" = {
          autoconnect = [ "qemu:///system" ];
          uris = [ "qemu:///system" ];
        };
      };
    };
  };
}
