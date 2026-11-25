local M = {}
local registration

local function absolute(var)
  local value = vim.env[var]
  if value and value:sub(1, 1) == "/" then
    return value
  end
end

-- Two editors can both be the first to register in a fresh profile.
local function ensure_directory(path)
  local ok, err, code = vim.uv.fs_mkdir(path, 448)
  if code == "ENOENT" then
    ensure_directory(vim.fs.dirname(path))
    ok, err, code = vim.uv.fs_mkdir(path, 448)
  end
  if not ok and (code ~= "EEXIST" or vim.fn.isdirectory(path) == 0) then
    error(err)
  end
end

-- Advertise this instance's existing RPC address, including custom --listen sockets.
function M.register()
  if registration or vim.fn.has("unix") == 0 then
    return
  end
  local address = vim.v.servername
  if address:sub(1, 1) ~= "/" then
    address = vim.fn.serverstart()
  end
  local root = absolute("XDG_RUNTIME_DIR") or absolute("XDG_STATE_HOME") or (vim.env.HOME .. "/.local/state")
  local dir = root .. "/tyrian/nvim"
  ensure_directory(dir)
  local path = ("%s/%d-%s"):format(dir, vim.fn.getpid(), tostring(vim.uv.hrtime()))
  local ok, err = vim.uv.fs_symlink(address, path)
  if not ok then
    error(err)
  end
  registration = path
  vim.api.nvim_create_autocmd("VimLeavePre", {
    once = true,
    callback = function()
      vim.uv.fs_unlink(path)
    end,
  })
end

return M
