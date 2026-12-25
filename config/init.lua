-- ║                    Author: Your Name                                     ║
-- ╚══════════════════════════════════════════════════════════════════════════╝

-- ============================================================================
-- GENERAL SETTINGS
-- ============================================================================

local opt = vim.opt
local g = vim.g
local map = vim.keymap.set

-- The first file or folder Neovim was started with, as a full path. Taken now:
-- the file tree changes the working folder when it opens one, and a relative
-- argument then points elsewhere.
local start_path = vim.fn.argc() > 0 and vim.fn.fnamemodify(vim.fn.argv(0), ":p") or ""

-- Set leader key BEFORE loading plugins
g.mapleader = " "
g.maplocalleader = ","

-- Visual settings
opt.number = true
opt.relativenumber = true
opt.numberwidth = 4
opt.cursorline = true
opt.textwidth = 80
opt.signcolumn = "yes"
opt.showmode = false

-- Tab and indentation
opt.tabstop = 4
opt.softtabstop = 4
opt.shiftwidth = 4
opt.expandtab = true
opt.autoindent = true
opt.smartindent = true

-- Search and navigation
opt.ignorecase = true
opt.smartcase = true
opt.hlsearch = true
opt.incsearch = true
opt.wildmenu = true
opt.wildmode = "longest:list,full"

-- Behavior and performance
opt.hidden = true
opt.mouse = "a"
opt.clipboard = "unnamedplus"
opt.scrolloff = 8
opt.sidescrolloff = 8
opt.backspace = "indent,eol,start"
opt.termguicolors = true

-- Files and backups
opt.backup = false
opt.swapfile = false
opt.undodir = vim.fn.expand("~/.vim/undo")
opt.undofile = true
vim.fn.mkdir(vim.fn.expand("~/.vim/undo"), "p")

-- ============================================================================
-- PLUGIN MANAGER (lazy.nvim)
-- ============================================================================

-- Bootstrap lazy.nvim if not installed
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.uv.fs_stat(lazypath) then
  vim.fn.system({
    "git",
    "clone",
    "--filter=blob:none",
    "https://github.com/folke/lazy.nvim.git",
    "--branch=stable",
    lazypath,
  })
end
opt.rtp:prepend(lazypath)

-- ============================================================================
-- STREET PUNK COLOURS
-- ============================================================================
-- The theme's colours. Text is at least 4.5:1 against what is behind it.
-- "deco" is not: it is for borders and guides only, never for text.
local punk = {
  bg = "#0d0508",
  red = "#ff2a45",
  cyan = "#2ff3ff",
  text = "#f4e9ec",
  slab = "#2a0d14",
  muted = "#a8737f",
  deco = "#7a4a54",
  -- shades
  panel = "#14070b", -- sidebar, tabs, popups, status bar
  line = "#1b0a10", -- current line
  select = "#4a1522", -- selection
  match = "#3a1520", -- other uses of the word under the cursor
  soft = "#d8c6cb", -- text one step down
  amber = "#ffc36b",
  violet = "#c89bff",
  green = "#7ee787",
  rose = "#ff6b7f",
  ice = "#9be9ff",
  err = "#ff2a45",
  warn = "#ffc36b",
  diff_add = "#12301c",
  diff_change = "#33260f",
  diff_delete = "#3d0f18",
  diff_text = "#4d3a14",
}

