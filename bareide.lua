assert(vim.fn.has("nvim-0.13") == 1, "BareIDE requires Neovim 0.13 or newer.")

local api = vim.api

-- Older Telescope releases still use the name removed in Neovim 0.13.
vim.tbl_islist = vim.tbl_islist or vim.islist

local has_previewers, previewers = pcall(require, "telescope.previewers.utils")
if has_previewers and type(previewers.ts_highlighter) == "function" then
  previewers.ts_highlighter = function(buffer, filetype)
    if not filetype or filetype == "" then
      return false
    end
    -- Older Telescope versions depend on nvim-treesitter APIs that are no longer available.
    -- Return false so Telescope falls back to syntax highlighting if the parser or query fails.
    local lang = vim.treesitter.language.get_lang(filetype)
    if not lang then
      return false
    end
    local ok, highlighted = pcall(function()
      if not vim.treesitter.query.get(lang, "highlights") then
        return false
      end
      vim.treesitter.start(buffer, lang)
      return true
    end)
    return ok and highlighted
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

local function file_name(file)
  return file.name ~= "" and vim.fn.fnamemodify(file.name, ":.")
    or "Draft " .. vim.b[file.bufnr].bareide_draft
end

local function find_open_files()
  require("telescope.pickers").new({}, {
    prompt_title = "Open Files",
    finder = require("telescope.finders").new_table({
      results = open_files(),
      entry_maker = function(file)
        local name = vim.fn.strtrans(file_name(file))
        return { bufnr = file.bufnr, value = file, ordinal = name, display = name }
      end,
    }),
    sorter = require("telescope.config").values.generic_sorter({}),
  }):find()
end
api.nvim_create_user_command("BareIDEOpenFiles", find_open_files, {})

