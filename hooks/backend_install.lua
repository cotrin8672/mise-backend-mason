function PLUGIN:BackendInstall(ctx)
  assert(RUNTIME.osType == "windows", "This backend currently targets Windows")
  local arch = ({amd64 = "x64", arm64 = "arm64", x86 = "x86"})[RUNTIME.archType]
  local info = require("registry").get(ctx.tool)
  assert(ctx.version == info.version, "Registry snapshot provides " .. info.version .. ", requested " .. ctx.version
    .. ". Pin the plugin revision that contains the requested version.")
  local plan = require("recipe").plan(info, assert(arch, "Unsupported architecture"))
  require("install").install(info, plan, ctx)
  return {}
end