-- The chosen theme (./choose-profile.sh writes it). Without a usable file the
-- colours above stay and the look is unchanged.
local look = { separators = "none", icons = true }
do
  -- our name = name in the theme file
  local from = {
    bg = "bg", red = "accent", cyan = "accent2", text = "text", slab = "slab",
    muted = "muted", deco = "deco", panel = "panel", line = "line", select = "select",
    match = "match", soft = "soft", amber = "string", violet = "number",
    green = "good", rose = "accent_soft", ice = "accent2_soft", err = "error",
    warn = "warning", diff_add = "diff_add", diff_change = "diff_change",
    diff_delete = "diff_delete", diff_text = "diff_text",
  }
  local path = (vim.env.HOME or "") .. "/.config/dotfiles/theme.lua"
  if vim.uv.fs_stat(path) then
    local ok, theme = pcall(dofile, path)
    ok = ok and type(theme) == "table" and type(theme.colors) == "table"
    if ok then
      for _, key in pairs(from) do
        local value = theme.colors[key]
        ok = ok and type(value) == "string" and value:match("^#%x%x%x%x%x%x$") ~= nil
      end
    end
    if ok then
      for name, key in pairs(from) do punk[name] = theme.colors[key] end
      look.separators = theme.separators
      look.icons = theme.icons ~= "no"
    else
      _G.theme_warnings = { path }
      vim.schedule(function()
        vim.notify("Theme file ignored, run ./choose-profile.sh again: " .. path, vim.log.levels.WARN)
      end)
    end
  end
end

local function punk_colors(c)
  c.bg, c.bg_dark, c.bg_dark1, c.black = punk.bg, punk.panel, punk.panel, punk.bg
  c.bg_float, c.bg_popup, c.bg_sidebar, c.bg_statusline = punk.panel, punk.panel, punk.panel, punk.panel
  c.bg_highlight, c.bg_visual, c.bg_search = punk.line, punk.select, punk.select
  c.border, c.border_highlight = punk.deco, punk.red
  c.fg, c.fg_float, c.fg_dark, c.fg_sidebar = punk.text, punk.text, punk.soft, punk.soft
  c.fg_gutter = punk.deco
  c.comment, c.dark3, c.dark5, c.terminal_black = punk.muted, punk.muted, punk.muted, punk.muted
  -- syntax: functions cyan, keywords red, strings amber, numbers violet
  c.blue, c.blue1, c.blue2, c.blue5, c.blue6 = punk.cyan, punk.ice, punk.cyan, punk.ice, punk.ice
  c.cyan, c.magenta, c.magenta2, c.purple = punk.ice, punk.rose, punk.red, punk.red
  c.green, c.green1, c.green2, c.teal = punk.amber, punk.ice, punk.green, punk.green
  c.orange, c.yellow = punk.violet, punk.amber
  c.red, c.red1 = punk.red, punk.err
  c.error, c.warning, c.info, c.hint, c.todo = punk.err, punk.warn, punk.cyan, punk.green, punk.violet
  c.git = { add = punk.green, change = punk.amber, delete = punk.err, ignore = punk.muted }
  c.diff = { add = punk.diff_add, change = punk.diff_change, delete = punk.diff_delete, text = punk.diff_text }
end

local function punk_highlights(hl)
  local set = function(name, value) hl[name] = value end
  set("LineNr", { fg = punk.muted })
  set("LineNrAbove", { fg = punk.muted })
  set("LineNrBelow", { fg = punk.muted })
  set("CursorLineNr", { fg = punk.cyan, bold = true })
  set("CursorLine", { bg = punk.line })
  set("Comment", { fg = punk.muted, italic = true })
  set("Visual", { bg = punk.select })
  set("Search", { fg = punk.text, bg = punk.select })
  set("IncSearch", { fg = punk.bg, bg = punk.cyan })
  set("CurSearch", { fg = punk.bg, bg = punk.cyan })
  set("Pmenu", { fg = punk.text, bg = punk.panel })
  set("PmenuSel", { fg = punk.cyan, bg = punk.select, bold = true })
  set("NormalFloat", { fg = punk.text, bg = punk.panel })
  set("WinSeparator", { fg = punk.slab })
  set("NvimTreeNormal", { fg = punk.soft, bg = punk.panel })
  set("NvimTreeFolderName", { fg = punk.soft })
  set("NvimTreeOpenedFolderName", { fg = punk.cyan })
  set("NvimTreeRootFolder", { fg = punk.muted, bold = true })
  set("NvimTreeGitDirty", { fg = punk.amber })
  set("NvimTreeGitNew", { fg = punk.green })
  set("NvimTreeCursorLine", { bg = punk.slab })
  set("NvimTreeWinSeparator", { fg = punk.slab, bg = punk.panel })
  set("TelescopeSelection", { fg = punk.cyan, bg = punk.slab })
  set("IlluminatedWordText", { bg = punk.match })
  set("IlluminatedWordRead", { bg = punk.match })
  set("IlluminatedWordWrite", { bg = punk.match })
  set("IblIndent", { fg = punk.slab, nocombine = true })
  set("IblScope", { fg = punk.deco, nocombine = true })
  set("WinBar", { fg = punk.soft, bg = punk.bg })
  set("WinBarNC", { fg = punk.muted, bg = punk.bg })
