-- Optional nvim-cmp source for Slashtype /keyword completions
-- Usage in nvim-cmp setup:
--   require("cmp").register_source("slashtype", require("slashtype.cmp").new())
--   sources = { { name = "slashtype" }, ... }
local core = require("slashtype.core")
local slashtype = require("slashtype")

local source = {}

function source.new()
  return setmetatable({}, { __index = source })
end

function source:get_debug_name()
  return "slashtype"
end

function source:get_trigger_characters()
  return { "/" }
end

function source:get_keyword_pattern()
  return [[\/[A-Za-z0-9._-]*]]
end

function source:complete(params, callback)
  local line = (params and params.context and params.context.cursor_before_line) or ""
  local start_pos, token = line:match("()(/[A-Za-z0-9._%-]*)$")
  if not start_pos or not token then
    callback({ items = {}, isIncomplete = false })
    return
  end
  local prev = start_pos > 1 and line:sub(start_pos - 1, start_pos - 1) or nil
  if prev and prev ~= "" and not prev:match("[%s%(%[%{<\"'`%.,;:!?%-]") then
    callback({ items = {}, isIncomplete = false })
    return
  end

  local snippets = slashtype.get_snippets()
  local matched = core.filter_snippets(snippets, token)
  local items = {}
  local filename = (vim and vim.fn and vim.fn.expand("%:t")) or ""
  for _, s in ipairs(matched) do
    local expanded = core.expand_with_cursor(s.body, { filename = filename })
    items[#items + 1] = {
      label = s.keyword,
      filterText = s.keyword .. " " .. (s.title or ""),
      insertText = expanded.text,
      detail = s.title or s.keyword,
      documentation = {
        kind = "markdown",
        value = "```text\n" .. s.body .. "\n```",
      },
      kind = 15, -- CompletionItemKind.Snippet
    }
  end
  callback({ items = items, isIncomplete = false })
end

return source
