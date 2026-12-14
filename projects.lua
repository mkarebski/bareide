local uv = vim.uv
local directory = vim.fn.stdpath("state") .. "/bareide/projects"
local projects = {}

function projects.record(path)
  -- Separate records let multiple project windows update the history concurrently.
  local ok, err = pcall(function()
    vim.fn.mkdir(directory, "p", tonumber("700", 8))
    local record = directory .. "/" .. vim.fn.sha256(path)
    local temporary = record .. "." .. uv.os_getpid()
    local file = assert(io.open(temporary, "wb"))
    local written, write_err = file:write(path)
    local closed, close_err = file:close()
    if not written or not closed then
      uv.fs_unlink(temporary)
      error(write_err or close_err)
    end
    local renamed, rename_err = uv.fs_rename(temporary, record)
    if not renamed then
      uv.fs_unlink(temporary)
      error(rename_err)
    end
  end)
  if not ok then
    vim.notify("Could not save recent project: " .. tostring(err), vim.log.levels.WARN)
  end
end

function projects.recent()
  local entries = {}
  local scan = uv.fs_scandir(directory)
  if not scan then
    return entries
  end
  while true do
    local name, kind = uv.fs_scandir_next(scan)
    if not name then
      break
    end
    if kind == "file" and #name == 64 and name:match("^%x+$") then
      local record = directory .. "/" .. name
      local stat = uv.fs_stat(record)
      local file = io.open(record, "rb")
      if file then
        local path = file:read("*a")
        file:close()
        if stat and path and vim.fn.isdirectory(path) == 1 then
          entries[#entries + 1] = { path = path, time = stat.mtime }
        end
      end
    end
  end
  table.sort(entries, function(a, b)
    if a.time.sec ~= b.time.sec then
      return a.time.sec > b.time.sec
    end
    if a.time.nsec ~= b.time.nsec then
      return a.time.nsec > b.time.nsec
    end
    return a.path < b.path
  end)
  local paths = {}
  for index = 1, math.min(10, #entries) do
    paths[index] = entries[index].path
  end
  return paths
end

return projects