end

local punk_lualine = (function()
  local function mode(color)
    return {
      a = { fg = punk.bg, bg = color, gui = "bold" },
      b = { fg = punk.cyan, bg = punk.slab },
      c = { fg = punk.soft, bg = punk.panel },
    }
  end
  return {
    normal = mode(punk.red),
    insert = mode(punk.cyan),
    visual = mode(punk.amber),
    replace = mode(punk.violet),
    command = mode(punk.green),
    inactive = mode(punk.muted),
  }
end)()

-- ============================================================================
-- FILE TABS AND PATH LINE
-- ============================================================================

-- Close a file's tab. The windows showing it get another file first, so the
-- layout stays. A file with unsaved changes is never closed from here
-- (bufferline's own default would throw the changes away).
function _G.punk_close_buffer(bufnr)
  if not bufnr or bufnr == 0 then bufnr = vim.api.nvim_get_current_buf() end
  if not vim.api.nvim_buf_is_valid(bufnr) then return end
  if vim.bo[bufnr].modified then
    vim.notify("Tab kept: unsaved changes", vim.log.levels.WARN)
    return
  end

  local shown_in = vim.fn.win_findbuf(bufnr)
  local other
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if b ~= bufnr and vim.bo[b].buflisted and vim.bo[b].buftype == "" then
      other = b
      break
    end
  end
  if #shown_in > 0 then
    other = other or vim.api.nvim_create_buf(true, false)
    for _, win in ipairs(shown_in) do vim.api.nvim_win_set_buf(win, other) end
  end

  local ok, err = pcall(vim.cmd.bdelete, { args = { bufnr } })
  if not ok then
    for _, win in ipairs(shown_in) do vim.api.nvim_win_set_buf(win, bufnr) end
    vim.notify("Tab kept: " .. tostring(err):gsub("^.-(E%d+)", "%1"), vim.log.levels.WARN)
  end
end

-- The line above the editor: the file's folders and name. Neovim reads the
-- result as a template, so every % in a name is doubled: a name must never run.
function _G.punk_path()
  local win = vim.g.statusline_winid or vim.api.nvim_get_current_win()
  local name = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win))
  local shown = vim.fn.fnamemodify(name, ":~:.")
  local path = shown:gsub("%%", "%%%%"):gsub("/", " › ")
  if look.separators == "bracket" then return " ╡ " .. path .. " ╞" end
  return " " .. path
end

local no_path_line = { NvimTree = true, gitcommit = true, gitrebase = true }
local function update_path_line()
  local win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_win_get_buf(win)
  local wanted = vim.api.nvim_win_get_config(win).relative == ""
    and vim.bo[buf].buftype == ""
    and not no_path_line[vim.bo[buf].filetype]
    and vim.api.nvim_buf_get_name(buf) ~= ""
  vim.wo[win][0].winbar = wanted and "%{%v:lua.punk_path()%}" or ""
end
vim.api.nvim_create_autocmd(
  { "BufWinEnter", "BufEnter", "WinEnter", "FileType", "TermOpen", "BufFilePost", "BufWritePost" },
  {
    group = vim.api.nvim_create_augroup("punk_path_line", { clear = true }),
    callback = update_path_line,
  }
)

