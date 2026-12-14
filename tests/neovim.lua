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

local function check_picker(command, query, preview_text, check_entry, check_highlight)
  vim.v.errmsg = ""
  command({ layout_config = { preview_cutoff = 1 } })
  local prompt = api.nvim_get_current_buf()
  assert(vim.bo[prompt].filetype == "TelescopePrompt", "Telescope picker failed to open: " .. vim.v.errmsg)
  local picker = require("telescope.actions.state").get_current_picker(prompt)
  picker:reset_prompt(query)
  assert(vim.wait(2000, function()
    local state = picker.previewer.state
    return state and state.bufnr and api.nvim_buf_is_valid(state.bufnr)
      and table.concat(api.nvim_buf_get_lines(state.bufnr, 0, -1, false), "\n"):find(preview_text, 1, true) ~= nil
      and (not check_highlight or check_highlight(state.bufnr))
  end), "Missing Telescope preview for " .. query)
  assert(vim.v.errmsg == "", vim.v.errmsg)
  local entry = picker:get_selection()
  assert(entry and check_entry(entry), "Unexpected Telescope result for " .. query)
  require("telescope.actions").select_default(prompt)
end

local function setup()
  for _, name in ipairs({ "plenary.nvim", "nui.nvim", "neo-tree.nvim", "telescope.nvim", "catppuccin" }) do
    add_plugin(name)
  end
  vim.cmd.runtime("plugin/neo-tree.lua")
  vim.cmd.runtime("plugin/telescope.lua")
  vim.o.columns = 140
  vim.o.lines = 40
  vim.o.mouse = "a"
end

