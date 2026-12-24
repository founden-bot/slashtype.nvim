-- Real headless Neovim integration test suite
-- Run: nvim --headless -u NONE --cmd "set rtp+=." -c "luafile tests/run_nvim_tests.lua" -c "qa!"
local slashtype = require("slashtype")
local cmp_source = require("slashtype.cmp").new()

-- Point HOME to an isolated temp dir so tests never touch the user's ~/.slashtype
local tmp_home = vim.fn.tempname()
vim.fn.mkdir(tmp_home, "p")
vim.env.HOME = tmp_home

local passed = 0
local function check(cond, msg)
  if not cond then
    vim.api.nvim_err_writeln("FAIL: " .. tostring(msg))
    vim.cmd("cquit 1")
  end
  passed = passed + 1
end

-- 1. Plugin auto-registered commands
check(vim.fn.exists(":SlashtypeExpand") == 2, ":SlashtypeExpand command registered")
check(vim.fn.exists(":SlashtypePick") == 2, ":SlashtypePick command registered")
check(vim.fn.exists(":SlashtypeSave") == 2, ":SlashtypeSave command registered")
check(vim.fn.exists(":SlashtypeConnect") == 2, ":SlashtypeConnect command registered")
check(vim.fn.exists(":SlashtypeSync") == 2, ":SlashtypeSync command registered")

-- 2. Expand /pr in a real Neovim buffer & verify exact {cursor} placement
do
  vim.cmd("enew!")
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "/pr" })
  vim.api.nvim_win_set_cursor(0, { 1, 2 })
  local ok = slashtype.expand_at_cursor()
  check(ok == true, "/pr expanded cleanly")
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  check(lines[1] == "## Summary", "line 1 is ## Summary")
  check(lines[2] == "- ", "line 2 has {cursor} stripped cleanly")
  local pos = vim.api.nvim_win_get_cursor(0)
  -- In normal mode, cursor on 2-byte line "- " clamps to col 1 (end of line)
  check(pos[1] == 2 and pos[2] == 1, "cursor landed at end of '- ' on row 2 (got " .. pos[1] .. "," .. pos[2] .. ")")
end

-- 3. CRLF normalization inside real buffer + custom save
do
  local saved = slashtype.save_snippet({
    keyword = "/win",
    title = "Windows CRLF test",
    body = "Line1\r\nLine2 {cursor}end\r\nLine3",
  })
  check(saved == true, "saved custom snippet locally")
  vim.cmd("enew!")
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "prefix /win" })
  vim.api.nvim_win_set_cursor(0, { 1, 10 })
  local ok = slashtype.expand_at_cursor()
  check(ok == true, "/win expanded cleanly")
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  check(lines[1] == "prefix Line1", "preserved line prefix")
  check(lines[2] == "Line2 end" and not lines[2]:find("\r", 1, true), "no CR characters in buffer")
  check(lines[3] == "Line3", "line 3 inserted")
  local pos = vim.api.nvim_win_get_cursor(0)
  check(pos[1] == 2 and pos[2] == 6, "cursor landed right before 'end'")
end

-- 4. Read-only / nomodifiable buffer safety (must NOT throw E21, copies to unnamed register)
do
  vim.cmd("enew!")
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "/lgtm" })
  vim.bo.modifiable = false
  vim.api.nvim_win_set_cursor(0, { 1, 4 })
  local ok = slashtype.expand_at_cursor()
  check(ok == false, "declined editing nomodifiable buffer")
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  check(lines[1] == "/lgtm", "nomodifiable buffer untouched")
  local reg = vim.fn.getreg('"')
  check(reg:find("LGTM", 1, true) ~= nil, "copied expanded snippet to register instead")
end

-- 5. nvim-cmp completion source ignores URLs and returns matches on /p
do
  local url_items = nil
  cmp_source:complete({ context = { cursor_before_line = "https://slashtype.co/p" } }, function(res)
    url_items = res.items
  end)
  check(url_items ~= nil and #url_items == 0, "cmp source ignores URLs")

  local matched_items = nil
  cmp_source:complete({ context = { cursor_before_line = "  /p" } }, function(res)
    matched_items = res.items
  end)
  check(matched_items ~= nil and #matched_items >= 1 and matched_items[1].label == "/pr", "cmp source matches /pr")
end

print(string.format("OK: %d real headless Neovim integration tests passed.", passed))
