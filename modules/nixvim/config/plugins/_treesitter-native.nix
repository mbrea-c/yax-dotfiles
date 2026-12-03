# Nix expressions used by treesitter.yax.
{
  "text" = ''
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
  "text2" = ''
        ; extends

        (code_span_delimiter) @markup.raw.delimiter
      '';
}
