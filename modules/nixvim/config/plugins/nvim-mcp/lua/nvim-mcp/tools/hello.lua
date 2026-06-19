-- Demo tool + template for authoring your own. Registered from the nix module
-- after the registry loads. A handler returns a plain string (wrapped as text)
-- or a full MCP result table.
require("nvim-mcp").register_tool("hello_world", {
  description = "Always returns the string hello_world",
  -- no inputs; registry defaults inputSchema to an open object
  handler = function(_args)
    return "hello_world"
  end,
})
