-- ensure term gui colors are on before loading colorscheme
vim.opt.termguicolors = true

-- theme
vim.cmd.colorscheme("doom-one")
--require('wombat').setup({ ansi_colors_name = "ghostty" })
--vim.cmd.colorscheme("wombat")

-- set ruler and light-mode contrast overrides based on background
local function apply_theme_overrides()
  if vim.o.background == "light" then
    vim.api.nvim_set_hl(0, "ColorColumn", { bg = "#dadde3" })
    vim.api.nvim_set_hl(0, "CursorLine", { bg = "#dadde3" })
    vim.api.nvim_set_hl(0, "CursorLineNr", { fg = "#222221", bg = "#dadde3", bold = true })
    vim.api.nvim_set_hl(0, "LineNr", { fg = "#6a6d75", bg = "NONE" })
    vim.api.nvim_set_hl(0, "Comment", { fg = "#5c6370" })
    vim.api.nvim_set_hl(0, "@comment", { link = "Comment" })
    vim.api.nvim_set_hl(0, "EndOfBuffer", { fg = "#8c9199", bg = "NONE" })
    vim.api.nvim_set_hl(0, "NonText", { fg = "#8c9199", bold = true })
    vim.api.nvim_set_hl(0, "Whitespace", { fg = "#8c9199" })
    vim.api.nvim_set_hl(0, "FoldColumn", { fg = "#8c9199", bg = "NONE" })
    vim.api.nvim_set_hl(0, "WinSeparator", { fg = "#8c9199", bg = "NONE" })
    vim.api.nvim_set_hl(0, "VertSplit", { fg = "#8c9199", bg = "NONE" })
    vim.api.nvim_set_hl(0, "Separator", { fg = "#8c9199", bg = "NONE" })
    vim.api.nvim_set_hl(0, "FloatBorder", { fg = "#6a6d75", bg = "NONE" })
    vim.api.nvim_set_hl(0, "StatusLine", { fg = "#222221", bg = "#cfd4dc" })
    vim.api.nvim_set_hl(0, "StatusLineNC", { fg = "#5c6370", bg = "#dadde3" })
    vim.api.nvim_set_hl(0, "Pmenu", { fg = "#222221", bg = "#dadde3" })
    vim.api.nvim_set_hl(0, "PmenuSel", { fg = "#f5f5f5", bg = "#4078f2" })
  else
    vim.api.nvim_set_hl(0, "ColorColumn", { bg = "#444444" })
  end
end

apply_theme_overrides()
vim.api.nvim_create_autocmd("ColorScheme", {
  pattern = "*",
  callback = apply_theme_overrides,
})

-- numbers, ruler, etc
vim.opt.modeline = true
vim.opt.ruler = true
vim.opt.number = true
vim.opt.autoindent = true

-- tabs
vim.opt.tabstop = 2
vim.opt.shiftwidth = 2
vim.opt.expandtab = true
