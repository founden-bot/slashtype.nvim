-- Slashtype for Neovim: cloud-synced /keyword text expander
local core = require("slashtype.core")
local storage = require("slashtype.storage")
local api = require("slashtype.api")

local M = {}

M.VERSION = core.VERSION

local state = {
  configured = false,
  api_base = core.DEFAULT_API_BASE,
  snippets = nil,
  connected = false,
}

local function notify(msg, level)
  if vim and vim.notify then
    vim.notify("[Slashtype] " .. msg, level or vim.log.levels.INFO)
  end
end

local function read_clipboard_if_needed(body)
  if type(body) ~= "string" or not body:find("{clipboard}", 1, true) then
    return ""
  end
  local ok, val = pcall(vim.fn.getreg, "+")
  if ok and type(val) == "string" and val ~= "" then
    return val
  end
  local ok2, val2 = pcall(vim.fn.getreg, '"')
  return (ok2 and type(val2) == "string") and val2 or ""
end

local function current_filename()
  local name = vim.fn.expand("%:t")
  return type(name) == "string" and name or ""
end

local function is_buffer_editable(bufnr)
  bufnr = bufnr or 0
  return vim.bo[bufnr].modifiable and not vim.bo[bufnr].readonly
end

local function copy_to_registers(text)
  pcall(vim.fn.setreg, '"', text)
  pcall(vim.fn.setreg, "+", text)
end

local function load_snippets()
  if state.snippets == nil then
    state.snippets = storage.read_local_snippets()
  end
  state.connected = storage.read_key() ~= nil
  return state.snippets
end

function M.get_snippets()
  return load_snippets()
end

function M.setup(opts)
  opts = opts or {}
  if type(opts.api_base) == "string" and opts.api_base ~= "" then
    state.api_base = opts.api_base
  end
  state.configured = true
  load_snippets()

  -- Opt-in keymaps only; never force default bindings unless the user asks for them.
  if opts.keymap and type(opts.keymap) == "table" then
    if type(opts.keymap.expand) == "string" and opts.keymap.expand ~= "" then
      vim.keymap.set("i", opts.keymap.expand, function()
        M.expand_at_cursor()
      end, { desc = "Slashtype: Expand /keyword at cursor" })
    end
    if type(opts.keymap.pick) == "string" and opts.keymap.pick ~= "" then
      vim.keymap.set({ "n", "i" }, opts.keymap.pick, function()
        M.pick()
      end, { desc = "Slashtype: Pick snippet" })
    end
  end

  if opts.auto_sync and state.connected then
    vim.schedule(function()
      M.sync({ silent = true })
    end)
  end
end

--- Insert an expanded snippet at the cursor (replacing [start_col_0, end_col_0) on row_0).
--- Respects read-only / nomodifiable buffers cleanly by copying to clipboard instead of throwing E21.
function M.insert_snippet(snippet, opts)
  opts = opts or {}
  local bufnr = opts.bufnr or 0
  local expanded = core.expand_with_cursor(snippet.body, {
    clipboard = read_clipboard_if_needed(snippet.body),
    selection = opts.selection or "",
    filename = current_filename(),
  })

  if not is_buffer_editable(bufnr) then
    copy_to_registers(expanded.text)
    notify("Buffer is read-only — copied " .. snippet.keyword .. " to your clipboard.", vim.log.levels.WARN)
    return false, "readonly"
  end

  local pos = vim.api.nvim_win_get_cursor(0)
  local row0 = opts.row0 ~= nil and opts.row0 or (pos[1] - 1)
  local start_col0 = opts.start_col0 ~= nil and opts.start_col0 or pos[2]
  local end_col0 = opts.end_col0 ~= nil and opts.end_col0 or pos[2]

  local line = vim.api.nvim_buf_get_lines(bufnr, row0, row0 + 1, false)[1] or ""
  if start_col0 > #line then start_col0 = #line end
  if end_col0 > #line then end_col0 = #line end
  if start_col0 < 0 then start_col0 = 0 end
  if end_col0 < start_col0 then end_col0 = start_col0 end

  vim.api.nvim_buf_set_text(bufnr, row0, start_col0, row0, end_col0, expanded.lines)

  local target_row1 = row0 + 1 + expanded.cursor_row_delta
  local target_col0
  if expanded.cursor_row_delta == 0 then
    target_col0 = start_col0 + expanded.cursor_col
  else
    target_col0 = expanded.cursor_col
  end
  local target_line = vim.api.nvim_buf_get_lines(bufnr, target_row1 - 1, target_row1, false)[1] or ""
  local in_insert = vim.api.nvim_get_mode().mode:sub(1, 1) == "i"
  local max_col = in_insert and #target_line or math.max(0, #target_line - 1)
  if target_col0 > max_col then
    target_col0 = max_col
  end
  vim.api.nvim_win_set_cursor(0, { target_row1, target_col0 })
  return true, expanded
