{
  description = "Nixos config flake";

  # ----------------------------------------------------------------------------

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nixpkgs-lib.follows = "nixpkgs";

    flake-parts.url = "github:hercules-ci/flake-parts";
    import-tree.url = "github:vic/import-tree";

    den.url = "github:vic/den";
    den-diagram = {
      url = "github:denful/den-diagram";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-colors.url = "github:misterio77/nix-colors";

    nix-color-utils = {
      url = "github:mbrea-c/nix-color-utils";
      inputs.nix-colors.follows = "nix-colors";
    };

    nixvim = {
      url = "github:nix-community/nixvim";
      # Removed due to the following:
      # https://nix-community.github.io/nixvim/user-guide/faq.html#how-do-i-solve-name-cannot-be-found-in-pkgs
      # inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    blender-autorender = {
      url = "github:mbrea-c/blender-autorender";
      # This package is pretty fragile so we shouldn't follow nixpkgs on it
    };

    disko = {
      url = "github:nix-community/disko/latest";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    caelestia-shell = {
      # url = "github:caelestia-dots/shell/v1.6.2";
      url = "github:caelestia-dots/shell";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    weave = {
      url = "github:mbrea-c/weave.nvim";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    perijove = {
      url = "github:mbrea-c/perijove.nvim";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.fibrous.follows = "fibrous";
    };
    clankbox = {
      url = "github:mbrea-c/clankbox.nvim";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Tracks the octant branch; drop the ref once it merges to main.
    neominimap = {
      url = "github:mbrea-c/neominimap.nvim?ref=feat/octants";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Follow weave's pinned fibrous so the copy we install for the flash keybind
    # is the SAME store path weave depends on — one pin, no version skew, no rtp
    # clash between the two.
    fibrous.follows = "weave/fibrous";
  };

  # ----------------------------------------------------------------------------

  outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } {
    imports = [ (inputs.import-tree ./modules) ];
    systems = [
      "x86_64-linux"
      "aarch64-darwin"
    ];
  };
}
