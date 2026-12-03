# Nix expressions used by _render-markdown.yax.
{
  "__raw" = /* lua */ ''
                function(context)
                  local indices = table.concat(context.sections, ".")
                  return "󰫎 " .. indices .. ". "
                end
              '';
}
