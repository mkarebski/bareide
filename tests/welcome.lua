local root = vim.env.BAREIDE_TEST_ROOT
local test_dir = vim.env.BAREIDE_TEST_DIR
local projects = dofile(root .. "/projects.lua")
local project = test_dir .. "/project folder"
local second = test_dir .. "/another project"
local missing = test_dir .. "/removed project"
vim.fn.mkdir(second)
vim.fn.mkdir(missing)
assert(#projects.recent() == 0)
dofile(root .. "/welcome.lua")
assert(vim.fn.line(".") == 4 and vim.api.nvim_buf_get_lines(0, 6, 7, false)[1]:match("No recent projects"))

projects.record(project)
projects.record(second)
projects.record(project)
projects.record(missing)
vim.fn.delete(missing, "d")
assert(vim.deep_equal(projects.recent(), { project, second }))

vim.cmd.enew()
dofile(root .. "/welcome.lua")
assert(vim.fn.line(".") == 7)
local function press(keys)
  vim.api.nvim_feedkeys(vim.keycode(keys), "xt", false)
end
press("<Down>")
assert(vim.fn.line(".") == 8)

local expected = second
local want_session = false
local jobstart = vim.fn.jobstart
local quit = vim.cmd.quit
local launched
vim.fn.jobstart = function(args, opts)
  local expected_args = { root .. "/bareide", "--theme", "dark" }
  if want_session then
    expected_args[#expected_args + 1] = "--session"
  end
  expected_args[#expected_args + 1] = expected
  assert(vim.deep_equal(args, expected_args))
  assert(opts.detach)
  launched = true
  return 1
end
vim.cmd.quit = function() end
press("<CR>")
assert(launched, "Enter did not open the selected project")
vim.cmd.enew()
vim.env.BAREIDE_SESSION = "1"
dofile(root .. "/welcome.lua")
want_session = true
expected = project
launched = false
press("<CR>")
assert(launched, "Session mode did not open the most recent project")
press("<Up>")
assert(vim.fn.line(".") == 4)
local input = vim.fn.input
vim.fn.input = function(opts)
  assert(opts.completion == "dir")
  return project
end
expected = project .. "/"
launched = false
press("<CR>")
assert(launched, "Open Folder did not open the entered path")
vim.fn.input = input
vim.fn.jobstart = jobstart
vim.cmd.quit = quit
print("Welcome screen and recent projects OK")