-- Define plugins
local plugins = {
  -- Appearance & Themes
  {
    "folke/tokyonight.nvim",
    lazy = false,
    priority = 1000,
    opts = {
      style = "night",
      transparent = false,
      -- its cache does not notice changes inside the two functions
      cache = false,
      on_colors = punk_colors,
      on_highlights = punk_highlights,
    },
  },
  {
    "akinsho/bufferline.nvim",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    config = function()
      local function tab(fg, bg, extra)
        return vim.tbl_extend("force", { fg = fg, bg = bg }, extra or {})
      end
      local on = { bold = true, italic = false }
      require("bufferline").setup({
        options = {
          always_show_bufferline = true,
          -- never bufferline's default, "bdelete!"
          close_command = function(n) _G.punk_close_buffer(n) end,
          right_mouse_command = function(n) _G.punk_close_buffer(n) end,
          middle_mouse_command = function(n) _G.punk_close_buffer(n) end,
          indicator = { style = "none" },
          separator_style = ({ slant = "slant", bracket = { "[", "]" } })[look.separators] or "thin",
          show_buffer_icons = look.icons,
          offsets = {
            { filetype = "NvimTree", text = "EXPLORER", highlight = "NvimTreeRootFolder", text_align = "left" },
          },
        },
        highlights = {
          fill = tab(punk.muted, punk.panel),
          background = tab(punk.muted, punk.panel),
          buffer_visible = tab(punk.soft, punk.panel),
          buffer_selected = tab(punk.cyan, punk.bg, on),
          modified = tab(punk.amber, punk.panel),
          modified_visible = tab(punk.amber, punk.panel),
          modified_selected = tab(punk.amber, punk.bg),
          close_button = tab(punk.muted, punk.panel),
          close_button_visible = tab(punk.muted, punk.panel),
          close_button_selected = tab(punk.red, punk.bg),
          duplicate = tab(punk.muted, punk.panel),
          duplicate_visible = tab(punk.muted, punk.panel),
          duplicate_selected = tab(punk.muted, punk.bg),
          separator = tab(punk.slab, punk.panel),
          separator_visible = tab(punk.slab, punk.panel),
          separator_selected = tab(punk.slab, punk.bg),
          offset_separator = tab(punk.slab, punk.panel),
        },
      })
    end,
  },
  {
    "nvim-lualine/lualine.nvim",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    config = function()
      require("lualine").setup({
        options = {
          theme = punk_lualine,
          icons_enabled = look.icons,
          component_separators = look.separators == "bracket" and { left = "╱", right = "╱" }
            or { left = "", right = "" },
          section_separators = look.separators == "slant" and { left = "\u{e0b8}", right = "\u{e0ba}" }
            or { left = "", right = "" },
          globalstatus = true,
        },
        sections = {
          lualine_a = { "mode" },
          lualine_b = {
            { "branch", icon = look.icons and "" or "" },
            {
              "diagnostics",
              sections = { "error", "warn" },
              symbols = look.icons and { error = "✗ ", warn = "⚠ " } or { error = "E ", warn = "W " },
              always_visible = true,
            },
          },
          lualine_c = {},
          lualine_x = {
            { function() return string.format("Ln %d, Col %d", vim.fn.line("."), vim.fn.virtcol(".")) end },
            {
              function()
                if vim.bo.expandtab then return "Spaces: " .. vim.fn.shiftwidth() end
                return "Tab width: " .. vim.bo.tabstop
              end,
            },
            { "encoding" },
            { "fileformat", symbols = { unix = "LF", dos = "CRLF", mac = "CR" } },
            { "filetype" },
          },
          lualine_y = {},
          lualine_z = {},
        },
      })
    end,
  },

  -- File Explorer
  {
    "nvim-tree/nvim-tree.lua",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    config = function()
      require("nvim-tree").setup({
        actions = { open_file = { quit_on_open = false } },
        renderer = {
          icons = {
            show = {
              file = look.icons,
              folder = look.icons,
              folder_arrow = true,
              git = look.icons,
            },
          },
        },
        filters = { dotfiles = false },
        git = { enable = true },
      })
    end,
  },

  -- Fuzzy Finder
  {
    "nvim-telescope/telescope.nvim",
    dependencies = { "nvim-lua/plenary.nvim" },
    config = function()
      local telescope = require("telescope")
      local builtin = require("telescope.builtin")
      telescope.setup({
        defaults = {
          layout_strategy = "horizontal",
          layout_config = { width = 0.9, height = 0.6 },
        },
      })
    end,
  },

  -- Treesitter for better syntax highlighting
  {
    "nvim-treesitter/nvim-treesitter",
    build = ":TSUpdate",
    config = function()
      vim.treesitter.language.register("bash", "sh")
      vim.api.nvim_create_autocmd("FileType", {
        callback = function()
          pcall(vim.treesitter.start)
        end,
      })
    end,
  },

  -- Mason (auto-install LSP servers)
  {
    "williamboman/mason.nvim",
    config = function()
      require("mason").setup()
    end,
  },
  {
    "williamboman/mason-lspconfig.nvim",
    dependencies = { "williamboman/mason.nvim", "neovim/nvim-lspconfig" },
    config = function()
      require("mason-lspconfig").setup({
        ensure_installed = { "lua_ls", "pyright", "ts_ls", "bashls" },
        automatic_installation = true,
      })
    end,
  },

  -- LSP and Completion
  {
    "neovim/nvim-lspconfig",
    dependencies = { "hrsh7th/nvim-cmp", "hrsh7th/cmp-nvim-lsp", "williamboman/mason-lspconfig.nvim" },
    config = function()
      local capabilities = require("cmp_nvim_lsp").default_capabilities()

      -- Lua
      vim.lsp.config.lua_ls = {
        cmd = { "lua-language-server" },
        filetypes = { "lua" },
        root_markers = { ".luarc.json", ".git" },
        capabilities = capabilities,
        settings = {
          Lua = {
            diagnostics = { globals = { "vim" } },
            workspace = { checkThirdParty = false },
          },
        },
      }

      -- Python
      vim.lsp.config.pyright = {
        cmd = { "pyright-langserver", "--stdio" },
        filetypes = { "python" },
        root_markers = { "pyrightconfig.json", "pyproject.toml", ".git" },
        capabilities = capabilities,
      }

      -- TypeScript/JavaScript
      vim.lsp.config.ts_ls = {
        cmd = { "typescript-language-server", "--stdio" },
        filetypes = { "typescript", "typescriptreact", "javascript", "javascriptreact" },
        root_markers = { "tsconfig.json", "package.json", ".git" },
        capabilities = capabilities,
      }

      -- Bash / sh (uses shellcheck for diagnostics when it is installed)
      vim.lsp.config.bashls = {
        cmd = { "bash-language-server", "start" },
        filetypes = { "sh", "bash" },
        root_markers = { ".git" },
        capabilities = capabilities,
      }

      vim.lsp.enable({ "lua_ls", "pyright", "ts_ls", "bashls" })

      -- LSP keybindings (activate when LSP attaches)
      vim.api.nvim_create_autocmd("LspAttach", {
        callback = function(ev)
          local opts = { buffer = ev.buf }
          map("n", "gd", vim.lsp.buf.definition, opts)
          map("n", "gr", vim.lsp.buf.references, opts)
          map("n", "K", vim.lsp.buf.hover, opts)
          map("n", "<Leader>rn", vim.lsp.buf.rename, opts)
          map("n", "<Leader>ca", vim.lsp.buf.code_action, opts)
          map("n", "[d", vim.diagnostic.goto_prev, opts)
          map("n", "]d", vim.diagnostic.goto_next, opts)
        end,
      })
    end,
  },
  {
    "hrsh7th/nvim-cmp",
    dependencies = {
      "hrsh7th/cmp-nvim-lsp",
      "hrsh7th/cmp-buffer",
      "hrsh7th/cmp-path",
      "L3MON4D3/LuaSnip",
    },
    config = function()
      local cmp = require("cmp")
      cmp.setup({
        snippet = {
          expand = function(args)
            require("luasnip").lsp_expand(args.body)
          end,
        },
        mapping = cmp.mapping.preset.insert({
          ["<C-b>"] = cmp.mapping.scroll_docs(-4),
          ["<C-f>"] = cmp.mapping.scroll_docs(4),
          ["<C-Space>"] = cmp.mapping.complete(),
          ["<C-e>"] = cmp.mapping.abort(),
          ["<CR>"] = cmp.mapping.confirm({ select = true }),
        }),
        sources = cmp.config.sources({
          { name = "nvim_lsp" },
          { name = "luasnip" },
        }, {
          { name = "buffer" },
          { name = "path" },
        }),
      })
    end,
  },

  -- Editing & Navigation
  { "tpope/vim-commentary" },
  { "tpope/vim-surround" },
  { "tpope/vim-repeat" },
  {
    "windwp/nvim-autopairs",
    event = "InsertEnter",
    config = function()
      require("nvim-autopairs").setup()
    end,
  },
  {
    url = "https://codeberg.org/andyg/leap.nvim",
    config = function()
      vim.keymap.set("n", "s", "<Plug>(leap)")
      vim.keymap.set("n", "S", "<Plug>(leap-from-window)")
      vim.keymap.set({ "x", "o" }, "s", "<Plug>(leap-forward)")
      vim.keymap.set({ "x", "o" }, "S", "<Plug>(leap-backward)")
    end,
  },

  -- Option+h/j/k/l: move across nvim splits and tmux panes with the same keys
  {
    "christoomey/vim-tmux-navigator",
    init = function()
      vim.g.tmux_navigator_no_mappings = 1
    end,
    config = function()
      local nav = { silent = true }
      map("n", "<M-h>", "<cmd>TmuxNavigateLeft<cr>", nav)
      map("n", "<M-j>", "<cmd>TmuxNavigateDown<cr>", nav)
      map("n", "<M-k>", "<cmd>TmuxNavigateUp<cr>", nav)
      map("n", "<M-l>", "<cmd>TmuxNavigateRight<cr>", nav)
    end,
  },

  -- Git Integration
  { "tpope/vim-fugitive" },
  {
    "lewis6991/gitsigns.nvim",
    config = function()
      require("gitsigns").setup({
        signs = {
          add = { text = "+" },
          change = { text = "~" },
          delete = { text = "-" },
          topdelete = { text = "‾" },
          changedelete = { text = "~" },
        },
        on_attach = function(bufnr)
          local gs = require("gitsigns")
          local opts = { buffer = bufnr }
          map("n", "]c", gs.next_hunk, opts)
          map("n", "[c", gs.prev_hunk, opts)
          map("n", "<Leader>hs", gs.stage_hunk, opts)
          map("n", "<Leader>hr", gs.reset_hunk, opts)
          map("n", "<Leader>hb", gs.blame_line, opts)
          map("n", "<Leader>hd", gs.diffthis, opts)
        end,
      })
    end,
  },

  -- Which-key (keybinding popup)
  {
    "folke/which-key.nvim",
    config = function()
      local wk = require("which-key")
      wk.setup({
        delay = 300,
      })
      wk.add({
        { "<Leader>f", group = "Find" },
        { "<Leader>ff", desc = "Find files" },
        { "<Leader>fg", desc = "Live grep" },
        { "<Leader>fb", desc = "Buffers" },
        { "<Leader>fh", desc = "Help tags" },
        { "<Leader>w", desc = "Save" },
        { "<Leader>q", desc = "Quit" },
        { "<Leader>Q", desc = "Force quit" },
        { "<Leader>n", desc = "Toggle file explorer" },
        { "<Leader>e", desc = "Focus file explorer" },
        { "<Leader>/", desc = "Toggle comment" },
        { "<Leader>rn", desc = "Rename symbol" },
        { "<Leader>ca", desc = "Code action" },
        { "<Leader>h",  group = "Git hunks" },
        { "<Leader>hs", desc = "Stage hunk" },
        { "<Leader>hr", desc = "Reset hunk" },
        { "<Leader>hb", desc = "Blame line" },
        { "<Leader>hd", desc = "Diff this" },
      })
    end,
  },

  -- Visual Enhancements
  {
    "lukas-reineke/indent-blankline.nvim",
    main = "ibl",
    config = function()
      require("ibl").setup()
    end,
  },
  {
    "RRethy/vim-illuminate",
    config = function()
      require("illuminate").configure({
        delay = 250,
      })
    end,
  },
}

