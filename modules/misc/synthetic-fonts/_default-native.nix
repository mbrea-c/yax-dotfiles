# Nix expressions used by default.yax.
{
  "description" = slot: "Face to use for ${slot}.";
  "description2" = ''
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
  "description3" = ''
                  Family name to expose. Avoid `-`: in a fontconfig pattern string
                  a hyphen separates the point size, so `fc-match my-family` parses
                  as family "my" at size "family" and silently resolves to some
                  unrelated font. Apps passing the name through the API are fine,
                  but it makes every command-line diagnostic lie to you.
                '';
}
