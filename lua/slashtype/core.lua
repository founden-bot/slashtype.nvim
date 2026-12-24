-- Slashtype core logic (pure Lua 5.1+ / LuaJIT / Lua 5.4 compatible, zero dependencies)
local M = {}

M.VERSION = "1.0.1"
M.FREE_LOCAL_LIMIT = 20
M.DEFAULT_API_BASE = "https://slashtype.co"

M.DEFAULT_SNIPPETS = {
  {
    keyword = "/pr",
    title = "Pull request summary",
    body = "## Summary\n- {cursor}\n\n## Verification\n- [ ] Tests pass\n- [ ] Checked edge cases",
  },
  {
    keyword = "/review",
    title = "Code review checklist",
    body = "Reviewed `{filename}` on {date}:\n- Correctness: {cursor}\n- Tests:\n- Follow-ups:",
  },
  {
    keyword = "/bug",
    title = "Bug report template",
    body = "**Steps to reproduce**\n1. {cursor}\n\n**Expected**\n\n**Actual**\n\n**File:** `{filename}`",
  },
  {
    keyword = "/todo",
    title = "Dated TODO comment",
    body = "TODO({date}): {cursor}",
  },
  {
    keyword = "/standup",
    title = "Daily standup update",
    body = "**Yesterday:**\n- {cursor}\n\n**Today:**\n- \n\n**Blockers:**\n- None",
  },
  {
    keyword = "/lgtm",
    title = "LGTM approval",
    body = "LGTM — verified cleanly. Ready to merge.",
  },
  {
    keyword = "/date",
    title = "ISO date",
    body = "{date}",
  },
  {
    keyword = "/shrug",
    title = "Shrug",
    body = "¯\\_(ツ)_/¯",
  },
}

--- Normalize Windows CRLF and lone CR line endings to LF so Neovim buffer APIs never insert ^M.
function M.normalize_line_endings(text)
  if type(text) ~= "string" then
    return ""
  end
  local out = text:gsub("\r\n", "\n"):gsub("\r", "\n")
  return out
end

--- Ensure a keyword starts with "/" and has trimmed whitespace.
function M.normalize_keyword(kw)
  if type(kw) ~= "string" then
    return nil
  end
  local trimmed = kw:match("^%s*(.-)%s*$")
  if not trimmed or trimmed == "" or trimmed == "/" then
    return nil
  end
  if trimmed:sub(1, 1) ~= "/" then
    trimmed = "/" .. trimmed
  end
  if not trimmed:match("^/[A-Za-z0-9._%-]+$") then
    return nil
  end
  return trimmed
end

--- Normalize a list of raw snippet tables, deduplicating by lowercase keyword.
function M.normalize_snippets(raw)
  local list = {}
  local seen = {}
  if type(raw) ~= "table" then
    return list
  end
  for _, item in ipairs(raw) do
    if type(item) == "table" then
      local kw = M.normalize_keyword(item.keyword or item.trigger or item.shortcut)
      local body = M.normalize_line_endings(item.body or item.content or item.text or "")
      if kw and body ~= "" then
        local key = kw:lower()
        if not seen[key] then
          seen[key] = true
          local raw_title = type(item.name) == "string" and item.name or item.title
          local title = type(raw_title) == "string" and raw_title:match("^%s*(.-)%s*$") or ""
          if title == "" then
            title = kw
          end
          list[#list + 1] = {
            keyword = kw,
            title = title,
            body = body,
          }
        end
      end
    end
  end
  return list
end

--- Check whether the character immediately before "/" is a safe word boundary (never inside URLs/paths).
local function is_boundary_char(ch)
  if ch == nil or ch == "" then
    return true
  end
  return ch:match("[%s%(%[%{<\"'`%.,;:!?%-]") ~= nil
end

