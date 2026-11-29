{ inputs, ... }:
{
  kiln.nixvim.provides.plugin-treesitter.nixvim =
    { config, pkgs, ... }:
    {
      plugins = {
        treesitter = {
          enable = true;
          grammarPackages = config.plugins.treesitter.package.allGrammars ++ [
            inputs.nix-oxide.packages.${pkgs.stdenv.hostPlatform.system}.tree-sitter-ox
          ];
          languageRegister.ox = "nix-oxide";
          settings = {
            highlight.enable = true;
          };
        };
      };

      # Give heading markers (##) and code-fence/code-span delimiters their own
      # captures so they can be highlighted separately from the heading text and
      # code body. `; extends` appends to the bundled queries (rather than
      # replacing them); the later capture wins on these nodes.
      extraFiles = {
        # Block structure: heading markers and fenced code-block delimiters.
        "after/queries/markdown/highlights.scm".text = ''
          ; extends

          (atx_h1_marker) @markup.heading.marker
          (atx_h2_marker) @markup.heading.marker
          (atx_h3_marker) @markup.heading.marker
          (atx_h4_marker) @markup.heading.marker
          (atx_h5_marker) @markup.heading.marker
          (atx_h6_marker) @markup.heading.marker

          (fenced_code_block
            (fenced_code_block_delimiter) @markup.raw.delimiter)
        '';

        # Inline structure: backtick delimiters around `code spans`.
        "after/queries/markdown_inline/highlights.scm".text = ''
          ; extends

          (code_span_delimiter) @markup.raw.delimiter
        '';
      };
    };
}
