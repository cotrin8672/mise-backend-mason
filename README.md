# mise-backend-mason

Install development tools by [Mason registry](https://github.com/mason-org/mason-registry) name with a [mise Lua backend](https://mise.jdx.dev/backend-plugin-development.html) on Windows. Neovim and mason.nvim are not required to install tools.

## Usage

Tested on Windows x64 with mise 2026.12.6. Enable experimental backends if required by your mise version.

```powershell
mise plugins install vfox-backend:mason https://github.com/cotrin8672/mise-backend-mason.git
mise install mason:stylua
mise exec mason:stylua -- stylua --version
```

For a fully declarative setup, put both sections in `mise.toml`. A single `mise install` fetches the plugin and the tools. The plugin revision below pins the registry snapshot used in the Windows tests.

```toml
[plugins]
mason = "https://github.com/cotrin8672/mise-backend-mason.git#1eb1bb1a37571b4a39ad5b65ee5fed824a7e09b3"

[tools]
"mason:stylua" = "latest"
"mason:lua-language-server" = "latest"
"mason:typescript-language-server" = "latest"
```

Run `mise install`, then launch your editor inside the activated environment or with `mise exec -- nvim`. Configure the editor to find servers on PATH. This plugin does not configure LSP clients, Mason receipts, editor plugins or the global PATH. For Kotlin LSP it also exports `KOTLIN_LSP_DIR`.

## Scope

- The registry snapshot in `registry.lock.json` provides one version per package. `latest` selects that snapshot's version. Pin the plugin with a Git URL ending in `#<commit>` to keep an older snapshot. A plugin update can drop older versions. Pin prerelease tools like tsgo explicitly.
- Built-in Lua modules handle platform selection, registry caching, downloads, SHA-256 checks, extraction, files and launchers. Native executable directories can expose sibling binaries on PATH. Renamed tools and scripts use relative Windows `.cmd` launchers.
- Supported recipes include Windows GitHub assets, pinned generic downloads, npm packages with exact versions and Cargo crates. Unsupported templates, archives, builds and package sources fail explicitly. A registry entry alone does not guarantee installability.
- Provide Node and npm for npm recipes. The backend uses `npm install --ignore-scripts` including pinned extra packages. Transitive npm dependencies can change. Some tools require Java or Python at runtime. Provide Rust, Cargo and the native build toolchain for Cargo recipes. Cargo runs upstream build code.
- The MATLAB language server needs an explicit `build = "true"` to run npm ci and the package script from the verified source archive. The backend never executes registry shell snippets.
- Registry archives and indexes are pinned by SHA-256. Direct downloads require a digest in `artifacts.json` or a SHA-256 digest from the GitHub release API. The latter checks the current release, can be rate limited and does not pin it against replacement. The expired JDTLS snapshot URL is mapped to the Eclipse 1.64.0 milestone build in `artifacts.json`.

## Tests

Run the offline tests from the repository root.

```powershell
nvim --clean -i NONE -n --headless -l tests/recipes.lua
```

For integration testing use an isolated mise data, state, cache and config directory. Link the checkout with `mise plugins link mason <absolute-checkout-path>`. Copy [tests/windows.toml](tests/windows.toml) to an empty test project as `mise.toml`. This fixture downloads large archives and runs Cargo and npm builds. Run `mise install` there, then `mise exec -- nvim --clean -i NONE -n --headless -l <absolute-path-to-tests/windows.lua>` to check command resolution and initialize the TypeScript, JSON and Lua servers over stdio.
