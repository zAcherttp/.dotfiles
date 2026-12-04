# Processes: Rex holds them, agents drive them

Work happens in the agent (T3 Code, Claude Code, Codex, Antigravity). Processes
that outlive one command live in Rex, a terminal multiplexer with persistent
sessions that the user watches from the Mac and the phone.

**Finite commands** run inline as usual: tests, builds, linters, git, installs
-- anything that exits on its own within about two minutes.

**Long-running processes** go in a Rex pane: dev servers, watchers, tunnels,
long jobs, and anything you would otherwise background.

- Start: `rex run -s <project> --label <name> --focus=false -- <cmd>`
  (`rex new <project>` first if the session does not exist; `-c <dir>` sets
  the working directory). Shell syntax goes in `-- sh -c '...; exec <last>'`.
- Never background anything yourself: no trailing `&`, `nohup`, `disown`,
  `setsid`, `tmux`, `screen`, or your harness's background-shell option.
- Reuse before you start: check `rex block ls -s <project> --json` for a pane
  with that label and restart it in place instead of starting a second one.
- Read output: `rex capture -b <block> --trim`. Wait for a finite one:
  `rex run --wait --keep-open ...` returns its exit status.
- Stop only panes you started in this task, and only if the user asked to.
  Never kill Rex sessions, panes, or the Rex server you did not start.
- When you finish, leave the process running and report its session and label.

Another machine: `ssh <host>` inside a Rex pane (`rex run -- ssh <host> <cmd>`),
so the remote process is visible in Rex too.
