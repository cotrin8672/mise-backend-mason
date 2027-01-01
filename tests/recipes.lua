-- Offline unit tests. Run from the repository root with nvim --clean -i NONE -l tests/recipes.lua
package.path = "lib/?.lua;" .. package.path
package.loaded.file = {join_path = vim.fs.joinpath}
package.loaded.json = vim.json
local registry = require("registry")
local recipe = require("recipe")
local win = recipe.targets({osType = "windows", archType = "amd64"})

local function rejects(fn, ...)
  local ok = pcall(fn, ...)
  assert(not ok, "unexpected acceptance of " .. vim.inspect({...}))
end

for _, name in ipairs({"../x", "C:/x", "foo/./bar", "foo.", "//server", "/x", "a\\b",
    "con.txt", "bin/LPT1", "folder/", "a//b", "x&y", "%PATH%", "a:b"}) do
  rejects(recipe.path, name)
end
assert(recipe.path("node_modules/@org/name/bin.js"))
rejects(registry.get, "NUL")
rejects(registry.parse, {source={id="pkg:github/test/tool@1.0.0#foo"}})
local npm = registry.parse({source={id="pkg:npm/%40scope%2Ffoo@1.0.0%2Bbuild"}})
assert(npm.id == "@scope/foo" and npm.version == "1.0.0+build")
local info = registry.parse({source={id="pkg:github/test/a@cli%2Fv2.3"}})
assert(info.version == "2.3" and info.tag == "cli/v2.3")
assert(recipe.render('{{ version | strip_prefix "v" }}', "v1.2.3") == "1.2.3")
rejects(recipe.render, "{{unknown}}", "v1")
assert(recipe.select({{file="x"}, {target="win",file="y"},
  {target={"linux_x64","win_x64"},file="z"}}, win).file == "z")
rejects(recipe.select, {{target="linux_x64", file="x"}}, win)

local function github(asset)
  local pkg = {source={id="pkg:github/test/app@v1.0",asset={file=asset}},
    bin={app="{{source.asset.file}}"}}
  return recipe.plan(registry.parse(pkg), win)
end
local p = github("a-{{version}}.ZIP:libexec/").downloads[1]
assert(p.asset == "a-v1.0.ZIP" and p.archive == "a-v1.0.zip" and p.into == "libexec")
assert(github("pkg.tgz").downloads[1].archive:match("%.tar%.gz$"))
assert(github("pkg.vsix").downloads[1].archive:match("%.zip$"))
assert(github("app-{{version}}.exe:app.exe").bins.app == "app.exe")
rejects(github, "unsafe.zip:../")
rejects(github, "pkg.exe.gz")
rejects(github, "pkg.tar.zst")
rejects(recipe.plan, registry.parse({source={id="pkg:github/test/foo@v1", build={run="echo test"}}}), win)
rejects(recipe.plan, registry.parse({source={id="pkg:unknown/test@1"}}), win)
local linux = recipe.targets({osType = "linux", archType = "amd64", envType = "gnu"})
local musl = recipe.targets({osType = "linux", archType = "amd64", envType = "musl"})
local mac = recipe.targets({osType = "darwin", archType = "arm64"})
local assets = {
  {target="unix", file="generic"},
  {target="linux_x64", file="static"},
  {target="linux_x64_gnu", file="glibc"},
  {target={"darwin_arm64", "darwin_x64"}, file="mac"},
}
assert(recipe.select(assets, linux).file == "glibc")
assert(recipe.select(assets, musl).file == "static")
assert(recipe.select(assets, mac).file == "mac")
rejects(recipe.select, assets, win)
local gz = registry.parse({source={id="pkg:github/test/app@v1.0", asset={file="app.gz"}}, bin={app="app"}})
local result = recipe.plan(gz, linux).downloads[1]
assert(result.gzip and result.name == "app")
print("recipe tests passed")
