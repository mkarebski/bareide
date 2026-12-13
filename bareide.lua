assert(vim.fn.has("nvim-0.13") == 1, "BareIDE requires Neovim 0.13 or newer.")

local api = vim.api

-- Older Telescope releases still use the name removed in Neovim 0.13.
vim.tbl_islist = vim.tbl_islist or vim.islist

local has_previewers, previewers = pcall(require, "telescope.previewers.utils")
if has_previewers and type(previewers.ts_highlighter) == "function" then
  local highlight = previewers.ts_highlighter
  previewers.ts_highlighter = function(buffer, filetype)
    local ok, result = pcall(highlight, buffer, filetype)
    if ok then
      return result
    end
    -- Older Telescope versions can call APIs removed from nvim-treesitter.
    -- Fall back to Neovim's Tree-sitter API, then let Telescope use regex highlighting if needed.
    local lang = vim.treesitter.language.get_lang(filetype)
    return lang ~= nil and pcall(vim.treesitter.start, buffer, lang)
  end
end

vim.cmd.colorscheme(vim.env.BAREIDE_THEME == "dark" and "catppuccin-mocha" or "catppuccin-latte")

local tab_menu
local draft_number = 0

local function open_files()
  return vim.tbl_filter(function(buffer)
    return vim.bo[buffer.bufnr].buftype == ""
      and (buffer.name ~= "" or vim.b[buffer.bufnr].bareide_draft ~= nil)
  end, vim.fn.getbufinfo({ buflisted = 1 }))
end

local function close_file(buffer, replacement)
  if vim.bo[buffer].modified then
    return false
  end

  for _, window in ipairs(vim.fn.win_findbuf(buffer)) do
    replacement = replacement or api.nvim_create_buf(true, false)
    api.nvim_win_set_buf(window, replacement)
  end
  vim.cmd.bdelete({ args = { tostring(buffer) } })
  return true
end

api.nvim_create_user_command("BareIDEFileTab", function(opts)
  local context = tab_menu
  tab_menu = nil
  if not context or not api.nvim_win_is_valid(context.window)
      or not api.nvim_buf_is_valid(context.buffer) then
    return
  end

  local buffer = context.buffer
  api.nvim_set_current_win(context.window)
  if opts.args == "split" then
    vim.cmd("rightbelow vsplit")
    api.nvim_win_set_buf(0, buffer)
  elseif opts.args == "close" then
    local replacement
    for _, file in ipairs(open_files()) do
      if file.bufnr ~= buffer then
        replacement = file.bufnr
        break
      end
    end
    if not close_file(buffer, replacement) then
      vim.notify("Save the file before closing it.", vim.log.levels.WARN)
    end
  elseif opts.args == "close-others" then
    api.nvim_win_set_buf(context.window, buffer)
    local skipped = 0
    for _, file in ipairs(open_files()) do
      if file.bufnr ~= buffer and not close_file(file.bufnr, buffer) then
        skipped = skipped + 1
      end
    end
    if skipped > 0 then
      vim.notify(("Kept %d file(s) with unsaved changes."):format(skipped), vim.log.levels.WARN)
    end
  end
end, { nargs = 1 })

vim.cmd.anoremenu([[10 ]BareIDEFileTab.Close <Cmd>BareIDEFileTab close<CR>]])
vim.cmd.anoremenu([[20 ]BareIDEFileTab.Close\ Others <Cmd>BareIDEFileTab close-others<CR>]])
vim.cmd.anoremenu([[30 ]BareIDEFileTab.Split\ Vertically <Cmd>BareIDEFileTab split<CR>]])

function _G.BareIDESelectBuffer(buffer, _, button)
  local window = vim.fn.getmousepos().winid
  if window == 0 or not api.nvim_buf_is_valid(buffer) then
    return
  end
  if button == "l" then
    api.nvim_set_current_win(window)
    api.nvim_win_set_buf(window, buffer)
  elseif button == "r" then
    tab_menu = { window = window, buffer = buffer }
    vim.cmd("popup! ]BareIDEFileTab")
  end
end

