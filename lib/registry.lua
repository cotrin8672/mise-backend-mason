local file = require("file")
local json = require("json")
local join = file.join_path
local M = {}

local latest = "https://github.com/mason-org/mason-registry/releases/latest/download/"

-- Let mise control the lifetime of version listings. Cache only immutable content.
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

local function index(name)
  local dir = assert(RUNTIME.cacheDirPath, "mise plugin cache unavailable")
  local digest = require("checksum").digest
  -- A release can change between the checksums and archive requests.
  for attempt = 1, 2 do
    local index_sha, zip_sha = checksums()
    local db = join(dir, index_sha .. ".json")
    if file.exists(db) and digest(db, "sha256") == index_sha then
      return json.decode(file.read(db))
    end
    local tmp = join(dir, ("staging-%s-%d-%d"):format(name, math.random(1, 999999999), math.random(1, 999999999)))
    assert(not file.exists(tmp), "Registry staging collision")
    file.mkdir(tmp)
    local ok, result = pcall(function()
      local zip = join(tmp, "registry.zip")
      require("http").download_file({url = latest .. "registry.json.zip"}, zip)
      if digest(zip, "sha256") ~= zip_sha then return nil end
      require("archiver").decompress(zip, tmp)
      local src = join(tmp, "registry.json")
      assert(digest(src, "sha256") == index_sha, "Mason index checksum mismatch")
      local data = json.decode(file.read(src))
      -- Another concurrent install may have published the same verified index.
      local moved, err = pcall(file.move, src, db)
      if not moved and (not file.exists(db) or digest(db, "sha256") ~= index_sha) then error(err) end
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

function M.get(name)
  assert(name:match("^[%w][%w_+.-]*$") and not name:match("%.$"), "Invalid Mason package name")
  require("recipe").path(name)
  for _, pkg in ipairs(index(name)) do
    if pkg.name == name then return M.parse(pkg) end
  end
  error("Unknown Mason package: " .. name .. " (use the registry package name, not the binary name)")
end

return M
