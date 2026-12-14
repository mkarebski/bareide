local wezterm = require("wezterm")
local startup, window_title
local register = wezterm.on
wezterm.on = function(name, callback)
  if name == "gui-startup" then
    startup = callback
  elseif name == "format-window-title" then
    window_title = callback
  else
    register(name, callback)
  end
end

local config = dofile(os.getenv("BAREIDE_TEST_ROOT") .. "/wezterm.lua")
wezterm.on = register
local scheme = os.getenv("BAREIDE_THEME") == "dark" and "Catppuccin Mocha" or "Catppuccin Latte"
assert(config.color_scheme == scheme and wezterm.get_builtin_color_schemes()[scheme])
assert(window_title and window_title() == "BareIDE " .. os.getenv("BAREIDE_VERSION"), "Unexpected window title")

local active, split
local editor = {
  pane_id = function() return 7 end,
  split = function(_, options) split = options end,
  activate = function() active = true end,
}
local received
local spawn_window = wezterm.mux.spawn_window
wezterm.mux.spawn_window = function(command)
  received = command
  return {}, editor
end
local project = { cwd = os.getenv("BAREIDE_TEST_DIR") .. "/project folder", args = { "nvim" } }
assert(startup, "Missing WezTerm startup handler")(project)
wezterm.mux.spawn_window = spawn_window
assert(received == project and active, "Startup should focus the editor")
if os.getenv("BAREIDE_WELCOME") == "1" then
  assert(not split, "Welcome should not open a terminal pane")
else
  assert(split.direction == "Bottom" and split.size == 0.25 and split.cwd == project.cwd)
end

local function has_key(bindings, key)
  for _, binding in ipairs(bindings) do
    if binding.key == key then
      return true
    end
  end
end

assert(has_key(config.keys, "F12") and has_key(config.keys, "5") and has_key(config.keys, "'"))
assert(has_key(config.keys, "PageUp") and has_key(config.keys, "PageDown"))
for _, direction in ipairs({ "Up", "Down", "Left", "Right" }) do
  assert(has_key(config.key_tables.bareide_pane_navigation, direction .. "Arrow"))
end
assert(has_key(config.key_tables.bareide_second_ctrl, "phys:LeftControl"))
assert(has_key(config.key_tables.bareide_multicursor, "UpArrow"))
assert(has_key(config.key_tables.bareide_multicursor, "DownArrow"))
print("WezTerm layout, theme and key bindings OK")
return config
