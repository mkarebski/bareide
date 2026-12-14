local api = vim.api
local directory = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h")
local recent = dofile(directory .. "/projects.lua").recent()
local theme = vim.env.BAREIDE_THEME == "dark" and "dark" or "light"
local session = vim.env.BAREIDE_SESSION == "1"

vim.o.background = theme
vim.o.termguicolors = false
vim.o.mouse = "a"
vim.o.laststatus = 0
vim.o.showcmd = false
vim.o.ruler = false
vim.wo.cursorline = true
vim.wo.wrap = false

local buffer = api.nvim_get_current_buf()
vim.bo[buffer].buftype = "nofile"
vim.bo[buffer].buflisted = false

local lines = { "", "  BareIDE", "", "  Open Folder…", "", "  Recent Projects" }
for _, path in ipairs(recent) do
  lines[#lines + 1] = "  " .. vim.fn.strtrans(vim.fn.fnamemodify(path, ":~"))
end
if #recent == 0 then
  lines[#lines + 1] = "  No recent projects yet."
end
lines[#lines + 1] = ""
lines[#lines + 1] = "  ↑ / ↓  Select     Enter  Open     Esc  Quit"

api.nvim_buf_set_lines(buffer, 0, -1, false, lines)
vim.bo[buffer].modifiable = false
local namespace = api.nvim_create_namespace("BareIDEWelcome")
for row, group in pairs({ [2] = "Title", [4] = "Directory", [6] = "Title", [#lines] = "Comment" }) do
  api.nvim_buf_set_extmark(buffer, namespace, row - 1, 2, { end_col = #lines[row], hl_group = group })
end
if #recent == 0 then
  api.nvim_buf_set_extmark(buffer, namespace, 6, 2, { end_col = #lines[7], hl_group = "Comment" })
end

local rows = { 4 }
for i = 1, #recent do
  rows[#rows + 1] = i + 6
end
local selected = #recent > 0 and 2 or 1
local function select(index)
  selected = math.max(1, math.min(index, #rows))
  api.nvim_win_set_cursor(0, { rows[selected], 2 })
end

local function open()
  local row = vim.fn.line(".")
  local path = recent[row - 6]
  if row == 4 then
    path = vim.fn.input({ prompt = "Open folder: ", completion = "dir", cancelreturn = "" })
    if path == "" then
      return
    end
    path = vim.fn.fnamemodify(path, ":p")
  end
  if not path then
    return
  end
  if vim.fn.isdirectory(path) ~= 1 then
    vim.notify("Folder does not exist: " .. path, vim.log.levels.WARN)
    return
  end
  local args = { directory .. "/bareide", "--theme", theme }
  if session then
    args[#args + 1] = "--session"
  end
  args[#args + 1] = path
  local job = vim.fn.jobstart(args, { detach = true })
  if job <= 0 then
    vim.notify("Could not launch BareIDE.", vim.log.levels.ERROR)
    return
  end
  vim.cmd.quit()
end

local function previous() select(selected - 1) end
local function next_row() select(selected + 1) end
for key, action in pairs({
  ["<Up>"] = previous,
  ["<Down>"] = next_row,
  k = previous,
  j = next_row,
  ["<CR>"] = open,
  ["<Esc>"] = vim.cmd.quit,
  q = vim.cmd.quit,
  ["<LeftMouse>"] = function()
    local mouse = vim.fn.getmousepos()
    for index, row in ipairs(rows) do
      if mouse.line == row then
        select(index)
        open()
        break
      end
    end
  end,
}) do
  vim.keymap.set("n", key, action, { buffer = buffer, nowait = true })
end
select(selected)
