local api = vim.api

-- Refresh the explorer after external writes while respecting explicit Neo-tree settings.
require("neo-tree.defaults").filesystem.use_libuv_file_watcher = true

local delete_menu = [[PopUp.Delete\ File]]
local delete_action = "<Cmd>BareIDEDeleteTreeFile<CR>"
local target

local function filesystem_state(window)
  local buffer = api.nvim_win_get_buf(window)
  if vim.b[buffer].neo_tree_source == "filesystem" then
    return require("neo-tree.sources.manager").get_state_for_window(window)
  end
end

api.nvim_create_autocmd("MenuPopup", {
  group = api.nvim_create_augroup("BareIDEExplorerMenu", { clear = true }),
  pattern = "n",
  callback = function()
    target = nil
    local action = vim.fn.menu_info(delete_menu, "n").rhs
    if action == delete_action then
      vim.cmd.nunmenu(delete_menu)
    elseif action then
      return
    end

    local mouse = vim.fn.getmousepos()
    if mouse.winid == 0 or mouse.line == 0 or not api.nvim_win_is_valid(mouse.winid) then
      return
    end
    local state = filesystem_state(mouse.winid)
    local node = state and state.tree and state.tree:get_node(mouse.line)
    if node and node.type == "file" then
      target = { window = mouse.winid, id = node:get_id() }
      vim.cmd.nnoremenu("500.10 " .. delete_menu .. " " .. delete_action)
    end
  end,
})

api.nvim_create_user_command("BareIDEDeleteTreeFile", function()
  local selection = target
  target = nil
  if not selection or not api.nvim_win_is_valid(selection.window) then
    return
  end
  local state = filesystem_state(selection.window)
  if not state or not state.tree then
    return
  end
  local node, line = state.tree:get_node(selection.id)
  if not node or node.type ~= "file" or not line then
    return
  end
  local buffer = vim.fn.bufnr(node.path)
  if buffer > 0 and vim.bo[buffer].modified then
    vim.notify("Save the file before deleting it.", vim.log.levels.WARN)
    return
  end
  api.nvim_set_current_win(selection.window)
  api.nvim_win_set_cursor(selection.window, { line, 0 })
  require("neo-tree.sources.filesystem.commands").delete(state)
end, {})