local function check()
  setup()
  vim.g.mapleader = " "
  local project = vim.env.BAREIDE_PROJECT_DIR
  vim.uv.chdir(project)
  vim.fn.writefile({ "outside" }, test_dir .. "/outside.txt")
  vim.fn.writefile({ "alpha", "bravo", "charlie" }, "first.txt")
  vim.fn.writefile({ "second" }, "second.txt")
  -- Model the current nvim-treesitter API without downloading any parsers.
  package.preload["nvim-treesitter"] = function() return {} end
  package.preload["nvim-treesitter.parsers"] = function() return {} end
  local theme = vim.env.BAREIDE_THEME
  if theme == "dark" then
    require("neo-tree").setup({ window = { width = 32 } })
  end
  dofile(root .. "/bareide.lua")
  assert(dofile(root .. "/projects.lua").recent()[1] == project, "Project launch did not update recent projects")

  local function check_status_label(label)
    assert(vim.wait(1000, function()
      return api.nvim_eval_statusline(vim.o.statusline, {}).str:find(label, 1, true) ~= nil
    end), "Status bar is missing " .. label)
  end
  check_status_label("No git repo")

  assert(vim.g.colors_name == (theme == "dark" and "catppuccin-mocha" or "catppuccin-latte"))
  assert(vim.wait(1000, function() return tree_window() ~= nil end), "Project explorer did not open")
  local tree = tree_window()
  assert(vim.wo[tree].winbar == "" and vim.o.showtabline == 0, "File tabs appeared over Neo-tree")
  if theme == "dark" then
    assert(api.nvim_win_get_width(tree) == 32, "BareIDE overwrote the custom explorer width")
  end
  local function tree_line(name)
    local buffer = api.nvim_win_get_buf(tree)
    for row, text in ipairs(api.nvim_buf_get_lines(buffer, 0, -1, false)) do
      if text:find(name, 1, true) then
        return row
      end
    end
  end
  assert(vim.wait(1000, function() return tree_line("first.txt") end), "Explorer did not render the initial files")
  local external_name = "created-by-agent-" .. theme .. ".txt"
  local external_file = project .. "/" .. external_name
  assert(vim.system({ "touch", external_file }):wait().code == 0)
  assert(vim.wait(2000, function() return tree_line(external_name) end),
    "Explorer did not show a file created by another process")
  assert(vim.fn.delete(external_file) == 0)
  assert(vim.wait(2000, function() return not tree_line(external_name) end),
    "Explorer kept showing a file removed outside the editor")

  local delete_name = "delete menu fixture.txt"
  local delete_path = project .. "/" .. delete_name
  assert(vim.system({ "touch", delete_path }):wait().code == 0)
  assert(vim.wait(2000, function() return tree_line(delete_name) end))
  local inputs = require("neo-tree.ui.inputs")
  local mouse_position, confirm = vim.fn.getmousepos, inputs.confirm
  local menu = [[PopUp.Delete\ File]]
  local accept, prompted = false, false
  inputs.confirm = function(message, callback)
    assert(message:find(delete_name, 1, true), message)
    prompted = true
    callback(accept)
  end
  vim.fn.getmousepos = function() return { winid = tree, line = tree_line(delete_name) } end
  local function delete_from_tree()
    api.nvim_exec_autocmds("MenuPopup", { group = "BareIDEExplorerMenu", pattern = "n", modeline = false })
    assert(vim.fn.menu_info(menu, "n").rhs == "<Cmd>BareIDEDeleteTreeFile<CR>", "Delete File is missing from the popup")
    api.nvim_win_set_cursor(tree, { tree_line("first.txt"), 0 })
    vim.cmd.BareIDEDeleteTreeFile()
  end
  delete_from_tree()
  assert(prompted and vim.fn.filereadable(delete_path) == 1, "Declining deletion removed the file")
  accept, prompted = true, false
  delete_from_tree()
  assert(prompted and vim.wait(2000, function() return not tree_line(delete_name) end))
  assert(vim.fn.filereadable(delete_path) == 0 and vim.fn.filereadable(project .. "/first.txt") == 1,
    "Delete File did not remove the clicked file")
  vim.fn.getmousepos = function() return { winid = 0, line = 0 } end
  api.nvim_exec_autocmds("MenuPopup", { group = "BareIDEExplorerMenu", pattern = "n", modeline = false })
  assert(vim.tbl_isempty(vim.fn.menu_info(menu, "n")), "Delete File leaked into the default popup")
  vim.fn.getmousepos, inputs.confirm = mouse_position, confirm
  vim.cmd("wincmd l")
  local editor = api.nvim_get_current_win()
  assert(editor ~= tree and vim.wo[editor].winbar ~= "")
  press("<A-1>")
  assert(vim.wait(1000, function() return tree_window() == nil end), "Alt+1 did not close Neo-tree")
  press("<A-1>")
  assert(vim.wait(1000, function() return tree_window() ~= nil end), "Alt+1 did not reopen Neo-tree")
  api.nvim_set_current_win(editor)

  local function listed_file(path)
    local buffer = vim.fn.bufadd(path)
    vim.bo[buffer].buflisted = true
    return buffer
  end
  local function editor_tabs()
    return api.nvim_eval_statusline(vim.wo[editor].winbar, { winid = editor, use_winbar = true }).str
  end
  local unique = listed_file("very/long/project/path/unique.ts")
  local first_copy = listed_file("feature/shared/index.ts")
  local second_copy = listed_file("legacy/shared/index.ts")
  local third_copy = listed_file("tools/index.ts")
  local names = editor_tabs()
  assert(names:find(" unique.ts ", 1, true), names)
  assert(names:find(" feature/shared/index.ts ", 1, true), names)
  assert(names:find(" legacy/shared/index.ts ", 1, true), names)
  assert(names:find(" tools/index.ts ", 1, true), names)
  vim.cmd.bdelete({ args = { tostring(second_copy), tostring(third_copy) } })
  names = editor_tabs()
  assert(names:find(" index.ts ", 1, true), names)

  local mouse_position, popup = vim.fn.getmousepos, vim.cmd.popup
  vim.fn.getmousepos = function() return { winid = editor } end
  vim.cmd.popup = function(opts)
    assert(opts.bang and opts.args[1] == "]BareIDEFileTab", "Right-click did not request the tab menu")
  end
  local function tab_action(buffer, action)
    BareIDESelectBuffer(buffer, 1, "r")
    vim.cmd.BareIDEFileTab(action)
  end
  BareIDESelectBuffer(unique, 1, "l")
  assert(api.nvim_get_current_buf() == unique, "Left-click did not select the tab")
  api.nvim_buf_set_lines(unique, 0, -1, false, { "unsaved change" })
  assert(editor_tabs():find(" unique.ts + ", 1, true), "Modified marker is missing")

  tab_action(first_copy, "split")
  assert(api.nvim_get_current_win() ~= editor and api.nvim_get_current_buf() == first_copy,
    "Split Vertically did not open the selected tab")
  vim.cmd.close()
  tab_action(unique, "close")
  assert(api.nvim_get_current_buf() == unique and vim.bo[unique].modified, "Close discarded a modified tab")
  local clean = listed_file("clean.txt")
  tab_action(first_copy, "close-others")
  assert(api.nvim_get_current_buf() == first_copy and vim.bo[unique].buflisted and vim.bo[unique].modified,
    "Close Others discarded a modified tab")
  assert(not vim.bo[clean].buflisted, "Close Others kept an unmodified tab open")
  vim.bo[unique].modified = false
  tab_action(unique, "close")
  assert(not vim.bo[unique].buflisted, "Close kept an unmodified tab open")
  tab_action(first_copy, "close")
  vim.fn.getmousepos = mouse_position
  vim.cmd.popup = popup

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

  local external_path = project .. "/external-change.txt"
  local previous_buffer = api.nvim_get_current_buf()
  vim.fn.writefile({ "original" }, external_path)
  local old_time = os.time() - 10
  assert(vim.uv.fs_utime(external_path, old_time, old_time))
  vim.cmd.edit(external_path)
  local external_buffer = api.nvim_get_current_buf()
  local function replace_on_disk(content)
    local result = vim.system({
      "sh", "-c", [[printf '%s\n' "$1" > "$2.tmp" && mv -- "$2.tmp" "$2"]], "sh", content, external_path,
    }):wait()
    assert(result.code == 0, result.stderr)
  end
  replace_on_disk("updated by another process")
  assert(vim.wait(2000, function()
    return api.nvim_buf_get_lines(external_buffer, 0, 1, false)[1] == "updated by another process"
  end), "Neovim did not reload a clean buffer after an external replacement")
  assert(not vim.bo[external_buffer].modified)

  api.nvim_buf_set_lines(external_buffer, 0, -1, false, { "unsaved editor changes" })
  replace_on_disk("conflicting changes on disk")
  vim.v.warningmsg = ""
  api.nvim_exec_autocmds("FocusGained", { modeline = false })
  assert(vim.wait(1000, function()
    return vim.v.warningmsg:find("W12", 1, true) ~= nil
  end), "Returning to the editor did not report the disk conflict")
  press("<C-s>n")
  assert(vim.fn.readfile(external_path)[1] == "conflicting changes on disk", "Save overwrote an external change")
  assert(vim.bo[external_buffer].modified
    and api.nvim_buf_get_lines(external_buffer, 0, 1, false)[1] == "unsaved editor changes",
    "Cancelling the save discarded local changes")
  api.nvim_win_set_buf(0, previous_buffer)
  api.nvim_buf_delete(external_buffer, { force = true })

  vim.cmd.edit("overflow-target.txt")
  local overflow_target = api.nvim_get_current_buf()
  press("<C-PageDown>")
  assert(api.nvim_buf_get_name(0) == test_dir .. "/outside.txt", "Next tab should wrap to the first file")
  press("<C-PageUp>")
  assert(api.nvim_get_current_buf() == overflow_target, "Previous tab should wrap to the last file")
  vim.cmd("rightbelow vsplit")
  vim.cmd("vertical resize 27")
  local narrow = api.nvim_get_current_win()
  local bar = api.nvim_eval_statusline(vim.wo[narrow].winbar, { winid = narrow, use_winbar = true }).str
  assert(bar:find("overflow-target.txt", 1, true) and bar:find("…", 1, true), bar)
  local long_path = listed_file("documentation-for-the-editor/config.ts")
  local duplicate = listed_file("app/config.ts")
  api.nvim_win_set_buf(narrow, long_path)
  bar = api.nvim_eval_statusline(vim.wo[narrow].winbar, { winid = narrow, use_winbar = true }).str
  assert(bar:find(" doc", 1, true) and bar:find("…/config.ts ", 1, true), bar)
  api.nvim_win_set_buf(narrow, overflow_target)
  vim.cmd.bdelete({ args = { tostring(long_path), tostring(duplicate) } })
  vim.cmd.BareIDEOpenFiles()
  local open_prompt = api.nvim_get_current_buf()
  local open_picker = require("telescope.actions.state").get_current_picker(open_prompt)
  open_picker:reset_prompt("Draft 1")
  assert(vim.wait(1000, function()
    local entry = open_picker:get_selection()
    return entry and entry.bufnr == draft
  end), "Open Files did not list the off-screen draft")
  require("telescope.actions").select_default(open_prompt)
  assert(api.nvim_get_current_win() == narrow and api.nvim_get_current_buf() == draft)
  vim.cmd.close()

  local telescope = require("telescope.builtin")
  vim.fn.writefile({ "-- preview fixture", "-- bareide live grep needle" }, "preview.lua")
  vim.fn.writefile({ "-- bareide hidden file fixture" }, ".bareide-hidden.lua")
  check_picker(telescope.live_grep, "bareide live grep needle", "-- bareide live grep needle", function(entry)
    return entry.filename:match("preview%.lua$") and entry.lnum == 2
  end, function(buffer)
    return vim.treesitter.highlighter.active[buffer] ~= nil
  end)
  assert(api.nvim_buf_get_name(0) == project .. "/preview.lua" and vim.fn.line(".") == 2)

  local query_get = vim.treesitter.query.get
  vim.treesitter.query.get = function(lang, query)
    if lang == "lua" and query == "highlights" then
      error("Incompatible Tree-sitter query")
    end
    return query_get(lang, query)
  end
  check_picker(telescope.live_grep, "bareide live grep needle", "-- bareide live grep needle", function(entry)
    return entry.filename:match("preview%.lua$") and entry.lnum == 2
  end, function(buffer)
    return vim.bo[buffer].syntax == "lua" and not vim.treesitter.highlighter.active[buffer]
  end)
  vim.treesitter.query.get = query_get

  check_picker(function(opts)
    opts.hidden = true
    telescope.find_files(opts)
  end, "bareide-hidden", "-- bareide hidden file fixture", function(entry)
    return entry.value:match("%.bareide%-hidden%.lua$")
  end)
  assert(api.nvim_buf_get_name(0) == project .. "/.bareide-hidden.lua")

  local function git(args)
    local result = vim.system(vim.list_extend({ "git" }, args), { cwd = project, text = true }):wait()
    assert(result.code == 0, result.stderr .. result.stdout)
    return result.stdout
  end
  git({ "init", "-q" })
  git({ "symbolic-ref", "HEAD", "refs/heads/review%start" })
  api.nvim_exec_autocmds("FocusGained", { modeline = false })
  check_status_label("Git review%start")

  vim.fn.writefile({ "original line" }, "review.txt")
  git({ "add", "review.txt" })
  git({ "-c", "user.name=BareIDE tests", "-c", "user.email=tests@example.invalid",
    "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null", "commit", "-qm", "Git diff fixture" })
  git({ "checkout", "-qb", "review-next" })
  api.nvim_exec_autocmds("FocusGained", { modeline = false })
  check_status_label("Git review-next")

  vim.fn.writefile({ "staged line" }, "review.txt")
  git({ "add", "review.txt" })
  vim.fn.writefile({ "staged line", "unstaged line" }, "review.txt")
  local status = git({ "status", "--short", "--", "review.txt" })
  check_picker(function() press("<Esc><Space>gs") end, "review.txt", "+unstaged line", function(entry)
    return entry.value == "review.txt"
  end)
  assert(api.nvim_buf_get_name(0) == project .. "/review.txt", "Git Status did not open the selected file")
  assert(git({ "status", "--short", "--", "review.txt" }) == status, "Git review changed the staging area")
  git({ "checkout", "--detach", "-q", "HEAD" })
  api.nvim_exec_autocmds("FocusGained", { modeline = false })
  check_status_label("Detached HEAD")

  check_picker(telescope.help_tags, "usr_01.txt", "*usr_01.txt*", function(entry)
    return entry.filename:match("/usr_01%.txt$")
  end)
  assert(vim.bo.filetype == "help")
  print("Neovim layout, Telescope pickers, splits, external changes, drafts and multicursor OK (" .. theme .. ")")
