local file = require("file")
local http = require("http")
local json = require("json")
local join = file.join_path
local M = {}

local function github_digest(info, asset)
  local url = "https://api.github.com/repos/" .. info.id .. "/releases/tags/" .. info.tag:gsub("/", "%%2F")
  local response = http.get({url = url, headers = {["User-Agent"] = "mise-backend-mason"}})
  assert(response.status_code == 200, "GitHub returned HTTP " .. response.status_code .. " for " .. url)
  for _, item in ipairs(json.decode(response.body).assets) do
    if item.name == asset and type(item.digest) == "string" then
      return item.digest:match("^sha256:(%x+)$")
    end
  end
end

local function download(info, entry, ctx, payload, lock)
  local url = lock.redirects[entry.url] or entry.url
  assert(url:match("^https://"), "Only HTTPS downloads are supported")
  local digest = lock.hashes[url]
  if not digest and entry.asset then digest = github_digest(info, entry.asset) end
  if not digest then
    local response = http.try_get({url = url .. ".sha256"})
    if response and response.status_code == 200 then
      digest = (response.body .. " "):match("^%s*(%x+)%s")
    end
  end
  assert(digest and digest:match("^%x+$") and #digest == 64, "No trusted SHA-256 for " .. url)
  local archive = entry.archive
  local dest = archive and join(ctx.download_path, archive) or join(payload, entry.name)
  if archive or entry.name:find("/") then file.mkdir(dest:match("^(.+)[/\\]")) end
  if entry.gzip then dest = dest .. ".gz" end
  http.download_file({url = url}, dest)
  assert(require("checksum").digest(dest, "sha256") == digest:lower(), "SHA-256 mismatch: " .. url)
  if entry.gzip then
    -- mise archiver handles tar.gz, not a standalone gzip stream.
    require("cmd").exec("gzip -d ./" .. entry.name .. ".gz", {cwd = payload})
  elseif archive then
    local dir = entry.into and join(payload, entry.into) or payload
    file.mkdir(dir)
    require("archiver").decompress(dest, dir)
  end
end

local function npm_arg(s)
  local name, version = s:match("^(.+)@([%w][%w.+-]*)$")
  assert(version and (version:match("^%d+%.%d+%.%d+$") or version:match("^%d+%.%d+%.%d+[-+][%w.-]+$")),
    "Expected exact npm version: " .. s)
  assert(name and (name:match("^[%w_][%w_.-]*$") or name:match("^@[%w_][%w_.-]*/[%w_][%w_.-]*$")),
    "Expected a pinned npm package: " .. s)
  return name .. "@" .. version
end

local function run(command, dir)
  require("cmd").exec(command, {cwd = dir, timeout = 1200})
end

function M.install(info, plan, ctx)
  local payload = join(ctx.install_path, "payload")
  file.mkdir(payload)
  if info.kind == "npm" then
    local args = {npm_arg(info.id .. "@" .. info.tag)}
    for _, dep in ipairs(info.pkg.source.extra_packages or {}) do
      table.insert(args, npm_arg(dep))
    end
    run("npm install --prefix . --ignore-scripts --no-audit --no-fund --no-save -- " .. table.concat(args, " "), payload)
  elseif info.kind == "cargo" then
    assert(info.id:match("^[%w_][%w_-]*$") and info.tag:match("^[%w][%w.+-]*$"), "Unsupported crate")
    local args = "--version =" .. info.tag
    if info.query == "" then
      assert(info.tag:match("^%d+%.%d+%.%d+[%w.+-]*$"), "Expected exact Cargo version")
    else
      local repo = info.query:match("^%?repository_url=(https://github%.com/[%w_.-]+/[%w_.-]+)$")
      assert(repo, "Unsupported Cargo repository")
      args = "--git " .. repo .. " --tag " .. info.tag
    end
    run("cargo install --locked --root . " .. args .. " " .. info.id, payload)
  elseif plan.build then
    assert(ctx.options and tostring(ctx.options.build) == "true", "Source build requires build=true")
    -- A codeload ZIP has no published digest. Check out the full commit ID
    -- from the verified registry instead of maintaining a second version list.
    run("git init --quiet", payload)
    run("git fetch --quiet --no-tags --depth=1 https://github.com/" .. info.id .. ".git " .. info.tag, payload)
    run("git checkout --quiet --detach " .. info.tag, payload)
    file.remove(join(payload, ".git"), {recursive = true})
    run("npm ci --ignore-scripts --no-audit --no-fund", payload)
    run("npm run package", payload)
  else
    local lock = json.decode(file.read(join(RUNTIME.pluginDirPath, "artifacts.json")))
    for _, entry in ipairs(plan.downloads) do download(info, entry, ctx, payload, lock) end
  end
  require("launch").create(ctx.install_path, plan.bins)
end

return M