function _G.BareIDEFileTabs()
  local visible_buffer = api.nvim_win_get_buf(vim.g.statusline_winid or 0)
  local tabs = {}
  for _, buffer in ipairs(open_files()) do
    local name = buffer.name ~= "" and vim.fn.fnamemodify(buffer.name, ":.")
      or "Draft " .. vim.b[buffer.bufnr].bareide_draft
    local highlight = buffer.bufnr == visible_buffer and "TabLineSel" or "TabLine"
    tabs[#tabs + 1] = ("%%#%s#%%%d@v:lua.BareIDESelectBuffer@ %s%s %%T"):format(
      highlight, buffer.bufnr, name:gsub("%%", "%%%%"), buffer.changed == 1 and " +" or ""
    )
  end
  return table.concat(tabs) .. "%#TabLineFill#"
end

local file_tabs = "%!v:lua.BareIDEFileTabs()"
local function update_file_tabs(window)
  local buffer = api.nvim_win_get_buf(window)
  if vim.bo[buffer].buftype == "" and api.nvim_win_get_config(window).relative == "" then
    vim.wo[window].winbar = file_tabs
  elseif vim.wo[window].winbar == file_tabs then
    vim.wo[window].winbar = ""
  end
end

vim.o.showtabline = 0
api.nvim_create_autocmd({ "BufWinEnter", "FileType" }, {
  group = api.nvim_create_augroup("BareIDEFileTabs", { clear = true }),
  callback = function(event)
    for _, window in ipairs(vim.fn.win_findbuf(event.buf)) do
      update_file_tabs(window)
    end
  end,
})
vim.o.laststatus = 3
vim.o.statusline = " %f %m%=%l:%c "

vim.keymap.set("n", "<A-1>", "<Cmd>Neotree filesystem toggle left<CR>", { desc = "Project explorer" })
vim.keymap.set("n", "<C-s>", "<Cmd>update<CR>", { desc = "Save file" })
vim.keymap.set({ "n", "i" }, "<C-e>", function()
  require("telescope.builtin").oldfiles({ cwd_only = true, prompt_title = "Recent files" })
end, { desc = "Recent project files" })

local function new_draft()
  if vim.bo.buftype ~= "" then
    for _, window in ipairs(api.nvim_tabpage_list_wins(0)) do
      if vim.bo[api.nvim_win_get_buf(window)].buftype == "" then
        api.nvim_set_current_win(window)
        break
      end
    end
    if vim.bo.buftype ~= "" then
      vim.cmd("botright vnew")
    end
  end

  draft_number = draft_number + 1
  local buffer = api.nvim_create_buf(true, false)
  vim.b[buffer].bareide_draft = draft_number
  vim.bo[buffer].swapfile = false
  api.nvim_win_set_buf(0, buffer)
  vim.cmd.startinsert()
end

vim.keymap.set({ "n", "i" }, "<C-A-S-Insert>", new_draft, { desc = "New draft" })

local function add_cursor(direction)
  if vim.v.cascading == true or vim.v.cascading == 1 or vim.bo.buftype ~= "" then
    return
  end

  local namespace = api.nvim_create_namespace("nvim.multicursor")
  local row = api.nvim_win_get_cursor(0)[1]
  local edge = row
  for _, mark in ipairs(api.nvim_buf_get_extmarks(0, namespace, 0, -1, {})) do
    edge = direction < 0 and math.min(edge, mark[2] + 1) or math.max(edge, mark[2] + 1)
  end
  local target = edge + direction
  if target >= 1 and target <= api.nvim_buf_line_count(0) then
    local column = vim.fn.virtcol2col(0, target, vim.fn.virtcol("."))
    api.nvim_buf_set_extmark(0, namespace, target - 1, math.max(0, column - 1), {})
  end
end

vim.keymap.set({ "n", "i" }, "<C-S-Up>", function() add_cursor(-1) end, { desc = "Add cursor above" })
vim.keymap.set({ "n", "i" }, "<C-S-Down>", function() add_cursor(1) end, { desc = "Add cursor below" })

local window_directions = { Left = "h", Down = "j", Up = "k", Right = "l" }
for direction, motion in pairs(window_directions) do
  vim.keymap.set("n", "<C-w><" .. direction .. ">", function()
    if vim.fn.winnr(motion) ~= vim.fn.winnr() then
      vim.cmd.wincmd({ args = { motion }, count = vim.v.count1 })
    elseif vim.env.WEZTERM_PANE then
      vim.system({ "wezterm", "cli", "activate-pane-direction", "--pane-id", vim.env.WEZTERM_PANE, direction }, function() end)
    end
  end, { desc = "Focus window to the " .. direction:lower() })
end

local editor = api.nvim_get_current_win()
update_file_tabs(editor)
vim.cmd("Neotree filesystem show left")
api.nvim_set_current_win(editor)
