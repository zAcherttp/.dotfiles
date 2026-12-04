# Processes: agents run commands, Rex holds processes

Three layers, each with one job:

| Layer | Owns | Examples |
|---|---|---|
| **Agent** (you) | Individual commands: run inline, read output, decide | tests, builds, linters, git, installs, one-off scripts |
| **Rex** | Anything that outlives one command, visible to the user on Mac and phone | dev servers, watchers, tunnels, long jobs, other agent CLIs |
| **Orchestrator** (T3 Code, or the agent that started a swarm) | Which work runs where, collecting results | one task per pane, merging what comes back |

A command that exits on its own within about two minutes is yours: run it
inline. Everything else starts in a Rex pane. Never background anything
yourself: no trailing `&`, `nohup`, `disown`, `setsid`, `tmux`, `screen`, or
your harness's background-shell option.

## Start a process

```sh
rex new <project>                      # once, if `rex ls` has no such session
rex run -s <project> --label <name> --focus=false -c <dir> \
  -- sh -c '<cmd> 2>&1 | tee ~/.local/state/rex/<project>/<name>.log'
```

- **Reuse first.** Look for the label in `rex block ls -s <project> --json`.
  If it is there, restart that pane instead of starting a second one.
- **Always `tee` to a log** (`mkdir -p` the directory first). The log is how
  you read new output; see below.
- **`--focus=false`** so you do not pull the user's view away.

## Watch it

| Need | Use |
|---|---|
| New output since you last looked | `tail -n +<next line> <log>`, tracking the line count yourself |
| What is on screen now (TUIs, prompts) | `rex capture -b <block> --trim` |
| Know when it exits, without polling | `rex events -s <project> --json` streams events; an exited pane's event carries `exit_code`. Feed it to your harness's streaming watcher (Claude Code: the Monitor tool) |
| Block until a finite pane ends | `rex wait <block> --for <duration>` returns the child's exit code |

`rex capture` returns the whole screen and scrollback every time, so do not
use it to follow a long log. `rex block stream` is listed in the help but not
implemented yet.

## Interact with it

- Type into it: `rex send -b <block> '<text>'`; keys: `rex send-key -b <block> ctrl+c`.
- Stop it: `rex send-key -b <block> ctrl+c`, or `rex block close <block>`.
- Stop only panes you started in this task, and only when the user asked.
  Never kill sessions, panes, or the Rex server you did not start.
- When you finish, leave the process running and report its session, label,
  and log path.

## Run other agents (a swarm)

Run each agent headless in its own pane, so the user sees it and you get a
structured result:

```sh
rex run -s <project> --label claude-<task> --focus=false -c <worktree> \
  -- sh -c 'claude -p "<task>" --output-format stream-json | tee ~/.local/state/rex/<project>/claude-<task>.jsonl'
rex run -s <project> --label codex-<task> --focus=false -c <worktree> \
  -- sh -c 'codex exec --json "<task>" | tee ~/.local/state/rex/<project>/codex-<task>.jsonl'
```

- One task per pane, one git worktree per task, so agents never share a checkout.
- Done = the pane's `exit_code` event. Result = the last lines of its `.jsonl`.
- Do not drive an interactive agent UI with `send` and `capture`: nothing
  tells you when it is done or what it produced. Start an interactive agent
  in Rex only when the user wants to take it over from the Rex app.

## Another machine

Run it in a Rex pane on this Mac: `rex run -s <project> --label <name> -- ssh <host> '<cmd>'`.
The remote process then shows in Rex too. (Rex has no Windows build yet, so
`rex -S ssh://<host>` does not work for a Windows host.)

## GitHub account

`gh` is a wrapper (`~/.dotfiles/bin/gh`) that picks the account from the repo:
its `-R owner/repo`, origin's ssh host alias, or the folder. Run plain `gh`
from the repo's directory. Do not run `gh auth switch`, and do not set
`GH_CONFIG_DIR` or `GH_TOKEN` unless the user asks: an explicit value
overrides the wrapper. If `gh` answers as the wrong account, say so instead
of switching.
