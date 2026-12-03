# Nix expressions used by blink.yax.
{
  "__raw" = /* lua */ ''
                      function(ctx, items)
                        for _, item in ipairs(items) do
                          item.kind_icon = ''
                          item.kind_name = 'AI'
                        end
                        return items
                      end
                    '';
}
