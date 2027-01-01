local file = require("file")
local json = require("json")
local join = file.join_path
local M = {}

local latest = "https://github.com/mason-org/mason-registry/releases/latest/download/"

-- A release publishes both hashes in one file.
local function checksums()
  local response = require("http").get({url = latest .. "checksums.txt"})
  assert(response.status_code == 200, "Mason registry checksums unavailable: " .. response.status_code)
  local sums = {}
  for line in response.body:gmatch("[^\r\n]+") do
    local hash, name = line:match("^(%x+)%s+%*?(%S+)%s*$")
    if hash and #hash == 64 then sums[name] = hash:lower() end
  end
  return assert(sums["registry.json"], "Missing registry checksum"),
    assert(sums["registry.json.zip"], "Missing archive checksum")
end

local function cached(dir, sha)
  if not sha or #sha ~= 64 or not sha:match("^%x+$") then return end
  local db = join(dir, sha .. ".json")
  if file.exists(db) and require("checksum").digest(db, "sha256") == sha then
    return json.decode(file.read(db))
  end
end

-- Lua states in separate mise processes can start with identical random
-- sequences. Use the OS-generated name but keep moves on the cache volume.
local function staging(dir, name)
  local path = os.tmpname()
  if RUNTIME.osType ~= "windows" then os.remove(path) end
  local suffix = assert(path:match("[^/\\]+$"))
  local tmp = join(dir, "staging-" .. name .. "-" .. suffix)
  assert(not file.exists(tmp), "Registry staging collision")
  file.mkdir(tmp)
  return tmp
end

local function refresh(dir, name)
  local digest = require("checksum").digest
  -- Recheck the manifest if a release changes between the two requests.
  for attempt = 1, 2 do
    local index_sha, zip_sha = checksums()
    local tmp = staging(dir, name)
    local ok, result = pcall(function()
      local data = cached(dir, index_sha)
      if not data then
        local zip = join(tmp, "registry.zip")
        require("http").download_file({url = latest .. "registry.json.zip"}, zip)
        if digest(zip, "sha256") ~= zip_sha then return nil end
        require("archiver").decompress(zip, tmp)
        local src = join(tmp, "registry.json")
        assert(digest(src, "sha256") == index_sha, "Mason index checksum mismatch")
        data = json.decode(file.read(src))
        local moved, err = pcall(file.move, src, join(dir, index_sha .. ".json"))
        if not moved and not cached(dir, index_sha) then error(err) end
      end
      -- Publish the pointer last. Readers only see complete, verified indexes.
      local pointer = join(tmp, "current")
      local out = assert(io.open(pointer, "wb"))
      assert(out:write(index_sha))
      assert(out:close())
      file.move(pointer, join(dir, "current"))
      return data
    end)
    file.remove(tmp, {recursive = true})
    if not ok then error(result) end
    if result then return result end
  end
  error("Mason registry archive does not match the published checksums")
end

function M.parse(pkg)
  local purl = pkg.source.id
  assert(not purl:find("#"), "Unsupported package subpath: " .. purl)
  local base, query = purl:match("^([^?]+)(.*)$")
  local kind, id, tag = base:match("^pkg:([^/]+)/(.+)@([^@]+)$")
  assert(kind, "Invalid Mason package URL: " .. pkg.source.id)
  local function decode(s)
    return (s:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
  end
  id, tag = decode(id), decode(tag)
  if kind == "github" then
    assert(id:match("^[%w_-][%w_.-]*/[%w_-][%w_.-]*$"), "Invalid GitHub project")
  end
  require("recipe").path(tag)
  local version = tag:match("/v?([%d][^/]+)$") or tag:gsub("^v(%d)", "%1")
  assert(version:match("^[%w][%w._+-]*$"), "Unsupported version: " .. tag)
  return {kind = kind, id = id, tag = tag, version = version, query = query, pkg = pkg}
end

local function lookup(index, name)
  for _, pkg in ipairs(index or {}) do
    if pkg.name == name then return M.parse(pkg) end
  end
end

function M.get(name, version)
  assert(name:match("^[%w][%w_+.-]*$") and not name:match("%.$"), "Invalid Mason package name")
  require("recipe").path(name)
  local dir = assert(RUNTIME.cacheDirPath, "mise plugin cache unavailable")
  local pointer = join(dir, "current")
  local stat = file.stat(pointer)
  local info
  if stat and stat.is_file then
    local sha = file.read(pointer)
    -- Avoid one network request per tool during bulk installs.
    local age = os.time() - (stat.modified or 0)
    if version or (age >= 0 and age < 300) then info = lookup(cached(dir, sha), name) end
    if info and (not version or version == info.version) then return info end
  end
  if version then
    -- mise may have resolved a version before the registry advanced.
    for _, path in ipairs(file.list(dir)) do
      local previous = lookup(cached(dir, path:match("(%x+)%.json$")), name)
      if previous and previous.version == version then return previous end
    end
  end
  info = lookup(refresh(dir, name), name)
  assert(info, "Unknown Mason package: " .. name .. " (use the registry package name, not the binary name)")
  if version and version ~= info.version then
    error("Mason currently publishes " .. info.version .. ", requested " .. version
      .. ". Check the configured version or run mise cache clear mason:" .. name .. " and retry.")
  end
  return info
end

return M