-- Load plugins
require("lazy").setup(plugins, {
  install = { colorscheme = { "tokyonight" } },
  checker = { enabled = true, notify = false },
  change_detection = { notify = false },
})

-- ============================================================================
-- THEME & COLORS
-- ============================================================================

opt.background = "dark"
vim.cmd.colorscheme("tokyonight")

-- ============================================================================
-- KEY MAPPINGS
-- ============================================================================

-- Quick save and quit
map("n", "<Leader>w", ":w<CR>", { noremap = true, silent = true })
map("n", "<Leader>q", ":q<CR>", { noremap = true, silent = true })
map("n", "<Leader>Q", ":q!<CR>", { noremap = true, silent = true })

-- NvimTree toggle
map("n", "<Leader>n", ":NvimTreeToggle<CR>", { noremap = true, silent = true })
map("n", "<Leader>e", ":NvimTreeFocus<CR>", { noremap = true, silent = true })

-- Telescope keybinds
local builtin = require("telescope.builtin")
map("n", "<Leader>ff", builtin.find_files, {})
map("n", "<Leader>fg", builtin.live_grep, {})
map("n", "<Leader>fb", builtin.buffers, {})
map("n", "<Leader>fh", builtin.help_tags, {})

-- Better navigation between windows
map("n", "<C-h>", "<C-w>h", { noremap = true })
map("n", "<C-j>", "<C-w>j", { noremap = true })
map("n", "<C-k>", "<C-w>k", { noremap = true })
map("n", "<C-l>", "<C-w>l", { noremap = true })