end

--- Expand a /keyword immediately before the cursor in the current line.
--- Returns true if a snippet was expanded, false otherwise.
function M.expand_at_cursor()
  local snippets = load_snippets()
  local pos = vim.api.nvim_win_get_cursor(0)
  local row0 = pos[1] - 1
  local col0 = pos[2]
  local line = vim.api.nvim_buf_get_lines(0, row0, row0 + 1, false)[1] or ""
  -- In normal mode, cursor sits ON the last character of the keyword; include it if non-insert.
  local mode = vim.api.nvim_get_mode().mode
  local end_byte = col0
  if mode:sub(1, 1) ~= "i" and end_byte < #line then
    end_byte = end_byte + 1
  end

  local before = line:sub(1, end_byte)
  local kw, start1, end1 = core.parse_keyword_before_cursor(before)
  if not kw then
    notify("No /keyword before cursor.", vim.log.levels.INFO)
    return false
  end

  local snippet = core.find_snippet(snippets, kw)
  if not snippet then
    notify("No snippet found for " .. kw, vim.log.levels.WARN)
    return false
  end

  local ok = M.insert_snippet(snippet, {
    bufnr = 0,
    row0 = row0,
    start_col0 = start1 - 1,
    end_col0 = end1,
  })
  return ok
end

--- Open an interactive snippet picker via vim.ui.select (works with Telescope, fzf-lua, snacks, or native UI).
function M.pick()
  local snippets = load_snippets()
  if #snippets == 0 then
    notify("No snippets yet. Run :SlashtypeSave or :SlashtypeConnect.", vim.log.levels.INFO)
    return
  end
  vim.ui.select(snippets, {
    prompt = "Slashtype snippet:",
    format_item = function(item)
      local preview = (item.body or ""):gsub("\n", " ")
      if #preview > 60 then
        preview = preview:sub(1, 57) .. "..."
      end
      return string.format("%-14s  %s  —  %s", item.keyword, item.title or "", preview)
    end,
  }, function(choice)
    if not choice then
      return
    end
    M.insert_snippet(choice)
  end)
end

