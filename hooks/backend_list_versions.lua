function PLUGIN:BackendListVersions(ctx)
  return { versions = { require("registry").get(ctx.tool).version } }
end
