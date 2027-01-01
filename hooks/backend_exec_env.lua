function PLUGIN:BackendExecEnv(ctx)
  local file = require("file")
  local join = file.join_path
  local vars = {}
  local paths = join(ctx.install_path, "mason-paths")
  for dir in (file.exists(paths) and file.read(paths) or "bin"):gmatch("[^\r\n]+") do
    table.insert(vars, {key = "PATH", value = join(ctx.install_path, dir)})
  end
  if ctx.tool == "kotlin-lsp" then
    table.insert(vars, {key = "KOTLIN_LSP_DIR", value = join(ctx.install_path, "payload")})
  end
  return {env_vars = vars}
end
