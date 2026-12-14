local api = vim.api
local uv = vim.uv

local function save_session(directory, path)
  -- Forced or abnormal exits must leave the last clean session available.
  if vim.v.dying ~= 0 or vim.v.exiting ~= 0 then
    return
  end
  if vim.iter(api.nvim_list_bufs()):any(function(buffer) return vim.bo[buffer].modified end) then
    return
  end

  local temporary = path .. "." .. uv.os_getpid()
  local options = vim.o.sessionoptions
  local ok, err = pcall(function()
    vim.fn.mkdir(directory, "p", tonumber("700", 8))
    -- Save the editor layout without terminals, scratch windows or user options.
    vim.o.sessionoptions = "buffers,folds,tabpages,winsize"
    vim.cmd.mksession({ args = { temporary } })
    assert(uv.fs_rename(temporary, path))
  end)
  vim.o.sessionoptions = options
  if not ok then
    uv.fs_unlink(temporary)
    vim.notify("Could not save project session: " .. tostring(err), vim.log.levels.WARN)
  end
end

return function(project)
  local directory = vim.fn.stdpath("state") .. "/bareide/sessions"
  local path = directory .. "/" .. vim.fn.sha256(project) .. ".vim"
  local restored = vim.fn.filereadable(path) == 1
  if restored then
    local ok, err = pcall(vim.cmd.source, { args = { path } })
    if not ok then
      vim.notify("Could not restore project session: " .. tostring(err), vim.log.levels.WARN)
      return
    end
  end

  api.nvim_create_autocmd("VimLeavePre", {
    group = api.nvim_create_augroup("BareIDEProjectSession", { clear = true }),
    desc = "Save the project layout on a clean exit",
    callback = function()
      save_session(directory, path)
    end,
  })
  return restored
end
