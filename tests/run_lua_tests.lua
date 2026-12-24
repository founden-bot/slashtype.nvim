-- Standalone Lua unit tests for slashtype.core (runs with plain `lua` or `nvim -l`)
package.path = "./lua/?.lua;./lua/?/init.lua;" .. package.path

local core = require("slashtype.core")

local passed = 0
local function check(cond, msg)
  if not cond then
    error("FAIL: " .. tostring(msg), 2)
  end
  passed = passed + 1
end

-- 1. CRLF normalization
check(core.normalize_line_endings("a\r\nb\rc\n") == "a\nb\nc\n", "normalizes CRLF and CR to LF")

-- 2. Keyword normalization
check(core.normalize_keyword("pr") == "/pr", "adds leading slash")
check(core.normalize_keyword("  /code-review_1.0 ") == "/code-review_1.0", "trims valid keyword")
check(core.normalize_keyword("/") == nil, "rejects bare slash")
check(core.normalize_keyword("/has space") == nil, "rejects spaces")

-- 3. Boundary-safe keyword parsing (must ignore URLs and file paths)
do
  local kw, s, e = core.parse_keyword_before_cursor("/pr")
  check(kw == "/pr" and s == 1 and e == 3, "matches at start of line")

  local kw2, s2, e2 = core.parse_keyword_before_cursor("hello /review")
  check(kw2 == "/review" and s2 == 7 and e2 == 13, "matches after whitespace")

  local kw3 = core.parse_keyword_before_cursor("https://slashtype.co/pr")
  check(kw3 == nil, "ignores URL path segment")

  local kw4 = core.parse_keyword_before_cursor("src/components/pr")
  check(kw4 == nil, "ignores filesystem path")

  local kw5 = core.parse_keyword_before_cursor("(/todo")
  check(kw5 == "/todo", "matches after opening paren")
end

-- 4. Placeholder expansion + % escaping + {cursor} calculation + CRLF clipboard safety
do
  local res = core.expand_with_cursor(
    "File: {filename}\r\nDate: {date}\r\nClip: {clipboard}\r\n- {cursor}done",
    {
      filename = "main%1.lua",
      date = "2026-12-24",
      clipboard = "100% ready\r\nline2",
    }
  )
  check(not res.text:find("\r", 1, true), "strips all CR from body and clipboard")
  check(not res.text:find("{cursor}", 1, true), "removes {cursor} token")
  check(res.has_cursor == true, "reports has_cursor=true")
  check(res.text:find("main%1.lua", 1, true) ~= nil, "preserves % in filename")
  check(res.text:find("100% ready\nline2", 1, true) ~= nil, "preserves % and normalizes clipboard CRLF")
  check(res.cursor_row_delta == 4, "cursor row delta accounts for multiline clipboard (expected 4, got " .. res.cursor_row_delta .. ")")
  check(res.cursor_col == 2, "cursor col lands right after '- ' (expected 2, got " .. res.cursor_col .. ")")
end

-- 5. Default snippets normalization & filtering
do
  local defaults = core.normalize_snippets(core.DEFAULT_SNIPPETS)
  check(#defaults >= 8, "ships at least 8 starter snippets")
  check(core.find_snippet(defaults, "/pr") ~= nil, "finds /pr")
  check(core.find_snippet(defaults, "/PR") ~= nil, "case-insensitive lookup")
  local filtered = core.filter_snippets(defaults, "review")
  check(#filtered >= 1 and filtered[1].keyword == "/review", "filters by keyword/title")
end

print(string.format("OK: %d Lua core tests passed.", passed))
