-- Run in a clean Neovim process inside the environment from tests/windows.toml.
local commands = {
  "alejandra", "bash-language-server", "vscode-css-language-server", "google-java-format",
  "vscode-html-language-server", "jdtls", "vscode-json-language-server", "intellij-server",
  "ktfmt", "ktlint", "lua-language-server", "marksman", "matlab-language-server", "prettier",
  "rust-analyzer", "shfmt", "stylua", "taplo", "texlab", "tsgo", "typescript-language-server",
}
for _, command in ipairs(commands) do
  local path = vim.fn.exepath(command):gsub("\\", "/")
  assert(path:find("/mason%-"), command .. " resolves outside mise's Mason backend: " .. path)
end
assert(vim.env.KOTLIN_LSP_DIR and vim.fn.isdirectory(vim.env.KOTLIN_LSP_DIR) == 1)
print(("resolved %d commands"):format(#commands))
