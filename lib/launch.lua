local file = require("file")
local join = file.join_path
local safe = require("recipe").path
local M = {}

local function write(path, content)
  local out = assert(io.open(path, "wb"))
  assert(out:write(content))
  assert(out:close())
end

-- mise exposes Unix mode bits through file.stat, but has no chmod function.
local function executable(root, path, mode)
  if not mode or math.floor(tonumber(mode, 8) / 64) % 2 == 0 then
    require("cmd").exec("chmod u+x ./" .. safe(path), {cwd = root})
  end
end

local function unix(root, name, kind, path, stat)
  local bin = "bin/" .. name
  local prefix = {node = "node ", python = "python3 ", ["java-jar"] = "java -jar ", exec = ""}
  if kind == "exe" or kind == "exec" or kind == "cargo" then
    assert(stat.is_file, "Expected a regular executable: " .. path)
    executable(root, path, stat.mode)
  end
  if prefix[kind] then
    write(join(root, bin), '#!/bin/sh\nexec ' .. prefix[kind] .. '"${0%/*}/../' .. path .. '" "$@"\n')
    executable(root, bin)
  else
    -- Relative links survive mise publishing the install from its staging area.
    file.symlink("../" .. path, join(root, bin))
  end
end

function M.create(root, bins)
  local bin = join(root, "bin")
  file.mkdir(bin)
  local windows = RUNTIME.osType == "windows"
  local prefixes = {node = "node ", python = "python ", ["java-jar"] = "java -jar ",
    exe = "", exec = "", npm = "", cargo = ""}
  local paths = {}
  for name, spec in pairs(bins) do
    local kind, target = spec:match("^([%w-]+):(.+)$")
    kind, target = kind or "exe", target or spec
    assert(prefixes[kind], "Unsupported Mason launcher: " .. kind)
    if kind == "npm" then target = "node_modules/.bin/" .. target .. (windows and ".cmd" or "") end
    if kind == "cargo" then target = "bin/" .. target .. (windows and ".exe" or "") end
    local path = "payload/" .. safe(target)
    local dest = join(root, path)
    local stat = file.stat(dest)
    assert(stat and (stat.is_file or (kind == "npm" and stat.is_symlink)), "Missing executable: " .. dest)
    if not windows then
      unix(root, name, kind, path, stat)
    elseif (kind == "exe" or kind == "cargo") and target:match("([^/]+)$"):lower() == name:lower() .. ".exe" then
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
