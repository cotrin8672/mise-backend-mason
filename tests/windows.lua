-- Run in a clean Neovim process inside the environment from tests/windows.toml.
local commands = {
  "eslint_d", "markdownlint", "shellcheck", "alejandra", "bash-language-server", "vscode-css-language-server", "google-java-format",
  "vscode-html-language-server", "jdtls", "vscode-json-language-server", "intellij-server",
  "ktfmt", "ktlint", "lua-language-server", "marksman", "matlab-language-server", "prettier",
  "rust-analyzer", "shfmt", "stylua", "taplo", "texlab", "tsgo", "typescript-language-server",
}
for _, command in ipairs(commands) do
  local path = vim.fn.exepath(command):gsub("\\", "/")
  -- mise can shorten long install paths to data/i/<tool>-<id>.
  local dir = vim.fs.dirname(path)
  local marker = dir and vim.fs.find("mason-paths", { path = dir, upward = true, type = "file" })[1]
  assert(marker, command .. " resolves outside mise's Mason backend: " .. path)
end
assert(vim.env.KOTLIN_LSP_DIR and vim.fn.isdirectory(vim.env.KOTLIN_LSP_DIR) == 1)
print(("resolved %d commands"):format(#commands))

-- Check the actual stdio transport for both npm launchers and a native server.
for _, cmd in ipairs({
  {"typescript-language-server", "--stdio"},
  {"vscode-json-language-server", "--stdio"},
  {"lua-language-server"},
}) do
  local rpc = vim.lsp.rpc.start(cmd, {
    notification = function() end,
    server_request = function() return vim.NIL end,
    on_error = function(...) print(cmd[1], ...) end,
  })
  local done, initialized = false, false
  rpc.request("initialize", {
    processId = vim.fn.getpid(),
    rootUri = vim.uri_from_fname(vim.fn.getcwd()),
    capabilities = vim.empty_dict(),
  }, function(err, result)
    done = true
    initialized = not err and type(result) == "table" and result.capabilities ~= nil
    if err then print(vim.inspect(err)) end
  end)
  vim.wait(15000, function() return done end)
  if initialized then
    rpc.notify("initialized", vim.empty_dict())
    rpc.request("shutdown", nil, function() rpc.notify("exit") end)
    vim.wait(2000, function() return rpc.is_closing() end)
  end
  if not rpc.is_closing() then rpc.terminate() end
  assert(initialized, cmd[1] .. " failed to initialize")
  print(cmd[1], "initialized")
end
