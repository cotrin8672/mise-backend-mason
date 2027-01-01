local file = require("file")
local join = file.join_path
local safe = require("recipe").path
local M = {}

local function write(path, content)
  local out = assert(io.open(path, "wb"))
  assert(out:write(content))
  assert(out:close())
end

-- Keep the payload intact. Native tools like LuaLS need their sibling files.
function M.create(root, bins)
  local bin = join(root, "bin")
  file.mkdir(bin)
  local prefixes = {node = "node ", python = "python ", ["java-jar"] = "java -jar ", exe = "", npm = "", cargo = ""}
  local paths = {}
  for name, spec in pairs(bins) do
    local kind, target = spec:match("^([%w-]+):(.+)$")
    kind, target = kind or "exe", target or spec
    assert(prefixes[kind], "Unsupported Mason launcher: " .. kind)
    if kind == "npm" then target = "node_modules/.bin/" .. target .. ".cmd" end
    if kind == "cargo" then target = "bin/" .. target .. ".exe" end
    local path = "payload/" .. safe(target)
    local dest = join(root, path)
    local stat = file.stat(dest)
    assert(stat and stat.is_file, "Missing executable: " .. dest)
    if (kind == "exe" or kind == "cargo") and target:match("([^/]+)$"):lower() == name:lower() .. ".exe" then
      paths[path:match("^(.+)/")] = true
    else
      local command = prefixes[kind] .. '"%~dp0..\\' .. path:gsub("/", "\\") .. '" %*'
      write(join(bin, name .. ".cmd"), "@echo off\r\n" .. command .. "\r\n")
    end
  end
  local dirs = {"bin"}
  for dir in pairs(paths) do dirs[#dirs+1] = dir end
  table.sort(dirs)
  write(join(root, "mason-paths"), table.concat(dirs, "\n"))
end

return M
