# slashtype.nvim

Cloud-synced `/keyword` text expander for Neovim 0.8+ (zero external Lua dependencies).

Type `/pr`, `/review`, `/bug`, `/todo`, or any custom `/keyword` inside Neovim and expand it with `{cursor}`, `{filename}`, `{clipboard}`, `{selection}`, `{date}`, and `{time}` — synced with the same Slashtype library you use in VS Code, Cursor, JetBrains IDEs, Sublime Text, macOS, Windows, Slack, Gmail, and browsers.

- **Website:** https://slashtype.co/neovim
- **Free offline mode:** 20 local snippets out of the box (`~/.slashtype/neovim-snippets.json`), no account required.
- **Cloud sync (optional):** Connect a scoped read-and-add Neovim key (`~/.slashtype/neovim-key`, `0600` permissions) to sync unlimited snippets across up to 5 computers ($39 once for life) or up to 25 team computers ($240/year flat).
- **Zero forced keymaps:** Follows Neovim plugin etiquette — only user commands and `<Plug>` mappings are registered unless you opt into `opts.keymap`.

## Installation

### lazy.nvim

```lua
{
  "founden-bot/slashtype.nvim",
  version = "*",
  opts = {
    -- Optional opt-in keymaps (none are forced by default):
    keymap = {
      expand = "<C-x>/",
      pick = "<leader>st",
    },
    auto_sync = false,
  },
}
```

### Optional `nvim-cmp` source

```lua
local cmp = require("cmp")
cmp.register_source("slashtype", require("slashtype.cmp").new())
-- Then add `{ name = "slashtype" }` to your cmp sources list.
```

### vim-plug

```vim
Plug 'founden-bot/slashtype.nvim'
```

## Commands

| Command | Action |
|---|---|
| `:SlashtypeExpand` | Expand the `/keyword` immediately before the cursor (copies to clipboard safely if buffer is read-only) |
| `:SlashtypePick` | Open interactive picker via `vim.ui.select` (works with Telescope, fzf-lua, snacks.nvim, or native UI) |
| `:SlashtypeSave` | Save a new snippet or visual selection (`:'<,'>SlashtypeSave`) |
| `:SlashtypeConnect [key]` | Connect your Slashtype library using a scoped key from https://slashtype.co/app/keys?app=neovim |
| `:SlashtypeSync` | Pull latest snippets from your connected library |
| `:SlashtypeDisconnect` | Delete `~/.slashtype/neovim-key` and stay in offline mode |
| `:SlashtypeStatus` | Print plugin version, mode, snippet count, and cache path |

## Placeholders

- `{cursor}` — Lands the cursor at this exact line and column after expansion
- `{filename}` — Current buffer file name (`expand("%:t")`)
- `{clipboard}` — System clipboard contents (read locally only when used)
- `{selection}` — Selected text when inserting/saving a selection
- `{date}` — Local date (`YYYY-MM-DD`)
- `{time}` — Local time (`HH:MM`)
- `{datetime}` — Local date and time (`YYYY-MM-DD HH:MM`)

## Testing

```bash
# Pure Lua core tests
lua tests/run_lua_tests.lua

# Real headless Neovim integration tests
nvim --headless -u NONE --cmd "set rtp+=." -c "runtime plugin/slashtype.lua" -c "luafile tests/run_nvim_tests.lua" -c "qa!"
```

## License

MIT
- **Obsidian (Desktop & Mobile):** [founden-bot/slashtype-obsidian](https://github.com/founden-bot/slashtype-obsidian) ([slashtype.co/obsidian](https://slashtype.co/obsidian))
- **Logseq:** [founden-bot/slashtype-logseq](https://github.com/founden-bot/slashtype-logseq) ([slashtype.co/logseq](https://slashtype.co/logseq))
- **More Slashtype plugins:** [SiYuan](https://slashtype.co/siyuan) · [Flow Launcher (Windows)](https://github.com/founden-bot/slashtype-flow-launcher) · [PopClip (Mac)](https://slashtype.co/download/Slashtype.popclipextz)
