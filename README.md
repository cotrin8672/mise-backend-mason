# mise-backend-mason

Install LSP servers, formatters and linters by [Mason registry](https://github.com/mason-org/mason-registry) name on Linux, macOS and Windows. The [mise Lua backend](https://mise.jdx.dev/backend-plugin-development.html) works independently of Neovim.

## Usage

Put both sections in `mise.toml`. A single `mise install` fetches the plugin and the tools.

```toml
[plugins]
mason = "https://github.com/cotrin8672/mise-backend-mason.git"

[tools]
"mason:stylua" = "latest"
"mason:lua-language-server" = "latest"
"mason:typescript-language-server" = "latest"
"mason:tsgo" = { version = "latest", prerelease = true }
```

Run `mise exec -- stylua --version` or start the editor from a mise-activated shell. Configure the editor to find servers on PATH. Activation also sets `KOTLIN_LSP_DIR` for Kotlin LSP. The plugin leaves editor configuration, mason.nvim receipts and the global PATH alone.

## How updates work

- `latest` follows the current Mason recipe. Each version lookup after the shared five-minute cache expires checks the [latest registry checksums](https://github.com/mason-org/mason-registry/releases/latest/download/checksums.txt). Both the archive and its JSON must match. A changed digest causes a new download. No plugin release or scheduled job is needed.
- mise also caches remote versions. Run `mise upgrade` to update installed tools. For a forced refresh after an upstream change, clear the mise cache with `mise cache clear` before upgrading. `mise plugins update mason` updates the backend code.
- Mason normally advertises one current version per package. The backend can reuse a previously resolved version while its verified index is still cached. Fresh machines cannot reconstruct arbitrary old versions. Pinning the plugin revision only selects plugin code.
- Upstream prereleases such as tsgo need `prerelease = true` on that tool. The registry does not supply per-version release timestamps to mise.

## Supported recipes

Target selection uses mise's OS, architecture and Linux libc. Package availability depends on Mason's published assets. Unsupported targets, templates, builds and sources fail explicitly.

- GitHub assets and generic HTTPS downloads require a SHA-256 from the GitHub release API, a publisher sidecar or [known artifact hashes](artifacts.json). The API can be rate limited. A new upstream artifact without a usable digest will stop installation. The expired JDTLS archive URL maps to an Eclipse milestone of the same version.
- npm recipes require Node and npm. They install exact direct dependencies, including extra packages, with lifecycle scripts disabled. Transitive dependencies can change. Cargo recipes require a Rust toolchain and can run build scripts.
- The MATLAB server requires `"mason:matlab-language-server" = { version = "latest", build = "true" }`. This opts into a Git checkout of the registry commit and an npm build. No registry shell snippets are evaluated.
- Native tools use relative links on Unix or executable directories on Windows. Scripts and renamed binaries can use launchers. Provide Python and Java for tools that need them. Unix uses chmod for missing execute bits and gzip for standalone gzip streams, which mise's Lua archive API does not handle.

## Tests

[CI](https://github.com/cotrin8672/mise-backend-mason/actions/workflows/test.yml) installs and executes real tools on all three OS families. Run the offline tests from the repository root with Neovim.

```sh
nvim --clean -i NONE -n --headless -l tests/recipes.lua
nvim --clean -i NONE -n --headless -l tests/registry.lua
```

For the full Windows editor fixture, isolate mise's config, cache, state and data directories. Link the checkout with `mise plugins link mason <absolute-checkout-path>`. Copy [tests/windows.toml](tests/windows.toml) to an empty project as `mise.toml` and run `mise install`. The fixture downloads large archives and runs Cargo and npm builds. Run `mise exec -- nvim --clean -i NONE -n --headless -l <absolute-path-to-tests/windows.lua>` to verify command resolution and TypeScript, JSON and Lua LSP initialization.
