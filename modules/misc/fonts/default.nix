{ lib, ... }:
{
  kiln.fonts.homeManager =
    { pkgs, config, ... }:
    let
      faceOption =
        slot:
        lib.mkOption {
          type = lib.types.submodule {
            options = {
              family = lib.mkOption {
                type = lib.types.str;
                description = "Source family, as reported by `fc-match`, e.g. \"Iosevka Term Slab\".";
              };
              style = lib.mkOption {
                type = lib.types.str;
                description = "Source style within that family, e.g. \"Light Italic\".";
              };
            };
          };
          description = "Face to use for ${slot}.";
        };

      mkSyntheticFamily = pkgs.callPackage ./_mk-synthetic-family.nix { };

      enabled = lib.filterAttrs (_: f: f.enable) config.kiln.syntheticFonts;
      syntheticPackages = lib.mapAttrsToList (
        _: f: mkSyntheticFamily { inherit (f) familyName faces sourcePackages; }
      ) enabled;
    in
    {
      options.kiln.syntheticFonts = lib.mkOption {
        default = { };
        description = ''
          Font families composed from faces belonging to other families.

          Exists because kitty and ghostty both refuse to honour fontconfig here.
          Kitty resolves a family through fontconfig but then picks bold/italic
          from within that family itself, so it cannot be told to take bold from
          a different family. Ghostty does not resolve fontconfig aliases at all
          and silently falls back to its default when asked for `monospace`.
          Building one real family holding the faces we want sidesteps both.

          Deliberately not named `monospace`: this does not shadow the standard
          alias, which keeps working for apps that resolve it correctly (neovide).
          Point only the broken apps at the synthetic family.
        '';
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              enable = lib.mkOption {
                type = lib.types.bool;
                default = true;
              };

              familyName = lib.mkOption {
                type = lib.types.str;
                description = ''
                  Family name to expose. Avoid `-`: in a fontconfig pattern string
                  a hyphen separates the point size, so `fc-match my-family` parses
                  as family "my" at size "family" and silently resolves to some
                  unrelated font. Apps passing the name through the API are fine,
                  but it makes every command-line diagnostic lie to you.
                '';
              };

              sourcePackages = lib.mkOption {
                type = lib.types.listOf lib.types.package;
                description = "Packages to search for the source faces.";
              };

              faces = lib.mkOption {
                type = lib.types.submodule {
                  options = {
                    regular = faceOption "regular";
                    bold = faceOption "bold";
                    italic = faceOption "italic";
                    boldItalic = faceOption "bold italic";
                  };
                };
                description = "Source face for each of the four slots.";
              };
            };
          }
        );
      };

      config = {
        kiln.syntheticFonts.terminal = {
          familyName = lib.mkDefault "IosevkaComposed";
          sourcePackages = lib.mkDefault [
            pkgs.iosevka-bin
            (pkgs.iosevka-bin.override { variant = "Slab"; })
          ];
          faces = {
            regular = lib.mkDefault {
              family = "Iosevka Term Slab";
              style = "Regular";
            };
            italic = lib.mkDefault {
              family = "Iosevka Term Slab";
              style = "Light Italic";
            };
            bold = lib.mkDefault {
              family = "Iosevka Term";
              style = "Heavy";
            };
            boldItalic = lib.mkDefault {
              family = "Iosevka Term";
              style = "Heavy Italic";
            };
          };
        };

        home.packages =
          (with pkgs; [
            font-awesome
            ubuntu-classic
            cascadia-code
            iosevka-bin
            (pkgs.iosevka-bin.override { variant = "Slab"; })
            julia-mono
            monoid
            nerd-fonts.iosevka
            nerd-fonts.monoid
            nerd-fonts.noto
            nerd-fonts.fira-code
            rubik

            font-manager
          ])
          ++ syntheticPackages;

        # Fontconfig font fallbacks
        fonts.fontconfig = {
          enable = true;
          configFile.custom-font-patterns = {
            enable = true;
            priority = 90;
            source = ./fontconfig.xml;
          };
        };
      };
    };
}
