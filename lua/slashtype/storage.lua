-- Secure local storage for Slashtype Neovim plugin
-- Stores app key in ~/.slashtype/neovim-key (0600 on POSIX, never in dotfiles/init.lua)
-- Stores offline/cached snippets in ~/.slashtype/neovim-snippets.json
local core = require("slashtype.core")

local M = {}

local function home_dir()
  if vim and vim.uv and vim.uv.os_homedir then
    return vim.uv.os_homedir()
  end
  if vim and vim.loop and vim.loop.os_homedir then
    return vim.loop.os_homedir()
  end
  return os.getenv("HOME") or os.getenv("USERPROFILE") or "."
end

local function is_windows()
  if vim and vim.fn and vim.fn.has then
    return vim.fn.has("win32") == 1 or vim.fn.has("win64") == 1
  end
  return package.config:sub(1, 1) == "\\"
end

function M.config_dir()
  local sep = is_windows() and "\\" or "/"
  return home_dir() .. sep .. ".slashtype"
end

function M.key_path()
  local sep = is_windows() and "\\" or "/"
  return M.config_dir() .. sep .. "neovim-key"
end

function M.snippets_path()
  local sep = is_windows() and "\\" or "/"
  return M.config_dir() .. sep .. "neovim-snippets.json"
end

local function ensure_dir(dir)
  if vim and vim.fn and vim.fn.mkdir then
    vim.fn.mkdir(dir, "p", 448) -- 0700
    return true
  end
  os.execute('mkdir -p "' .. dir:gsub('"', '\\"') .. '"')
  return true
end

local function set_owner_only(path)
  if is_windows() then
    return
  end
  if vim and vim.uv and vim.uv.fs_chmod then
    pcall(vim.uv.fs_chmod, path, 384) -- 0600
    return
  end
  if vim and vim.loop and vim.loop.fs_chmod then
    pcall(vim.loop.fs_chmod, path, 384) -- 0600
    return
  end
  os.execute('chmod 600 "' .. path:gsub('"', '\\"') .. '"')
end

function M.read_key()
  local path = M.key_path()
  local f = io.open(path, "r")
  if not f then
    return nil
  end
  local raw = f:read("*a")
  f:close()
  if type(raw) ~= "string" then
    return nil
  end
  local key = raw:match("^%s*(.-)%s*$")
  if not key or key == "" then
    return nil
  end
  return key
end

function M.write_key(key)
  if type(key) ~= "string" then
    return false, "Invalid key"
  end
  local trimmed = key:match("^%s*(.-)%s*$")
  if not trimmed or trimmed == "" then
    return false, "Key cannot be empty"
  end
  ensure_dir(M.config_dir())
  local path = M.key_path()
  local f, err = io.open(path, "w")
  if not f then
    return false, err or "Could not write key file"
  end
  f:write(trimmed .. "\n")
  f:close()
  set_owner_only(path)
  return true
end

function M.delete_key()
  local path = M.key_path()
  local ok = os.remove(path)
  return ok ~= nil
end

function M.read_local_snippets()
  local path = M.snippets_path()
  local f = io.open(path, "r")
  if not f then
    return core.normalize_snippets(core.DEFAULT_SNIPPETS)
  end
  local raw = f:read("*a")
  f:close()
  if not raw or raw == "" then
    return core.normalize_snippets(core.DEFAULT_SNIPPETS)
  end
  if vim and vim.json and vim.json.decode then
    local ok, decoded = pcall(vim.json.decode, raw)
    if ok and type(decoded) == "table" then
      local list = decoded.snippets or decoded
      local normalized = core.normalize_snippets(list)
      if #normalized > 0 then
        return normalized
      end
    end
  end
  return core.normalize_snippets(core.DEFAULT_SNIPPETS)
end

function M.write_local_snippets(snippets)
  if not (vim and vim.json and vim.json.encode) then
    return false, "vim.json unavailable"
  end
  ensure_dir(M.config_dir())
  local normalized = core.normalize_snippets(snippets)
  local encoded = vim.json.encode({ version = 1, snippets = normalized })
  local path = M.snippets_path()
  local f, err = io.open(path, "w")
  if not f then
    return false, err or "Could not write snippets file"
  end
  f:write(encoded)
  f:close()
  set_owner_only(path)
  return true
end

return M
