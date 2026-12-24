-- Auto-loaded Neovim plugin registration for Slashtype (zero forced keymaps)
if vim.g.loaded_slashtype == 1 then
  return
end
vim.g.loaded_slashtype = 1

local function get_visual_selection()
  local mode = vim.fn.mode()
  local start_pos = vim.fn.getpos("'<")
  local end_pos = vim.fn.getpos("'>")
  if start_pos[2] == 0 or end_pos[2] == 0 then
    return ""
  end
  local lines = vim.api.nvim_buf_get_lines(0, start_pos[2] - 1, end_pos[2], false)
  if #lines == 0 then
    return ""
  end
  if #lines == 1 then
    lines[1] = lines[1]:sub(start_pos[3], end_pos[3])
  else
    lines[1] = lines[1]:sub(start_pos[3])
    lines[#lines] = lines[#lines]:sub(1, end_pos[3])
  end
  return table.concat(lines, "\n")
end

vim.api.nvim_create_user_command("SlashtypeExpand", function()
  require("slashtype").expand_at_cursor()
end, { desc = "Expand /keyword snippet before cursor" })

vim.api.nvim_create_user_command("SlashtypePick", function()
  require("slashtype").pick()
end, { desc = "Pick and insert a Slashtype snippet" })

vim.api.nvim_create_user_command("SlashtypeSave", function(cmd_opts)
  local body = ""
  if cmd_opts.range > 0 then
    body = get_visual_selection()
  end
  require("slashtype").save_snippet({ body = body })
end, { range = true, desc = "Save a new Slashtype snippet (or visual selection)" })

vim.api.nvim_create_user_command("SlashtypeConnect", function(cmd_opts)
  require("slashtype").connect(cmd_opts.args ~= "" and cmd_opts.args or nil)
end, { nargs = "?", desc = "Connect your Slashtype cloud library using a scoped Neovim key" })

vim.api.nvim_create_user_command("SlashtypeSync", function()
  require("slashtype").sync()
end, { desc = "Sync snippets from your Slashtype cloud library" })

vim.api.nvim_create_user_command("SlashtypeDisconnect", function()
  require("slashtype").disconnect()
end, { desc = "Disconnect Slashtype cloud sync and delete ~/.slashtype/neovim-key" })

vim.api.nvim_create_user_command("SlashtypeStatus", function()
  require("slashtype").status()
end, { desc = "Show Slashtype connection status and snippet count" })

vim.keymap.set({ "n", "i" }, "<Plug>(slashtype-expand)", function()
  require("slashtype").expand_at_cursor()
end, { desc = "Slashtype: Expand /keyword before cursor" })

vim.keymap.set({ "n", "i" }, "<Plug>(slashtype-pick)", function()
  require("slashtype").pick()
end, { desc = "Slashtype: Pick and insert snippet" })
