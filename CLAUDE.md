# antigravity-tool

A local MCP server that lets Claude Desktop hand jobs to Google's Antigravity CLI (`agy`). See [README.md](README.md).

## Setting it up for someone

Follow this when the user asks you to set up or install the tool. Skip it for other work on this repository.

Say what you will install and change, and get the user's OK before you start. Check each step before doing it, and skip what is already done. Never ask for a password or a sign-in code in the chat.

1. **Ask which project** they want to use it on. It must be a Git repository with an `origin` remote that this machine can clone without a prompt. If they have several, they should sit in the same parent folder.
2. **Node.js and Git.** Check with `node --version` and `git --version`. If one is missing on Windows: `winget install --id OpenJS.NodeJS.LTS` or `winget install --id Git.Git`. Elsewhere, use the system's package manager.
3. **agy.** Check with `agy --version`. If missing, install it only from Google:
   - Windows: `winget install --id Google.AntigravityCLI`. Without winget: `irm https://antigravity.google/cli/install.ps1 | iex`
   - macOS and Linux: `curl -fsSL https://antigravity.google/cli/install.sh | bash`

   A new install may not be on `PATH` until a new terminal is opened. Use its full path until then.
4. **Sign in.** `agy login --status` exits with 0 when signed in. If not, run `agy login`, which opens the browser, and let the user sign in with their Google account. If that cannot finish from your shell, ask them to run `agy login` in their own terminal. Check the status again afterwards.
5. **Download the tool**, if you are not already in a clone of it that will stay in place: `git clone https://github.com/berkaysayran/antigravity-tool.git <tool-folder>`. Claude Desktop runs it from there, so pick a folder outside the project.
6. **Register it in Claude Desktop.** The config file is the one that Settings > Developer > Edit Config opens (usually `%APPDATA%\Claude\claude_desktop_config.json` on Windows, `~/Library/Application Support/Claude/claude_desktop_config.json` on macOS). Copy it to a backup first. Add only the `antigravity` entry under `mcpServers` and keep everything else:

   ```json
   "antigravity": {
     "command": "node",
     "args": ["<tool-folder>/antigravity-mcp.js", "<parent>/<name>"],
     "env": { "AGY_PATH": "<full path to agy>" }
   }
   ```

   Use forward slashes or doubled backslashes, and check that the file still parses as JSON. The other settings are in the README. Then ask the user to open Edit Config and confirm the entry is there, because some installs keep the file somewhere else.
7. **Permissions.** Explain that `node allow-git-read.js` adds rules to `agy`'s own `settings.json` that apply to every `agy` run on this account: Git list, search, history and diff, plus Hindsight memory search. It backs the file up first. Run it from the tool folder once they agree. Do not add a test command unless they ask for one.
8. **Restart.** Ask the user to fully quit Claude Desktop (from the tray or menu bar, not just the window) and open it again.
9. **Check.** Ask them to say "How much Antigravity quota is left?" in Claude Desktop, then to try a small review. If `agy` reports that it still needs setting up, ask them to run `agy` once in a terminal and finish its first-run screens.

You do not need to make the `-review` or `-work` copies: the tool clones them on the first job.

`launcher/` is a separate, advanced setup. Leave it alone unless the user asks for it.
