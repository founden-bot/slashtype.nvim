-- HTTPS client for Slashtype cloud snippet library (/api/v1/snippets)
-- Uses curl via vim.fn.system (zero external Lua dependencies)
local core = require("slashtype.core")

local M = {}

local function json_decode(raw)
  if not (vim and vim.json and vim.json.decode) then
    return nil, "vim.json unavailable"
  end
  local ok, parsed = pcall(vim.json.decode, raw)
  if not ok then
    return nil, "Invalid JSON response"
  end
  return parsed, nil
end

--- Fetch snippets from Slashtype cloud using a scoped app key.
--- Returns snippets_table, error_string
function M.fetch_snippets(api_base, key)
  if not key or key == "" then
    return nil, "Not connected"
  end
  local base = (api_base or core.DEFAULT_API_BASE):gsub("/+$", "")
  local url = base .. "/api/v1/snippets"

  local cmd = {
    "curl",
    "-sS",
    "--max-time",
    "12",
    "-w",
    "\n%{http_code}",
    "-H",
    "Authorization: Bearer " .. key,
    "-H",
    "Accept: application/json",
    "-H",
    "X-Slashtype-App: neovim",
    "-H",
    "User-Agent: slashtype-neovim/" .. core.VERSION,
    url,
  }

  local output = vim.fn.system(cmd)
  if vim.v.shell_error ~= 0 then
    return nil, "Network error reaching " .. base
  end

  local body, code_str = output:match("^(.*)\n(%d%d%d)$")
  local status = tonumber(code_str) or 0
  if status == 401 or status == 403 then
    return nil, "Key was rejected (HTTP " .. status .. "). Run :SlashtypeConnect with a fresh key."
  end
  if status < 200 or status >= 300 then
    return nil, "Sync failed (HTTP " .. status .. ")"
  end

  local parsed, err = json_decode(body)
  if not parsed then
    return nil, err
  end
  local list = parsed.snippets or parsed.items or parsed
  return core.normalize_snippets(list), nil
end

--- Save a snippet to the connected Slashtype cloud library.
function M.save_snippet(api_base, key, snippet)
  if not key or key == "" then
    return false, "Not connected"
  end
  if not (vim and vim.json and vim.json.encode) then
    return false, "vim.json unavailable"
  end
  local base = (api_base or core.DEFAULT_API_BASE):gsub("/+$", "")
  local url = base .. "/api/v1/snippets"
  local payload = vim.json.encode({
    keyword = snippet.keyword,
    name = snippet.name or snippet.title or snippet.keyword,
    text = core.normalize_line_endings(snippet.text or snippet.body or ""),
  })

  local cmd = {
    "curl",
    "-sS",
    "--max-time",
    "12",
    "-w",
    "\n%{http_code}",
    "-X",
    "POST",
    "-H",
    "Authorization: Bearer " .. key,
    "-H",
    "Content-Type: application/json",
    "-H",
    "Accept: application/json",
    "-H",
    "X-Slashtype-App: neovim",
    "-H",
    "User-Agent: slashtype-neovim/" .. core.VERSION,
    "--data-raw",
    payload,
    url,
  }

  local output = vim.fn.system(cmd)
  if vim.v.shell_error ~= 0 then
    return false, "Network error reaching " .. base
  end

  local body, code_str = output:match("^(.*)\n(%d%d%d)$")
  local status = tonumber(code_str) or 0
  if status == 401 then
    return false, "Key was rejected (HTTP 401). Run :SlashtypeConnect with a fresh key."
  end
  if status < 200 or status >= 300 then
    local parsed = json_decode(body)
    local msg = parsed and (parsed.error or parsed.message) or ("Save failed (HTTP " .. status .. ")")
    return false, msg
  end
  return true, nil
end

return M
