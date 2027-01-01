local file = require("file")
local json = require("json")
local join = file.join_path
local M = {}

-- Publish a complete, immutable index. Parallel hooks can race on the first fetch.
local function index(name)
  local lock = json.decode(file.read(join(RUNTIME.pluginDirPath, "registry.lock.json")))
  local dir = assert(RUNTIME.cacheDirPath, "mise plugin cache unavailable")
  local db = join(dir, lock.index_sha256 .. ".json")
  local digest = require("checksum").digest
  if not file.exists(db) or digest(db, "sha256") ~= lock.index_sha256 then
    local tmp = join(dir, ("staging-%s-%d-%d"):format(name, math.random(1, 999999999), math.random(1, 999999999)))
    assert(not file.exists(tmp), "Registry staging collision")
    file.mkdir(tmp)
    local zip = join(tmp, "registry.zip")
    local url = "https://github.com/mason-org/mason-registry/releases/download/" .. lock.release .. "/registry.json.zip"
    require("http").download_file({url = url}, zip)
    assert(digest(zip, "sha256") == lock.sha256, "Mason registry checksum mismatch")
    require("archiver").decompress(zip, tmp)
    local src = join(tmp, "registry.json")
    assert(digest(src, "sha256") == lock.index_sha256, "Mason index checksum mismatch")
    local ok, err = pcall(file.move, src, db)
    if not ok and (not file.exists(db) or digest(db, "sha256") ~= lock.index_sha256) then error(err) end
    file.remove(tmp, {recursive = true})
  end
  return json.decode(file.read(db))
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