-- Disable arrow keys (force hjkl)
map("n", "<Up>", "<Nop>", { noremap = true })
map("n", "<Down>", "<Nop>", { noremap = true })
map("n", "<Left>", "<Nop>", { noremap = true })
map("n", "<Right>", "<Nop>", { noremap = true })

-- Better indentation in visual mode
map("v", "<", "<gv", { noremap = true })
map("v", ">", ">gv", { noremap = true })

-- Comment toggle
map("n", "<Leader>/", ":Commentary<CR>", { noremap = true, silent = true })
map("v", "<Leader>/", ":Commentary<CR>", { noremap = true, silent = true })

-- ============================================================================
-- AUTOCOMMANDS
-- ============================================================================

local augroup = vim.api.nvim_create_augroup("user_commands", { clear = true })

-- Remove trailing whitespace on save
vim.api.nvim_create_autocmd("BufWritePre", {
  group = augroup,
  pattern = "*",
  callback = function()
    local save_pos = vim.fn.getpos(".")
    vim.cmd([[%s/\s\+$//e]])
    vim.fn.setpos(".", save_pos)
  end,
})

-- Highlight on yank
vim.api.nvim_create_autocmd("TextYankPost", {
  group = augroup,
  callback = function()
    vim.highlight.on_yank({ higroup = "IncSearch", timeout = 100 })
  end,
})

-- ============================================================================
-- THE SIDEBAR
-- ============================================================================

local sidebar_group = vim.api.nvim_create_augroup("punk_sidebar", { clear = true })

local function is_sidebar(win)
  return vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "NvimTree"
end

-- The tab page's windows, floating ones left out, split into sidebar and editors
local function layout(tab)
  local sidebar, editors = {}, {}
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tab or 0)) do
    if vim.api.nvim_win_get_config(win).relative == "" then
      table.insert(is_sidebar(win) and sidebar or editors, win)
    end
  end
  return sidebar, editors
end

local function open_sidebar(options)
  require("nvim-tree.api").tree.toggle(vim.tbl_extend("force", { focus = false }, options or {}))
end

-- Opens with a file or folder. Not for Git's messages and lists, when comparing
-- files, for piped text, or in a narrow window.
local piped = false
vim.api.nvim_create_autocmd("StdinReadPre", {
  group = sidebar_group,
  callback = function() piped = true end,
})

local function wants_sidebar()
  if vim.fn.argc() == 0 or piped or vim.o.columns < 100 then return false end
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.wo[win].diff then return false end
  end
  local name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":t")
  return vim.bo.filetype ~= "gitcommit" and vim.bo.filetype ~= "gitrebase"
    and name ~= "COMMIT_EDITMSG" and name ~= "git-rebase-todo"