local function cycle_file(direction)
  if vim.bo.buftype ~= "" then
    return
  end
  local files = open_files()
  local current = api.nvim_get_current_buf()
  for index, file in ipairs(files) do
    if file.bufnr == current then
      api.nvim_win_set_buf(0, files[(index - 1 + direction) % #files + 1].bufnr)
      return
    end
  end
  local file = files[direction > 0 and 1 or #files]
  if file then
    api.nvim_win_set_buf(0, file.bufnr)
  end
end

vim.keymap.set({ "n", "i" }, "<C-PageUp>", function() cycle_file(-1) end, { desc = "Previous file tab" })
vim.keymap.set({ "n", "i" }, "<C-PageDown>", function() cycle_file(1) end, { desc = "Next file tab" })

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
  if window == 0 then
    return
  end
  if buffer == 0 then
    if button == "l" then
      api.nvim_set_current_win(window)
      find_open_files()
    end
    return
  end
  if not api.nvim_buf_is_valid(buffer) then
    return
  end
  if button == "l" then
    api.nvim_set_current_win(window)
    api.nvim_win_set_buf(window, buffer)
  elseif button == "r" then
    tab_menu = { window = window, buffer = buffer }
    vim.cmd.popup({ args = { "]BareIDEFileTab" }, bang = true })
  end
end

local function tab_names(files)
  local names, groups = {}, {}
  for index, file in ipairs(files) do
    local name = file.name ~= "" and vim.fn.fnamemodify(file.name, ":t") or file_name(file)
    names[index] = name
    groups[name] = groups[name] or {}
    table.insert(groups[name], index)
  end

  for _, group in pairs(groups) do
    if #group > 1 then
      local counts, suffixes = {}, {}
      for _, index in ipairs(group) do
        local path = files[index].name ~= "" and files[index].name or names[index]
        local candidates = { path }
        for offset in path:gmatch("/()") do
          candidates[#candidates + 1] = path:sub(offset)
        end
        for _, suffix in ipairs(candidates) do
          counts[suffix] = (counts[suffix] or 0) + 1
        end
        suffixes[index] = candidates
      end
      for _, index in ipairs(group) do
        local candidates = suffixes[index]
        for candidate = #candidates, 1, -1 do
          local suffix = candidates[candidate]
          if counts[suffix] == 1 then
            names[index] = suffix
            break
          end
        end
      end
    end
  end
  return names
end

local function truncate_label(name, limit)
  local length = limit - 1
  local shortened = vim.fn.strcharpart(name, 0, length)
  while vim.fn.strdisplaywidth(shortened) > limit - 1 do
    length = length - 1
    shortened = vim.fn.strcharpart(name, 0, length)
  end
  return shortened .. "…"
end

local function tab_label(name, changed, width)
  local modified = changed == 1 and " +" or ""
  local limit = width - 2 - #modified
  if limit < 1 then
    return "…"
  end
  name = vim.fn.strtrans(name)
  if vim.fn.strdisplaywidth(name) > limit then
    local directory, basename = name:match("^(.*)/([^/]+)$")
    local directory_limit = basename and limit - vim.fn.strdisplaywidth(basename) - 1 or 0
    if directory_limit >= 2 then
      name = truncate_label(directory, directory_limit) .. "/" .. basename
    else
      name = truncate_label(name, limit)
    end
  end
  return " " .. name .. modified .. " "
end

function _G.BareIDEFileTabs()
  local window = tonumber(vim.g.statusline_winid) or 0
  local visible_buffer = api.nvim_win_get_buf(window)
  local width = api.nvim_win_get_width(window)
  local files = open_files()
  local names = tab_names(files)
  local labels, total, active = {}, 0, 1
  for index, file in ipairs(files) do
    labels[index] = tab_label(names[index], file.changed, width)
    total = total + vim.fn.strdisplaywidth(labels[index])
    if file.bufnr == visible_buffer then
      active = index
    end
  end

  local overflow = total > width
  local first, available = 1, width
  if overflow then
    available = math.max(0, width - 3)
    first = active
    labels[active] = tab_label(names[active], files[active].changed, available)
    local used = vim.fn.strdisplaywidth(labels[active])
    while first > 1 do
      local previous = vim.fn.strdisplaywidth(labels[first - 1])
      if used + previous > available then
        break
      end
      used = used + previous
      first = first - 1
    end
  end

  local tabs = {}
  for index = first, #files do
    local label_width = vim.fn.strdisplaywidth(labels[index])
    if label_width > available then
      break
    end
    available = available - label_width
    local file = files[index]
    local highlight = file.bufnr == visible_buffer and "TabLineSel" or "TabLine"
    tabs[#tabs + 1] = ("%%#%s#%%%d@v:lua.BareIDESelectBuffer@%s%%T"):format(
      highlight, file.bufnr, labels[index]:gsub("%%", "%%%%")
    )
  end
  tabs[#tabs + 1] = "%#TabLineFill#"
  if overflow then
    tabs[#tabs + 1] = "%=%#TabLine#%0@v:lua.BareIDESelectBuffer@" .. (width >= 3 and " … " or "…") .. "%T"
  end
  return table.concat(tabs)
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

local project = vim.env.BAREIDE_PROJECT_DIR
local git_status_request = 0
local function show_git_status(label)
  vim.o.statusline = " %f %m%=" .. label:gsub("%%", "%%%%") .. "  %l:%c "
end

local function refresh_git_status()
  git_status_request = git_status_request + 1
  local request = git_status_request
  local directory = project or vim.uv.cwd()
  if not directory or vim.fn.executable("git") ~= 1 then
    show_git_status("No git repo")
    return
  end

  vim.system({ "git", "-C", directory, "symbolic-ref", "--quiet", "--short", "HEAD" }, { text = true },
    vim.schedule_wrap(function(result)
      if request ~= git_status_request then
        return
      end
      if result.code == 0 then
        show_git_status("Git " .. vim.trim(result.stdout))
      elseif result.code == 1 then
        show_git_status("Detached HEAD")
      else
        show_git_status("No git repo")
      end
    end))
end

show_git_status("No git repo")
refresh_git_status()
api.nvim_create_autocmd({ "FocusGained", "DirChanged", "ShellCmdPost" }, {
  group = api.nvim_create_augroup("BareIDEGitStatus", { clear = true }),
  desc = "Refresh the project branch in the status bar",
  callback = refresh_git_status,
})

api.nvim_create_autocmd("FocusGained", {
  group = api.nvim_create_augroup("BareIDEExternalChanges", { clear = true }),
  desc = "Check for conflicting disk changes when returning to the editor",
  callback = function()
    vim.cmd.checktime()
  end,
})

vim.keymap.set("n", "<A-1>", "<Cmd>Neotree filesystem toggle left<CR>", { desc = "Project explorer" })
vim.keymap.set("n", "<C-s>", "<Cmd>update<CR>", { desc = "Save file" })
vim.keymap.set("n", "<Leader>gs", "<Cmd>Telescope git_status<CR>", { desc = "Review Git changes" })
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

-- Refresh the explorer after external writes while respecting explicit Neo-tree settings.
require("neo-tree.defaults").filesystem.use_libuv_file_watcher = true

local directory = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h")
local restored = project and vim.env.BAREIDE_SESSION == "1" and dofile(directory .. "/sessions.lua")(project)
local editor = api.nvim_get_current_win()
for _, window in ipairs(restored and api.nvim_list_wins() or { editor }) do
  update_file_tabs(window)
end
vim.cmd("Neotree filesystem show left")
api.nvim_set_current_win(editor)

if project then
  dofile(directory .. "/projects.lua").record(project)
end
