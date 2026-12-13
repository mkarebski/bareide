local api = vim.api
local root = vim.env.BAREIDE_TEST_ROOT
local test_dir = vim.env.BAREIDE_TEST_DIR
local plugin_data = vim.env.BAREIDE_TEST_NVIM_DATA

local function add_plugin(name)
  local candidates = { plugin_data .. "/lazy/" .. name }
  vim.list_extend(candidates, vim.fn.glob(plugin_data .. "/site/pack/*/*/" .. name, false, true))
  for _, path in ipairs(candidates) do
    if vim.fn.isdirectory(path) == 1 then
      vim.opt.runtimepath:prepend(path)
      return
    end
  end
  error("Install " .. name .. " with lazy.nvim or vim.pack before running the tests.")
end

local function press(keys)
  api.nvim_feedkeys(api.nvim_replace_termcodes(keys, true, false, true), "xt", false)
end

local function tree_window()
  for _, window in ipairs(api.nvim_tabpage_list_wins(0)) do
    if vim.bo[api.nvim_win_get_buf(window)].filetype == "neo-tree" then
      return window
    end
  end
end

local function check_picker(command, query, preview_text, check_entry)
  vim.v.errmsg = ""
  command({ layout_config = { preview_cutoff = 1 } })
  local prompt = api.nvim_get_current_buf()
  assert(vim.bo[prompt].filetype == "TelescopePrompt")
  local picker = require("telescope.actions.state").get_current_picker(prompt)
  picker:reset_prompt(query)
  assert(vim.wait(2000, function()
    local state = picker.previewer.state
    return state and state.bufnr and api.nvim_buf_is_valid(state.bufnr)
      and table.concat(api.nvim_buf_get_lines(state.bufnr, 0, -1, false), "\n"):find(preview_text, 1, true) ~= nil
  end), "Missing Telescope preview for " .. query)
  assert(vim.v.errmsg == "", vim.v.errmsg)
  local entry = picker:get_selection()
  assert(entry and check_entry(entry), "Unexpected Telescope result for " .. query)
  require("telescope.actions").select_default(prompt)
end

