# Unattended launcher (Windows)

Runs long `agy` jobs without you watching, as a separate limited Windows account. It is a template: read the scripts, then set your own folders. It is separate from the MCP tool.

## What it does

- Runs `agy` as a standard user (not an administrator) that can only use the folders in `config.psd1`.
- Starts jobs from a scheduled task, so they survive a restart of Claude Desktop.
- Shows each job live in a two-pane window, and over SSH with `agy-watch`.
- Stops a job at a step or token cap, and does not start one on a low quota.
- Lets a job request one follow-up job.
- When one model's quota runs out, undoes the unfinished step and redoes it with a model from the other pool.
- Optionally saves a repository's uncommitted changes before each job.

## Requirements

Windows 10 or 11, PowerShell 7, Windows Terminal, Git, `agy`, and administrator rights for the one-time account setup.

## Setup

Run these from the `launcher` folder.

1. `Copy-Item config.example.psd1 config.psd1` and edit it. Include in `ToolPaths` the folder that holds `agy.exe`.
2. `Copy-Item settings.example.json settings.json` and change the paths in it to yours. It is the permission list jobs run with.
3. In an **administrator** PowerShell 7: `pwsh -File setup-limited-user.ps1`. You choose a password for the account.
4. In your normal window: `.\register-tasks.ps1`

## First use

Run `runas /user:agy-limited /savecred "pwsh -NoExit"` and type the password once. In the window that opens, sign in to `agy`. `/savecred` keeps the password in Windows Credential Manager for your own user, so later jobs start without it. Any program running as you can then start programs as that account. To forget it: `cmdkey /delete:<computer-name>\agy-limited`.

## Running a job

```
pwsh -File new-job.ps1 -Task "Build the project and fix the first error" -Topic build
pwsh -File wait-job.ps1 -Job job1
```

You can ask Claude to run these two commands and tell you the result. `wait-job.ps1` returns when the job ends or needs attention. Watch with `..\watch\agy-watch.cmd`.

Jobs with the same `-Topic` share a notes file in `<RunsDir>\notes`. For a long command, a job can use `copy-with-progress.ps1` to report bytes copied.

## Permissions

`settings.example.json` allows only reading and a few harmless commands, so add the build commands your jobs need. A blocked command can end a job. Allowing `command(*)` is possible; then the limited account is the only real boundary. A deny list is a filter, not a security boundary.

To let jobs save memories, add `mcp(hindsight/retain)` to the allow list, remove it from the deny list and set up Hindsight in the limited account.

## Safety notes

- The account can read everything in the folders you give it, including key files. Keep secrets out of them.
- Keep this tool folder where the account cannot write. The setup gives it read access only. Folders outside your user profile, on any drive, may already be writable by every account: check with `icacls`.
- `RunsDir` is writable by the account, so treat what is in it as untrusted. Do not run Git in a repository whose `.git` folder the account can write to.
- Windows does not stop the account from using the network.
- Test the setup with a harmless job before you rely on it.

## Remove

Administrator PowerShell: `pwsh -File remove-limited-user.ps1`. It deletes the account, its profile and the access entries. Remove the two scheduled tasks with `Unregister-ScheduledTask`.