end

vim.api.nvim_create_autocmd("VimEnter", {
  group = sidebar_group,
  callback = function()
    local folder = start_path
    if vim.fn.isdirectory(folder) == 0 then
      if wants_sidebar() then open_sidebar() end
      return
    end
    -- For a folder, nvim-tree has already filled the whole window with the tree
    -- by now. Give that window an empty file instead (the tree's own buffer is
    -- left for nvim-tree to look after) and open the tree beside it.
    if vim.o.columns < 100 then return end
    vim.schedule(function()
      vim.cmd.cd(vim.fn.fnameescape(folder))
      vim.cmd.enew()
      local editor = vim.api.nvim_get_current_win()
      local tree = require("nvim-tree.api").tree
      -- nvim-tree notices a moment later that its tree has left the window; until
      -- then "open" does nothing. Wait for that (a second at most).
      local function open_beside(tries)
        if tree.is_visible() and tries < 100 then
          vim.defer_fn(function() open_beside(tries + 1) end, 10)
          return
        end
        tree.open({ path = folder })
        if vim.api.nvim_win_is_valid(editor) then vim.api.nvim_set_current_win(editor) end
      end
      open_beside(0)
    end)
  end,
})

-- Quitting the last editor window must not leave the sidebar behind. The sidebar
-- closes first, so that Neovim's own quit rules apply, unsaved changes included.
-- If Neovim then refuses to quit, the sidebar comes back.
vim.api.nvim_create_autocmd("QuitPre", {
  group = sidebar_group,
  callback = function()
    local current = vim.api.nvim_get_current_win()
    local sidebar, editors = layout()
    if #sidebar == 0 or #editors ~= 1 or editors[1] ~= current then return end
    for _, win in ipairs(sidebar) do vim.api.nvim_win_close(win, true) end
    vim.v.errmsg = ""
    -- only runs if Neovim is still here
    vim.schedule(function()
      -- "more files to edit": the next try quits, but only if no command runs
      -- before it, and opening the sidebar would be one
      if vim.v.errmsg:match("^E173") then return end
      if vim.api.nvim_win_is_valid(current) and #(layout(vim.api.nvim_win_get_tabpage(current))) == 0 then
        open_sidebar()
      end
    end)
  end,
})

-- Closing is not quitting (:bdelete, :close, closing a window): if that leaves
-- only the sidebar, put an editor window back with another file, or an empty one.
-- A file with unsaved changes comes first, so it stays in view.
local function restore_editor()
  local sidebar, editors = layout()
  if #sidebar == 0 or #editors > 0 then return end
  local pick
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].buflisted and vim.bo[buf].buftype == "" then
      if vim.bo[buf].modified then
        pick = buf
        break
      end
      pick = pick or buf
    end
  end
  local width = vim.api.nvim_win_get_width(sidebar[1])
  local tree_width = math.min(30, math.floor(width / 3))
  vim.api.nvim_set_current_win(sidebar[1])
  vim.cmd("rightbelow vertical new")
  local empty = vim.api.nvim_get_current_buf()
  if pick then
    vim.api.nvim_win_set_buf(0, pick)
    vim.api.nvim_buf_delete(empty, {})
  end
  vim.api.nvim_win_set_width(sidebar[1], tree_width)
end
vim.api.nvim_create_autocmd("WinClosed", {
  group = sidebar_group,
  callback = function() vim.schedule(restore_editor) end,
})

-- ============================================================================
-- FOOTER
-- ============================================================================

-- vim: set foldmethod=marker :