local function check()
  for _, name in ipairs({ "plenary.nvim", "nui.nvim", "neo-tree.nvim", "telescope.nvim", "catppuccin" }) do
    add_plugin(name)
  end
  vim.cmd.runtime("plugin/neo-tree.lua")
  vim.o.columns = 140
  vim.o.lines = 40
  vim.o.mouse = "a"

  local project = test_dir .. "/project folder"
  vim.uv.chdir(project)
  vim.fn.writefile({ "outside" }, test_dir .. "/outside.txt")
  vim.fn.writefile({ "alpha", "bravo", "charlie" }, "first.txt")
  vim.fn.writefile({ "second" }, "second.txt")
  -- Model the current nvim-treesitter API without downloading any parsers.
  package.preload["nvim-treesitter"] = function() return {} end
  package.preload["nvim-treesitter.parsers"] = function() return {} end
  dofile(root .. "/bareide.lua")

  local theme = vim.env.BAREIDE_THEME
  assert(vim.g.colors_name == (theme == "dark" and "catppuccin-mocha" or "catppuccin-latte"))
  assert(vim.wait(1000, function() return tree_window() ~= nil end), "Project explorer did not open")
  local tree = tree_window()
  assert(vim.wo[tree].winbar == "" and vim.o.showtabline == 0, "File tabs appeared over Neo-tree")
  vim.cmd("wincmd l")
  local editor = api.nvim_get_current_win()
  assert(editor ~= tree and vim.wo[editor].winbar ~= "")
  press("<A-1>")
  assert(vim.wait(1000, function() return tree_window() == nil end), "Alt+1 did not close Neo-tree")
  press("<A-1>")
  assert(vim.wait(1000, function() return tree_window() ~= nil end), "Alt+1 did not reopen Neo-tree")
  api.nvim_set_current_win(editor)

  vim.cmd.edit(test_dir .. "/outside.txt")
  vim.cmd.edit("first.txt")
  vim.cmd.edit("second.txt")
  local tabs = api.nvim_eval_statusline(vim.wo[editor].winbar, { winid = editor, use_winbar = true }).str
  assert(tabs:find("first.txt", 1, true) and tabs:find("second.txt", 1, true))
  assert(vim.fn.menu_info([[\]BareIDEFileTab.Split\ Vertically]], "n").name == "Split Vertically")
  press("<C-e>")
  local prompt = api.nvim_get_current_buf()
  assert(vim.bo[prompt].filetype == "TelescopePrompt", "Ctrl+E did not open the picker")
  local picker = require("telescope.actions.state").get_current_picker(prompt)
  assert(vim.wait(1000, function()
    return picker.manager and picker.manager:num_results() > 0
  end), "Ctrl+E did not list recent project files")
  assert(picker.manager:num_results() == 1 and picker.manager:get_entry(1).value == project .. "/first.txt")
  require("telescope.actions").select_default(prompt)
  assert(api.nvim_buf_get_name(0) == project .. "/first.txt", "Ctrl+E selection did not open the file")

  vim.cmd("rightbelow vsplit second.txt")
  local second = api.nvim_get_current_win()
  press("<C-w><Left>")
  assert(api.nvim_get_current_win() == editor)
  press("<C-w><Right>")
  assert(api.nvim_get_current_win() == second)
  local cli_log = test_dir .. "/wezterm-cli"
  vim.fn.delete(cli_log)
  vim.env.WEZTERM_PANE = "7"
  press("<C-w><Down>")
  assert(vim.wait(1000, function() return vim.fn.filereadable(cli_log) == 1 end))
  assert(table.concat(vim.fn.readfile(cli_log), " ") == "cli activate-pane-direction --pane-id 7 Down")
  press("<C-w>c")
  assert(not api.nvim_win_is_valid(second))

  press("<C-A-S-Insert>")
  assert(vim.b.bareide_draft == 1 and BareIDEFileTabs():find("Draft 1", 1, true))
  press("iDraft text<Esc>")
  local draft = api.nvim_get_current_buf()
  vim.cmd.edit("first.txt")
  assert(api.nvim_buf_get_lines(draft, 0, -1, false)[1] == "Draft text")

  api.nvim_win_set_cursor(0, { 2, 0 })
  press("<C-S-Up>")
  press("<C-S-Down>")
  press("iX<Esc><C-l>")
  assert(vim.deep_equal(api.nvim_buf_get_lines(0, 0, -1, false), { "Xalpha", "Xbravo", "Xcharlie" }))
  press("<C-s>")
  assert(vim.fn.readfile("first.txt")[1] == "Xalpha")

  local telescope = require("telescope.builtin")
  vim.fn.writefile({ "-- preview fixture", "-- bareide live grep needle" }, "preview.lua")
  vim.fn.writefile({ "-- bareide hidden file fixture" }, ".bareide-hidden.lua")
  check_picker(telescope.live_grep, "bareide live grep needle", "-- bareide live grep needle", function(entry)
    return entry.filename:match("preview%.lua$") and entry.lnum == 2
  end)
  assert(api.nvim_buf_get_name(0) == project .. "/preview.lua" and vim.fn.line(".") == 2)

  check_picker(function(opts)
    opts.hidden = true
    telescope.find_files(opts)
  end, "bareide-hidden", "-- bareide hidden file fixture", function(entry)
    return entry.value:match("%.bareide%-hidden%.lua$")
  end)
  assert(api.nvim_buf_get_name(0) == project .. "/.bareide-hidden.lua")

  check_picker(telescope.help_tags, "usr_01.txt", "*usr_01.txt*", function(entry)
    return entry.filename:match("/usr_01%.txt$")
  end)
  assert(vim.bo.filetype == "help")
  print("Neovim layout, Telescope pickers, splits, draft and multicursor OK (" .. theme .. ")")
end

local ok, failure = xpcall(check, debug.traceback)
if not ok then
  io.stderr:write(failure .. "\n")
  vim.cmd.cquit()
end