--- Extract a /keyword right before the cursor (1-indexed byte offset on the line).
--- Returns keyword, start_col_1based, end_col_1based (inclusive) or nil.
function M.parse_keyword_before_cursor(line_before_cursor)
  if type(line_before_cursor) ~= "string" or line_before_cursor == "" then
    return nil
  end
  local start_pos, kw = line_before_cursor:match("()(/[A-Za-z0-9._%-]+)$")
  if not start_pos or not kw then
    return nil
  end
  local prev = start_pos > 1 and line_before_cursor:sub(start_pos - 1, start_pos - 1) or nil
  if not is_boundary_char(prev) then
    return nil
  end
  return kw, start_pos, #line_before_cursor
end

--- Find a snippet by exact keyword (case-insensitive fallback).
function M.find_snippet(snippets, keyword)
  if type(snippets) ~= "table" or type(keyword) ~= "string" then
    return nil
  end
  local lower = keyword:lower()
  local fallback = nil
  for _, s in ipairs(snippets) do
    if s.keyword == keyword then
      return s
    end
    if not fallback and s.keyword:lower() == lower then
      fallback = s
    end
  end
  return fallback
end

--- Filter snippets by prefix/substring query against keyword, title, or body.
function M.filter_snippets(snippets, query)
  if type(snippets) ~= "table" then
    return {}
  end
  local q = type(query) == "string" and query:lower() or ""
  if q == "" then
    return snippets
  end
  local out = {}
  for _, s in ipairs(snippets) do
    local kw = (s.keyword or ""):lower()
    local title = (s.title or ""):lower()
    if kw:find(q, 1, true) or title:find(q, 1, true) then
      out[#out + 1] = s
    end
  end
  return out
end

--- Split LF-normalized text into an array of lines (preserving trailing empty line).
function M.split_lines(text)
  local lines = {}
  local pos = 1
  local len = #text
  while true do
    local nl = text:find("\n", pos, true)
    if not nl then
      lines[#lines + 1] = text:sub(pos)
      break
    end
    lines[#lines + 1] = text:sub(pos, nl - 1)
    pos = nl + 1
  end
  return lines
end

--- Expand placeholders and calculate final cursor position relative to insertion start.
--- vars: { date, time, datetime, clipboard, selection, filename }
--- Returns { text = string, lines = string[], cursor_row_delta = number, cursor_col = number, has_cursor = boolean }
function M.expand_with_cursor(body, vars)
  vars = vars or {}
  local date_str = vars.date or os.date("%Y-%m-%d")
  local time_str = vars.time or os.date("%H:%M")
  local datetime_str = vars.datetime or (date_str .. " " .. time_str)
  local clipboard_str = M.normalize_line_endings(vars.clipboard or "")
  local selection_str = M.normalize_line_endings(vars.selection or "")
  local filename_str = vars.filename or ""

  local text = M.normalize_line_endings(body or "")

  -- Use function replacements so "%" in clipboard/selection/filename never fails Lua gsub.
  text = text:gsub("{date}", function() return date_str end)
  text = text:gsub("{time}", function() return time_str end)
  text = text:gsub("{datetime}", function() return datetime_str end)
  text = text:gsub("{clipboard}", function() return clipboard_str end)
  text = text:gsub("{selection}", function() return selection_str end)
  text = text:gsub("{filename}", function() return filename_str end)

  local cursor_start, cursor_end = text:find("{cursor}", 1, true)
  local has_cursor = cursor_start ~= nil
  local before_cursor
  if has_cursor then
    before_cursor = text:sub(1, cursor_start - 1)
    text = before_cursor .. text:sub(cursor_end + 1)
    -- Strip any duplicate {cursor} markers cleanly
    text = text:gsub("{cursor}", "")
  else
    before_cursor = text
  end

  local lines = M.split_lines(text)
  local before_lines = M.split_lines(before_cursor)
  local cursor_row_delta = #before_lines - 1
  local cursor_col = #before_lines[#before_lines]

  return {
    text = text,
    lines = lines,
    cursor_row_delta = cursor_row_delta,
    cursor_col = cursor_col,
    has_cursor = has_cursor,
  }
end

return M
