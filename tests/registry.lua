-- Simulate upstream releases through the real BackendListVersions hook.
package.path = "lib/?.lua;" .. package.path
local release, downloads, corrupt = 1, 0, false
local fs = {}
local modified = os.time()
io.open = function(path)
  return { write = function(_, value) fs[path] = value return true end, close = function() return true end }
end
local function hash(n) return ("%064x"):format(n) end
local function join(a, b) return a .. "/" .. b end
local latest = "https://github.com/mason-org/mason-registry/releases/latest/download/"

package.loaded.file = {
  join_path = join, exists = function(p) return fs[p] ~= nil end,
  stat = function(p) if fs[p] then return {is_file=true, modified=modified} end end,
  list = function() return vim.tbl_keys(fs) end,
  read = function(p) return assert(fs[p]) end,
  move = function(a, b) fs[b], fs[a] = fs[a], nil end,
  mkdir = function(p) fs[p] = true end,
  remove = function(p)
    for k in pairs(fs) do if k:sub(1,#p) == p then fs[k] = nil end end
  end,
}
package.loaded.json = vim.json
package.loaded.http = {
  get = function(req)
    assert(req.url == latest .. "checksums.txt")
    return { status_code = 200, body = hash(release) .. "  registry.json\n"
      .. hash(100 + release) .. "  registry.json.zip\n" }
  end,
  download_file = function(req, dest)
    assert(req.url == latest .. "registry.json.zip")
    downloads = downloads + 1
    fs[dest] = corrupt and 999 or release
  end,
}
package.loaded.checksum = {
  digest = function(path)
    if path:match("%.zip$") then return hash(100 + fs[path]) end
    return hash(tonumber(fs[path]:match("@(%d+)")))
  end,
}
package.loaded.archiver = {
  decompress = function(zip, tmp)
    fs[join(tmp, "registry.json")] = vim.json.encode({{name = "demo", source = {id = "pkg:npm/demo@" .. fs[zip] .. ".0.0"}}})
  end,
}
RUNTIME = {cacheDirPath = "cache"}
PLUGIN = {}
dofile("hooks/backend_list_versions.lua")
local function list() return PLUGIN:BackendListVersions({tool="demo"}).versions[1] end
assert(list() == "1.0.0")
assert(list() == "1.0.0" and downloads == 1)
release = 2
assert(list() == "1.0.0" and downloads == 1)
modified = os.time() - 301
assert(list() == "2.0.0" and downloads == 2)
assert(require("registry").get("demo", "1.0.0").version == "1.0.0")
release, corrupt = 3, true
assert(not pcall(list), "must not install corrupt or stale metadata")
corrupt = false
assert(list() == "3.0.0")
local ok, err = pcall(require("registry").get, "demo", "99.0.0")
assert(not ok and tostring(err):find("requested 99.0.0", 1, true))
print("registry update and verification tests passed")
