# antigravity-tool

A small local MCP server (Node, stdio) that lets Claude Desktop hand jobs to Google's Antigravity CLI, `agy`. Use it to get a review, an analysis or a plan from another model, or to have code changes made in a separate copy of your project. Jobs are read-only by default.

## Let Claude set it up

Open Claude Code (in a terminal, or the Code tab of the Claude desktop app) and say:

```
Set up https://github.com/berkaysayran/antigravity-tool for me.
```

Claude follows [CLAUDE.md](CLAUDE.md): it installs what is missing, including `agy`, registers the tool and tells you what it is about to change. You sign in to Google yourself in your browser and restart Claude Desktop. A plain Claude chat cannot run commands, so use Claude Code for this.

The rest of this page is the manual way.

## Requirements

- Claude Desktop, or another MCP client that can start a local stdio server
- Node.js
- Git
- `agy`, installed and signed in (`agy login`). It must be on `PATH`, or set `AGY_PATH` to it.
- A project that is a Git repository with a remote you can clone and pull from
- Optional: a test command, if jobs should run your tests
- Optional: a Hindsight memory server set up in `agy`, if jobs should be able to search past decisions
- Optional, to watch jobs live: Windows, PowerShell 7 and Windows Terminal

There are no npm packages to install.

## Setup

1. Download the tool:

   ```
   git clone https://github.com/berkaysayran/antigravity-tool.git <tool-folder>
   ```

