function PLUGIN:BackendInstall(ctx)
  local recipe = require("recipe")
  local info = require("registry").get(ctx.tool, ctx.version)
  local plan = recipe.plan(info, recipe.targets(RUNTIME))
  require("install").install(info, plan, ctx)
  return {}
end
