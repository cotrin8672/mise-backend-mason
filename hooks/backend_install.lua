function PLUGIN:BackendInstall(ctx)
  local recipe = require("recipe")
  local info = require("registry").get(ctx.tool, ctx.version)
  assert(ctx.version == info.version, "Mason currently publishes " .. info.version .. ", requested " .. ctx.version
    .. ". Refresh the tool version with mise cache clear mason:" .. ctx.tool .. " and retry.")
  local plan = recipe.plan(info, recipe.targets(RUNTIME))
  require("install").install(info, plan, ctx)
  return {}
end