--- Save a new snippet locally (up to 20 free) or to the connected Slashtype cloud library.
function M.save_snippet(opts)
  opts = opts or {}
  local initial_body = opts.body or ""
  local function commit(keyword, body, title)
    local kw = core.normalize_keyword(keyword)
    if not kw then
      notify("Keyword must start with / and use letters, numbers, ., _, or -.", vim.log.levels.ERROR)
      return false
    end
    local clean_body = core.normalize_line_endings(body or "")
    if clean_body == "" then
      notify("Snippet body cannot be empty.", vim.log.levels.ERROR)
      return false
    end

    local snippets = load_snippets()
    local key = storage.read_key()
    local new_item = {
      keyword = kw,
      title = (title and title ~= "") and title or kw,
      body = clean_body,
    }

    if key then
      local ok, err = api.save_snippet(state.api_base, key, new_item)
      if not ok then
        notify("Could not save to cloud: " .. tostring(err), vim.log.levels.ERROR)
        return false
      end
    else
      local exists = core.find_snippet(snippets, kw) ~= nil
      if not exists and #snippets >= core.FREE_LOCAL_LIMIT then
        notify(
          "Free offline library holds " .. core.FREE_LOCAL_LIMIT .. " snippets. Connect your library with :SlashtypeConnect for unlimited synced snippets.",
          vim.log.levels.WARN
        )
        return false
      end
    end

    local updated = {}
    local replaced = false
    for _, s in ipairs(snippets) do
      if s.keyword:lower() == kw:lower() then
        updated[#updated + 1] = new_item
        replaced = true
      else
        updated[#updated + 1] = s
      end
    end
    if not replaced then
      updated[#updated + 1] = new_item
    end
    state.snippets = updated
    storage.write_local_snippets(updated)
    notify("Saved " .. kw .. (key and " (synced to cloud)." or " (saved locally)."))
    return true
  end

  if opts.keyword and opts.body then
    return commit(opts.keyword, opts.body, opts.title)
  end

  vim.ui.input({ prompt = "Slashtype /keyword (e.g. /sig): " }, function(kw)
    if not kw or kw == "" then
      return
    end
    if initial_body ~= "" then
      commit(kw, initial_body, kw)
      return
    end
    vim.ui.input({ prompt = "Snippet text for " .. kw .. ": " }, function(body)
      if not body or body == "" then
        return
      end
      commit(kw, body, kw)
    end)
  end)
end

--- Sync snippets from the connected Slashtype cloud library.
function M.sync(opts)
  opts = opts or {}
  local key = storage.read_key()
  if not key then
    if not opts.silent then
      notify("Not connected. Run :SlashtypeConnect to link your library at " .. state.api_base .. "/app/keys?app=neovim", vim.log.levels.WARN)
    end
    return false
  end
  local snippets, err = api.fetch_snippets(state.api_base, key)
  if not snippets then
    if not opts.silent then
      notify(tostring(err), vim.log.levels.ERROR)
    end
    return false
  end
  state.snippets = snippets
  state.connected = true
  storage.write_local_snippets(snippets)
  if not opts.silent then
    notify("Synced " .. #snippets .. " snippet" .. (#snippets == 1 and "" or "s") .. " from Slashtype.")
  end
  return true
end

--- Connect a scoped Slashtype Neovim app key (saved with 0600 permissions in ~/.slashtype/neovim-key).
function M.connect(raw_key)
  local function apply(key)
    if not key or key == "" then
      return
    end
    local snippets, err = api.fetch_snippets(state.api_base, key)
    if not snippets then
      notify("Could not verify key: " .. tostring(err), vim.log.levels.ERROR)
      return
    end
    local ok, werr = storage.write_key(key)
    if not ok then
      notify("Could not save key: " .. tostring(werr), vim.log.levels.ERROR)
      return
    end
    state.snippets = snippets
    state.connected = true
    storage.write_local_snippets(snippets)
    notify("Connected! Synced " .. #snippets .. " snippets (key saved 0600 in " .. storage.key_path() .. ").")
  end

  if type(raw_key) == "string" and raw_key ~= "" then
    apply(raw_key)
    return
  end

  notify("Create a Neovim key at " .. state.api_base .. "/app/keys?app=neovim")
  local key = vim.fn.inputsecret("Paste Slashtype Neovim key: ")
  if key and key ~= "" then
    apply(key)
  end
end

--- Disconnect cloud sync and delete the local key file.
function M.disconnect()
  storage.delete_key()
  state.connected = false
  notify("Disconnected from Slashtype cloud. Local cache kept at " .. storage.snippets_path())
end

--- Show connection status and snippet count.
function M.status()
  local snippets = load_snippets()
  local mode = state.connected and "connected (cloud)" or "offline (free local)"
  notify(string.format("v%s — %s — %d snippets — cache: %s", M.VERSION, mode, #snippets, storage.snippets_path()))
end

return M
