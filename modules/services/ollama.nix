{
  kiln.ollama = {
    nixos =
      { pkgs, ... }:
      {
        services.ollama = {
          enable = true;
          package = pkgs.ollama-vulkan;
          # environmentVariables = { HCC_AMDGPU_TARGET = "gfx1102"; };
          # rocmOverrideGfx = "11.0.2";
        };
        # open-webui = { enable = true; };
      };
  };
}