2. Install `agy` and sign in with your Google account. On Windows:

   ```
   winget install --id Google.AntigravityCLI
   agy login
   ```

   For other systems, see [Google's install page](https://antigravity.google/docs/getting-started?tab=cli).

3. To use more than one project, set the `AGY_PROJECTS` environment variable to a comma-separated list of their folder names. The folder you pass in is always allowed and is the default. All projects must sit in the same parent folder.

   You do not make any copies yourself. For a project in `<parent>/<name>`, the first job clones `<parent>/<name>-review` from the project's `origin` remote, and the first write job clones `<parent>/<name>-work`.

4. Register the server in the Claude Desktop config, giving it your project folder:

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

   All of these `env` settings are optional:

   | Variable | What it does |
   | --- | --- |
   | `AGY_PROJECTS` | More project names, comma-separated. |
   | `AGY_BLOCKED_FILES` | More file name patterns that stop a job, comma-separated, such as `*.sqlite,secrets.*`. |
   | `AGY_TEST_COMMAND` | A test command jobs may run, such as `npm test`. Separate several with `;`. |
   | `AGY_PATH` | Path to `agy`, if it is not on `PATH`. |
   | `AGY_LIVE` | Set to `1` to write the live view files for every job. |

5. Run this once, from the tool folder:

   ```
   node allow-git-read.js
   ```

   If you use `AGY_TEST_COMMAND`, set it in that terminal too, so the command is allowed. A test command runs your project's code with your account's access, so only list commands you trust.

   It adds allow and deny rules to `agy`'s own `settings.json` (in `.gemini/antigravity-cli` under your home folder), so they apply to every `agy` run on this account. The existing file is copied to `settings.json.backup` first, if no backup exists yet.

6. Fully quit Claude Desktop and open it again.

## Usage

Ask Claude in plain words, for example:

- "Ask Antigravity to review the error handling in this project."
- "Get a second opinion from Antigravity on this plan."
- "Have Antigravity fix this bug in the work copy, then show me the diff."
- "Have Antigravity look into this and let me watch."
- "How much Antigravity quota is left?"

A read job runs on the `-review` copy. Claude starts it, checks it until it is finished and shows you the answer.

A write job runs on the `-work` copy:

1. Antigravity edits files in the work copy. It is told not to delete files, commit or push.
2. Claude shows you the changes with `antigravity_diff`.
3. You decide what to use. The tool does not copy changes back to your real folder.
4. Before the next write job, either build on the changes (`keep_changes`) or set them aside into `git stash`.

The copies follow the remote, so push your own commits before asking for a review of them.

## Tools

| Tool | What it does |
| --- | --- |
| `antigravity_start` | Starts a job and returns its id. Up to 3 jobs run at once (`AGY_MAX_JOBS`, 1 to 8); more wait in a queue and start by themselves. Set `write` to let it edit a work copy. Each write job gets its own copy (`<name>-work`, `<name>-work-2`, ...), chosen with `slot` or picked free and clean. |
| `antigravity_jobs` | Lists the session's jobs with state, model, kind and age. |
| `antigravity_check` | Returns the status or result of a job, waiting up to 45 seconds. |
| `antigravity_diff` | Shows the changes in a work copy (`slot`, default 1). |
| `antigravity_set_aside` | Moves a work copy's changes into `git stash` (`slot`, default 1). |
| `antigravity_usage` | Shows the remaining Antigravity quota. |

Finished results are saved in `jobs/` next to the script. A job stops after 20 minutes, and a job that is still running when Claude Desktop restarts is interrupted.

## Roles and models

`antigravity_start` takes a `role`, or an exact `model` id. Run `agy models` to see the models your account has.

| Role | Model |
| --- | --- |
| `routine` | `gemini-4-hydrogen-medium` |
| `normal` (default) | `gemini-4-neon-medium` |
| `hard` | `claude-opus-5-5-medium` |
| `second_opinion` | `gemini-4-carbon-medium` |
| `orchestrator` | `gemini-pro-orchestrator` (Carbon plans and reviews, Hydrogen writes code) |

- Gemini is the default workhorse.
- A Claude id given without an effort, such as `claude-sonnet-5-5`, gets `-medium`.
- Claude quota in `agy` is small and Sonnet shares the pool with Opus. Use Opus at high effort only for very complicated bugs.

## Saving quota

`agy` reads the whole conversation again at every step, so long jobs cost far more than short ones.

- Ask one question per job. Plan in one job and carry out the plan in another.
- Put what you already know in the task, so `agy` does not look for it again.
- Use `routine` for scouting and reading, `normal` for patches.
- Fix the cause of a failure before running the job again.
- Every job is told to stop and report after about 30 steps. The tool itself does not enforce this.
- A job does not start when the model's 5-hour pool is under 30% or its weekly pool under 10%. You choose: a smaller job, run it anyway (`quota_ok`), or wait for the reset.

## Watching a job live

Ask Claude to run a job and let you watch. It sets `watch` on `antigravity_start`, which opens a Windows Terminal window with two panes: the job's state and steps on top, its commands and their output below. The window closes 3 minutes after the job ends.

To follow a job from a phone or another computer, connect to your PC over SSH (any SSH client works, on a phone too) and run:

```
<tool-folder>\watch\agy-watch.cmd
```

Add `<tool-folder>\watch` to your `PATH` to type just `agy-watch`. It follows the newest job; `agy-watch 12` shows one job. The arrow keys scroll, `f` returns to live and `q` quits. It only reads files.

This needs an SSH server on the PC, such as Windows' OpenSSH Server. Do not open it to the internet; use your home network or a private VPN. A job can only be followed this way if it writes the live view, so set `watch` or `AGY_LIVE=1`.

The live files hold the job's commands and output. They stay in `jobs/live` until you delete them.

## Running agy unattended

The MCP tool above runs short jobs as your own account. For long jobs, such as builds, `launcher/` runs `agy` as a separate limited Windows account, from scheduled tasks, with step and token caps, quota floors, follow-ups, a handoff to the other model and the same live view. It is a template that you configure yourself, and it is more work to set up: see [launcher/README.md](launcher/README.md).

## Safety rules

These are the rules of the MCP tool. The launcher has its own, in [launcher/README.md](launcher/README.md).

- Jobs never run in the real project folder, only in the `-review` or `-work` copy.
- A job is refused if the top level of the copy holds a `.env*` file other than `.env.example`.
- A job is also refused if any folder of the copy (except `.git` and `node_modules`) holds a key or certificate file (`*.pem`, `*.key`, `*.keys`, `*.p12`, `*.pfx`) or a file matching `AGY_BLOCKED_FILES`.
- Read jobs run in `agy`'s plan mode, and the tool warns if files changed during one.
- Write jobs edit only the work copy. A new write job is refused while earlier changes are still there, unless `keep_changes` is set.
- The allowed shell commands are `git ls-files`, `git grep`, `git log` and `git diff`, with a fixed list of options spelled in full, plus your `AGY_TEST_COMMAND`. After updating the tool, run `node allow-git-read.js` again. The one allowed MCP tool is memory search (Hindsight `recall`). Saving memories (Hindsight `retain`) is off: this tool's jobs are told never to save, and there is no option to turn it on. If you run `agy` yourself, outside this tool, you can allow it by adding `mcp(hindsight/retain)` to the allow list in that run's `settings.json`.
- Git hooks are switched off for the tool's own Git calls, and so are file system monitors.
- A job may not write into a `.git` folder. The tool also refuses to run Git in a copy whose `.git/config` holds more than a plain clone does.
- A job with any blocked action, or with no answer, is reported as `FAILED`.

Some of these limits are enforced by the script and `agy`'s permission rules, others are instructions given to the model. Review the diff before you use any change.
