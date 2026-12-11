# antigravity-tool

A small local MCP server (Node, stdio) that lets Claude Desktop hand jobs to Google's Antigravity CLI, `agy`. Jobs are read-only by default.

## Requirements

- Node.js
- Git
- `agy`, installed and signed in. It must be on `PATH`, or set `AGY_PATH` to it.
- Deno, only if jobs should run the project's tests

## Setup

1. Make a review copy of your project next to the real folder. For a project in `<parent>/<name>`:

   ```
   git clone <repository-url> <parent>/<name>-review
   ```

   The `<name>-work` copy for write jobs is cloned automatically on the first write job.

2. To use more than one project, set the `AGY_PROJECTS` environment variable to a comma-separated list of their folder names. The folder you pass in is always allowed and is the default. All projects must sit in the same parent folder, each with its own `-review` copy.

3. Register the server in the Claude Desktop config, giving it your project folder:

   ```json
   {
     "mcpServers": {
       "antigravity": {
         "command": "node",
         "args": ["<tool-folder>/antigravity-mcp.js", "<parent>/<name>"],
         "env": { "AGY_PROJECTS": "<other-name>,<another-name>" }
       }
     }
   }
   ```

4. Run this once:

   ```
   node allow-git-read.js
   ```

   It adds allow and deny rules to `agy`'s own `settings.json` (in `.gemini/antigravity-cli` under your home folder), so they apply to every `agy` run on this account. The existing file is copied to `settings.json.backup` first, if no backup exists yet.

5. Fully quit Claude Desktop and open it again.

## Tools

| Tool | What it does |
| --- | --- |
| `antigravity_start` | Starts a job and returns its id. One job runs at a time. Set `write` to let it edit the work copy. |
| `antigravity_check` | Returns the status or result of a job, waiting up to 45 seconds. |
| `antigravity_diff` | Shows the changes in the work copy. |
| `antigravity_set_aside` | Moves the work copy's changes into `git stash`. |
| `antigravity_usage` | Shows the remaining Antigravity quota. |

Finished results are saved in `jobs/` next to the script. A job that is still running when Claude Desktop restarts is interrupted.

## Roles

`antigravity_start` takes a `role`, or an exact `model` id.

| Role | Model |
| --- | --- |
| `routine` | `gemini-4-hydrogen-medium` |
| `normal` (default) | `gemini-4-neon-medium` |
| `hard` | `claude-opus-5-5-medium` |
| `second_opinion` | `gemini-4-carbon-medium` |
| `orchestrator` | `gemini-pro-orchestrator` (Carbon plans and reviews, Hydrogen writes code) |

## Safety rules

- Jobs never run in the real project folder, only in the `-review` or `-work` copy.
- A job is refused if the top level of the copy holds a `.env*` file other than `.env.example`.
- Read jobs run in `agy`'s plan mode, and the tool warns if files changed during one.
- Write jobs edit only the work copy and are told not to delete files, commit or push. A new write job is refused while earlier changes are still there, unless `keep_changes` is set.
- The allowed shell commands are `git ls-files`, `git grep`, `git log`, `git diff` (without the options that run external programs or write files) and one form of `deno test`, without extra permission flags. The one allowed MCP tool is memory search (Hindsight `recall`).
- Git hooks are switched off for the tool's own Git calls.

Some of these limits are enforced by the script and `agy`'s permission rules, others are instructions given to the model. Review the diff before you use any change.
