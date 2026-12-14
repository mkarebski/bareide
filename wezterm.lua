local wezterm = require("wezterm")
local config = wezterm.config_builder()
local welcome = os.getenv("BAREIDE_WELCOME") == "1"

config.initial_cols = 140
config.initial_rows = 40
config.font_size = 10
config.color_scheme = os.getenv("BAREIDE_THEME") == "dark" and "Catppuccin Mocha" or "Catppuccin Latte"
config.enable_tab_bar = false

local version = os.getenv("BAREIDE_VERSION")
wezterm.on("format-window-title", function()
  return version and "BareIDE " .. version or "BareIDE"
end)

local function open_bottom_terminal(editor)
  return editor:split({
    direction = "Bottom",
    size = 0.25,
    cwd = wezterm.GLOBAL.bareide_project_dir,
  })
end

wezterm.on("gui-startup", function(cmd)
  wezterm.GLOBAL.bareide_project_dir = cmd and cmd.cwd
  local _, editor = wezterm.mux.spawn_window(cmd or {})
  wezterm.GLOBAL.bareide_editor_pane_id = editor:pane_id()
  if not welcome then
    open_bottom_terminal(editor)
  end
  editor:activate()
end)

local function terminal_layout(pane)
  local tab = pane:tab()
  local editor, terminal
  for _, info in ipairs(tab:panes_with_info()) do
    if info.pane:pane_id() == wezterm.GLOBAL.bareide_editor_pane_id then
      editor = info.pane
    elseif not terminal or info.pane:pane_id() == pane:pane_id() then
      terminal = info.pane
    end
  end
  return tab, editor, terminal
end

local function toggle_terminal(_, pane)
  if welcome then
    return
  end
  local tab, editor, terminal = terminal_layout(pane)
  if not editor then
    return
  end
  if not terminal then
    tab:set_zoomed(false)
    open_bottom_terminal(editor):activate()
  elseif tab:set_zoomed(false) then
    terminal:activate()
  else
    editor:activate()
    tab:set_zoomed(true)
  end
end

local function split_terminal(direction)
  return wezterm.action_callback(function(_, pane)
    if welcome then
      return
    end
    local tab, editor, terminal = terminal_layout(pane)
    if not editor then
      pane:split({ direction = direction })
      return
    end

    tab:set_zoomed(false)
    if not terminal then
      open_bottom_terminal(editor):activate()
      return
    end
    terminal:split({ direction = direction }):activate()
  end)
end

local split_right = split_terminal("Right")
local split_below = split_terminal("Bottom")
local action = wezterm.action
local send_ctrl_w = action.SendKey({ key = "w", mods = "CTRL" })
local activate_pane_navigation = action.ActivateKeyTable({
  name = "bareide_pane_navigation",
  timeout_milliseconds = 1200,
  until_unknown = true,
})
local wait_for_second_ctrl = action.ActivateKeyTable({
  name = "bareide_second_ctrl", timeout_milliseconds = 400, until_unknown = true,
})
local activate_multicursor = action.ActivateKeyTable({
  name = "bareide_multicursor", timeout_milliseconds = 1200, one_shot = false, until_unknown = true,
})
local start_multicursor_shortcut = wezterm.action_callback(function(window, pane)
  if pane:pane_id() == wezterm.GLOBAL.bareide_editor_pane_id then
    window:perform_action(wait_for_second_ctrl, pane)
  end
end)

config.keys = {
  { key = "PageUp", mods = "CTRL", action = action.DisableDefaultAssignment },
  { key = "PageDown", mods = "CTRL", action = action.DisableDefaultAssignment },
  { key = "F12", mods = "ALT", action = wezterm.action_callback(toggle_terminal) },
  { key = "5", mods = "CTRL|SHIFT", action = split_right },
  { key = "%", mods = "CTRL|SHIFT", action = split_right },
  { key = "'", mods = "CTRL|SHIFT", action = split_below },
  { key = '"', mods = "CTRL|SHIFT", action = split_below },
  { key = "w", mods = "CTRL", action = wezterm.action_callback(function(window, pane)
    if pane:pane_id() == wezterm.GLOBAL.bareide_editor_pane_id then
      window:perform_action(send_ctrl_w, pane)
    else
      window:perform_action(activate_pane_navigation, pane)
    end
  end) },
}

config.key_tables = {
  bareide_pane_navigation = {
    { key = "w", mods = "CTRL", action = send_ctrl_w },
  },
  bareide_second_ctrl = {},
  bareide_multicursor = {},
}
for _, key in ipairs({ "phys:LeftControl", "phys:RightControl" }) do
  for _, mods in ipairs({ "NONE", "CTRL" }) do
    table.insert(config.keys, { key = key, mods = mods, action = start_multicursor_shortcut })
    table.insert(config.key_tables.bareide_second_ctrl, { key = key, mods = mods, action = activate_multicursor })
    table.insert(config.key_tables.bareide_pane_navigation, { key = key, mods = mods, action = activate_pane_navigation })
  end
end
for _, key in ipairs({ "UpArrow", "DownArrow" }) do
  table.insert(config.key_tables.bareide_multicursor, {
    key = key, mods = "CTRL", action = action.SendKey({ key = key, mods = "CTRL|SHIFT" }),
  })
end
for _, direction in ipairs({ "Left", "Down", "Up", "Right" }) do
  local key = direction .. "Arrow"
  table.insert(config.key_tables.bareide_pane_navigation, {
    key = key, mods = "NONE", action = action.ActivatePaneDirection(direction),
  })
  table.insert(config.keys, {
    key = key, mods = "CTRL|SHIFT", action = action.DisableDefaultAssignment,
  })
end

return config
