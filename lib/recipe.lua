-- Interpret data, never evaluate template expressions or registry shell snippets.
local M = {}

-- Match Mason's target names, including platform fallbacks and Linux libc.
function M.targets(runtime)
  local os = ({windows = "win", darwin = "darwin", linux = "linux"})[runtime.osType]
  local arch = ({amd64 = "x64", x86_64 = "x64", arm64 = "arm64", aarch64 = "arm64",
    x86 = "x86", ["386"] = "x86", arm = "arm", armv7 = "armv7", riscv64 = "riscv64"})[runtime.archType]
  assert(os and arch, "Unsupported platform: " .. runtime.osType .. "/" .. runtime.archType)
  local target = os .. "_" .. arch
  local ranks = {["*"] = 1, [os] = 3, [target] = 4}
  if os ~= "win" then ranks.unix = 2 end
  if os == "linux" and runtime.envType then
    target = target .. "_" .. runtime.envType
    ranks[target] = 5
  end
  return {name = target, ranks = ranks, windows = os == "win"}
end

function M.select(spec, platform)
  assert(type(spec) == "table", "Missing asset or download")
  if spec.file or spec.files then spec = {spec} end
  local winner, rank = nil, 0
  for _, item in ipairs(spec) do
    local targets = item.target or "*"
    if type(targets) == "string" then targets = {targets} end
    for _, target in ipairs(targets) do
      local score = platform.ranks[target] or 0
      if score > rank then winner, rank = item, score end
    end
  end
  return assert(winner, "No Mason download for " .. platform.name)
end

function M.render(text, tag, fields)
  assert(type(text) == "string", "Missing template value")
  local result = text:gsub("{{%s*(.-)%s*}}", function(key)
    if key == "version" then return tag end
    local prefix = key:match('^version%s*|%s*strip_prefix%s+"([^"]+)"$')
    if prefix then return tag:sub(1, #prefix) == prefix and tag:sub(#prefix+1) or tag end
    return assert(fields and fields[key], "Unsupported Mason template: " .. key)
  end)
  assert(not result:find("[{}]"), "Unresolved Mason template: " .. result)
  return result
end

function M.path(s)
  assert(s:match("^[%w_+.@-][%w_+.@/-]*$") and not s:find("//") and not s:match("/$"), "Unsafe path: " .. s)
  for part in s:gmatch("[^/]+") do
    local stem = part:upper():match("^[^.]+") or ""
    assert(not (part:match("%.$") or stem == "CON" or stem == "PRN" or stem == "AUX"
      or stem == "NUL" or stem:match("^LPT%d$") or stem:match("^COM%d$")), "Invalid Windows path: " .. s)
  end
  return s
end

function M.plan(info, platform)
  local plan = {downloads = {}, bins = {}}
  local tag, source = info.tag, info.pkg.source
  local fields = {}
  if info.kind == "generic" then
    local item = M.select(source.download, platform)
    for filename, url in pairs(item.files) do
      table.insert(plan.downloads, {name = M.path(filename), url = M.render(url, tag)})
    end
    if item.bin then
      -- One Kotlin Linux ARM64 recipe contains an extra opening brace.
      local bin = item.bin
      if info.pkg.name == "kotlin-lsp" then bin = bin:gsub("{{{", "{{") end
      fields["source.download.bin"] = M.render(bin, tag)
    end
  elseif info.kind == "github" and source.build then
    -- Only this audited npm workflow is supported. Do not execute source.build.run.
    local run = source.build.run
    assert(not source.build.target and type(run) == "string" and run:match("^npm install%s+npm run package%s*$")
      and tag:match("^%x+$") and #tag == 40, "Unsupported source build")
    plan.build = true
    plan.downloads[1] = {name = "source.zip", strip = 1,
      url = "https://codeload.github.com/" .. info.id .. "/zip/" .. tag}
  elseif info.kind == "github" then
    local item = M.select(source.asset, platform)
    local asset = M.render(item.file, tag)
    local remote, name = asset:match("^([^:]+):(.+)$")
    local into
    if name and name:sub(-1) == "/" then
      into = M.path(name:sub(1,-2))
      name = remote
    end
    name, remote = M.path(name or asset), M.path(remote or asset)
    fields["source.asset.file"] = name
    if item.bin then fields["source.asset.bin"] = M.render(item.bin, tag, fields) end
    plan.downloads[1] = {name = name, asset = remote, into = into,
      url = "https://github.com/" .. info.id .. "/releases/download/" .. tag .. "/" .. remote}
  elseif info.kind ~= "npm" and info.kind ~= "cargo" then
    error("Unsupported package type: " .. info.kind)
  end
  for _, entry in ipairs(plan.downloads) do
    local src = (entry.asset or entry.name):lower()
    if src:match("%.zip$") or src:match("%.tar%.[gx]z$") or src:match("%.tar%.bz2$") then
      entry.archive = src
    elseif src:match("%.vsix$") or src:match("%.tgz$") then
      entry.archive = src .. (src:match("%.tgz$") and ".tar.gz" or ".zip")
    elseif src:match("%.gz$") and not platform.windows and not entry.into then
      entry.gzip = true
      entry.name = M.path(entry.name:gsub("%.[Gg][Zz]$", ""))
    elseif entry.into or src:match("%.tar$") or src:match("%.zst$") or src:match("%.gz$") or src:match("%.xz$") or src:match("%.7z$") or src:match("%.bz2$") then
      error("Unsupported archive: " .. src)
    end
  end
  for alias, spec in pairs(info.pkg.bin or {}) do
    assert(not M.path(alias):find("/"), "Invalid command name")
    plan.bins[alias] = M.render(spec, tag, fields)
  end
  assert(next(plan.bins), "Registry package has no commands")
  return plan
end

return M