end

local function check_session(mode)
  setup()
  local project = vim.env.BAREIDE_PROJECT_DIR
  assert(vim.uv.chdir(project))
  local terminal_log = project .. "/terminal-starts"
  dofile(root .. "/bareide.lua")
  assert(vim.wait(1000, function() return tree_window() ~= nil end), "Session startup did not open Neo-tree")

  if mode == "save" then
    for _, name in ipairs({ "left.txt", "right.txt", "hidden.txt" }) do
      vim.fn.writefile({ "first line of " .. name, "second line of " .. name, "third line of " .. name }, name)
    end
    vim.cmd.edit("hidden.txt")
    vim.cmd.edit("left.txt")
    api.nvim_win_set_cursor(0, { 2, 4 })
    vim.cmd("rightbelow vsplit right.txt")
    local right_window = api.nvim_get_current_win()
    api.nvim_win_set_cursor(right_window, { 3, 5 })
    vim.cmd("belowright new")
    vim.cmd.terminal("echo started >> " .. vim.fn.shellescape(terminal_log) .. "; sleep 2")
    assert(vim.wait(1000, function() return vim.fn.filereadable(terminal_log) == 1 end))
    api.nvim_set_current_win(right_window)
    print("Prepared project session with split files and a terminal")
    vim.cmd.qall()
    return
  end

  if mode == "fresh" then
    assert(api.nvim_buf_get_name(0) == "" and #api.nvim_tabpage_list_wins(0) == 2,
      "A session was restored without enabling it or from another project")
    print("Started with a fresh layout")
    vim.cmd.qall()
    return
  end

  local windows = {}
  for _, window in ipairs(api.nvim_tabpage_list_wins(0)) do
    local buffer = api.nvim_win_get_buf(window)
    local name = vim.fn.fnamemodify(api.nvim_buf_get_name(buffer), ":t")
    windows[name] = window
    assert(vim.bo[buffer].buftype ~= "terminal", "A terminal was restored")
  end
  local left = assert(windows["left.txt"], "The left split was not restored")
  local right = assert(windows["right.txt"], "The right split was not restored")
  assert(#api.nvim_tabpage_list_wins(0) == 3, "The restored layout has extra windows")
  assert(api.nvim_get_current_win() == right, "The active split was not restored")
  local left_pos, right_pos = api.nvim_win_get_position(left), api.nvim_win_get_position(right)
  assert(left_pos[1] == right_pos[1] and left_pos[2] < right_pos[2], "The editor splits were not restored side by side")
  assert(vim.deep_equal(api.nvim_win_get_cursor(left), { 2, 4 }))
  assert(vim.deep_equal(api.nvim_win_get_cursor(right), { 3, 5 }))
  assert(vim.wo[left].winbar ~= "" and vim.wo[right].winbar ~= "", "A restored split is missing file tabs")
  assert(vim.fn.buflisted(project .. "/hidden.txt") == 1, "A hidden file tab was not restored")
  local text = api.nvim_buf_get_lines(api.nvim_win_get_buf(left), 0, 1, false)[1]
  assert(text == "changed while the editor was closed", "A restored buffer did not read the latest disk content")
  assert(vim.deep_equal(vim.fn.readfile(terminal_log), { "started" }), "A terminal command ran again")

  if mode == "dirty" then
    vim.cmd.close()
    press("<C-A-S-Insert>unsaved session draft<Esc>")
    local ok = pcall(vim.cmd.qall)
    assert(not ok and vim.bo.modified, "Normal quit did not protect the unsaved draft")
    print("Forced quit will exercise keeping the previous clean session")
    vim.cmd("qall!")
    return
  end
  assert(mode == "restore")
  print("Project session restored files, splits and cursors after a forced quit without running terminal commands")
  vim.cmd.qall()
end

local ok, failure = xpcall(arg[1] and function() check_session(arg[1]) end or check, debug.traceback)
if not ok then
  io.stderr:write(failure .. "\n")
  vim.cmd.cquit()
end
