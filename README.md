# Dotfiles

Personal terminal configuration, themes, fonts, and developer ergonomics for macOS.
The `windows` branch adds a PowerShell 7 setup; see [Windows](#windows).

## Structure
```
~/.dotfiles/
├── install.sh                  # 🚀 Idempotent 1-command installer
├── AGENTS.md                   # Rules for AI agents editing this repo (CLAUDE.md imports it)
├── Brewfile                    # Homebrew bundle (CLI tools, casks)
├── README.md                   # Documentation
├── .gitignore                  # Keeps caches & secrets untracked
├── zsh/
│   └── .zshrc                  # Modular zsh config (sources ~/.zshrc.local)
├── git/
│   ├── .gitconfig              # Global Git config (includes ~/.gitconfig.local)
│   └── .gitignore_global       # Global Git ignore rules
├── ssh/
│   └── config                  # GitHub host aliases (keys are NOT committed)
├── templates/                  # Starting points for the ~/.*.local files (install.sh copies when missing)
├── bin/
│   └── gh                      # gh wrapper: account chosen per repo (~/.config/gh-accounts.local)
├── agents/
│   ├── processes.md            # Rule for all AI agents: commands inline, processes and agent swarms in Rex
│   ├── sync.sh                 # Copies it into ~/.codex/AGENTS.md and ~/.gemini/GEMINI.md
│   └── claude-rex-guard.sh     # Claude Code PreToolUse hook that refuses backgrounding
├── iris/
│   ├── config.toml             # Iris autocomplete configuration
│   └── theme.toml              # Iris Emerald Branch color theme
├── terminal/
│   └── VSCodeDark.itermcolors  # Terminal palette; import once in Rex settings
├── vscode/
│   └── settings.json           # VS Code User settings & Nerd Font
├── zed/
│   └── settings.json           # Zed editor configuration
├── uv/
│   └── uv.toml                 # uv cache on the dev volume
├── bun/
│   └── .bunfig.toml            # bun cache on the dev volume
├── fonts/                      # SFMono Nerd Font OTF files
└── scripts/
    ├── macos.sh                # macOS UI & key repeat defaults script
    ├── file-associations.swift # Default apps per file type (Zed, IINA, Roblox Studio)
    └── dev-volume.sh           # ~/dev on an encrypted, unindexed volume
```

## Quick Installation

```bash
git clone <your-dotfiles-repo-url> ~/.dotfiles
cd ~/.dotfiles
./install.sh
```

### Options:
- `./install.sh --brew`: Installs all Homebrew packages & casks.
- `./install.sh --macos`: Applies macOS keyboard repeat rates and Finder tweaks.
- `./install.sh --all`: Runs symlinks, Brewfile, and macOS system tweaks.
- `./install.sh --dev-volume`: Moves `~/dev` onto its own volume (see below).

Flags combine, as in `./install.sh --brew --macos`.

The Brewfile installs; it does not update apps that update themselves. Most casks are marked `auto_updates`,
so leave them to their own updaters and never run `brew upgrade --greedy`, which can put an older build over a
newer one. Tools with their own installer (Claude Code, opencode, the Sentry CLI) stay out of the Brewfile.
Check for drift with `brew bundle check --verbose --no-upgrade`.

### By hand, once per machine
- **Terminal theme:** in Rex Settings, add `terminal/VSCodeDark.itermcolors` as
  a custom palette ("Add a Ghostty or iTerm palette") and pick it for dark mode.
  Rex keeps themes in its own settings, so the installer can't set it.
- **Tailscale:** sign in from the menu bar. Each machine's SSH hosts go in
  `~/.ssh/config.local` (the template shows a tailnet block).

## Windows

```powershell
git clone -b windows <your-dotfiles-repo-url> $HOME\.dotfiles
& $HOME\.dotfiles\install.ps1 -Tools -Tune   # -Tools: zoxide; -Tune: no pwsh telemetry/update check
```

Same look as the Mac: the cobalt2 prompt from oh-my-zsh, VS Code Dark
colours, SFMono, and the Iris greens on the completion list.

```
powershell/
└── Microsoft.PowerShell_profile.ps1   # The profile, prompt included
windows-terminal/
└── dotfiles.json                      # Terminal fragment: VS Code Dark + SFMono
windows/
├── winget.json                        # Installed packages manifest (Windows "Brewfile")
├── vscode-settings.json               # Windows VS Code User settings
├── zed-settings.json                  # Windows Zed settings (no tokens)
├── bunfig.toml                        # bun cache on E:\caches\bun
└── uv.toml                            # uv cache on E:\caches\uv
scripts/
├── windows-doctor.ps1                 # PATH / stray / startup / tool-parity audit
└── clean-workspace.ps1                # Workspace cleanup helper
install.ps1                            # Idempotent Windows installer
```

`install.ps1` replaces `Documents\PowerShell\Microsoft.PowerShell_profile.ps1`
with a one-line stub that dot-sources `powershell/` here (the old file is
backed up next to it), writes `~/.pwsh.local.ps1` and `~/.gitconfig.local`
templates for machine-specific settings, and links the configs (mirroring
`install.sh` on macOS): `git/.gitconfig`, `git/.gitignore_global`,
`ssh/config` (machine hosts kept in `~/.ssh/config.local`), the Windows
VS Code and Zed settings, and the bun/uv cache configs. Files that differ are
backed up to `~/.dotfiles-backups/` first. Zed's `context_servers` block and VS Code's `chat.pluginLocations` are copied from
the live files because they hold API tokens and machine-specific plugin paths,
which are never committed. Finally it installs the Windows Terminal fragment
and `fonts/` if no SFMono is present.

`windows/winget.json` is the package manifest: `winget import -i
windows\winget.json` restores the toolset on a fresh machine.

```powershell
# Read-only audit; -FixPath backs up and prunes dead/duplicate PATH entries
& "$HOME\.dotfiles\scripts\windows-doctor.ps1"
```

### Why it is fast

| | Cost |
|---|---|
| Profile at startup | ~110 ms, of which ~45 ms is PSReadLine loading (pwsh loads it anyway) |
| Prompt | 1–5 ms, drawn in-process (oh-my-posh took ~100 ms per prompt) |
| zoxide | ~40 ms on the first idle, from a cached init script |

- **No prompt engine.** The cobalt2 theme is ported to PowerShell. The branch
  is read from `.git/HEAD`; `git status` (30–50 ms) runs in the background
  and the prompt repaints only if green/yellow changed.
- **No module loads before the first prompt.** A bare pwsh never loads
  `Microsoft.PowerShell.Utility` or `.Management`; the first `Select-Object`,
  `Join-Path` or `Register-EngineEvent` costs 20–60 ms to load one. Startup
  code uses .NET and `$ExecutionContext` instead.
- **Lite mode.** Shells that only run a command (`pwsh -c`, scripts, coding
  agents, redirected input) get functions only. Force either mode with
  `$env:PWSH_PROFILE_MODE = 'full'` or `'lite'`.
- **Caches** in `%LOCALAPPDATA%\pwsh-profile`, rebuilt when the tool changes.

`Show-ProfileStatus` shows the mode, per-phase load times, the last prompt's
draw time, and anything that failed to load.

## Dev volume

Spotlight and fseventsd treat every file an install, build or agent worktree
writes as something to index and log. With many parallel agents that is a
core's worth of background CPU, and the fseventsd log keeps growing for days.
So `~/dev` lives on its own volume that neither of them touches:

```
APFS container (one shared pool of space; volumes have no fixed size)
├── Macintosh HD   macOS, sealed and read-only
├── Data           home, apps, caches            Spotlight: on
└── dev            projects, at the volume root  Spotlight: off, fseventsd log: off,
                   encrypted, auto-unlocks        Time Machine: excluded
~/dev -> /Volumes/dev
```

`scripts/dev-volume.sh` builds this on a fresh machine or migrates an existing
`~/dev`; it is idempotent. Run it from a plain Terminal outside `~/dev`, with
editors and agents closed. What it sets up:

| Piece | Where | Why |
|---|---|---|
| Projects | `/Volumes/dev/<project>` | Not indexed, not logged |
| pnpm store | `/Volumes/dev/.pnpm-store` (pnpm global rc) | Hard links only work within one volume |
| uv, bun caches | `/Volumes/dev/.cache/{uv,bun}` (`uv/`, `bun/` here) | Clones only work within one volume |
| git | `core.fsmonitor`, `core.untrackedCache` in `git/.gitconfig` | `git status` asks a watcher instead of rescanning |

`no_log` only stops fseventsd writing its on-disk log. Live file events still
flow, so file watchers and git's fsmonitor keep working.

Things the script can't do:

- **Spotlight Search Privacy** (System Settings → Spotlight → Search Privacy):
  add `~/Library/Application Support`, `~/Documents/Codex`, `~/Library/pnpm`,
  `~/.cache`, `~/.claude`, `~/.local`. That is app data nobody searches for,
  and it was most of what was left in the index.
- **Reinstall dependencies** after a migration (it deletes `node_modules`).

If `~/dev` looks empty after a reboot, the volume didn't auto-unlock:

```bash
diskutil apfs unlockVolume dev
```

Unmounting an encrypted volume locks it, so `diskutil unmount` + `mount` will
always ask for the passphrase.

## Zero-Leak Privacy Architecture
Nothing tracked here names an account, email, employer or host. Everything
private lives in a `.local` file that the tracked config pulls in. `install.sh`
writes each one as a commented template the first time, so a fresh machine
tells you what it expects; it never overwrites one that already exists.

| File | Pulled in by | Holds |
|---|---|---|
| `~/.zshrc.local` | `zsh/.zshrc` | Interactive shell: tokens, aliases, PATH |
| `~/.zprofile.local` | `zsh/.zprofile` | Login shell: PATH for cron, LaunchAgents, `ssh host cmd` |
| `~/.gitconfig.local` | `git/.gitconfig` | Personal identity, plus `includeIf` for per-org ones |
| `~/.gitconfig.<org>` | `~/.gitconfig.local` | One work/client identity |
| `~/.ssh/config.local` | `ssh/config` | Work accounts, internal hosts |
| `~/.config/gh-accounts.local` | `bin/gh` | Which gh account each owner, ssh alias, or folder uses |
| `~/.ssh/github-*` | `ssh/config` | Key pairs (generated per machine, never committed) |

⚠️ **Git ignores a missing `includeIf` path silently** — no error, exit 0. If
`~/.gitconfig.<org>` is absent, work repos quietly author as the personal
identity. After setting up a machine, check from inside a work clone:

```bash
git config user.email
```

## Several GitHub accounts, no switching

`ssh/config` defines one host alias per account, each pinned to its own key.
The alias is a nickname for `github.com`, so which account a repo uses lives
in its remote URL and nothing global has to be flipped:

```bash
git remote set-url origin git@<alias>:owner/repo.git
```

Keys are per-machine and deliberately absent from this repo. Generate one per
alias, add the `.pub` at <https://github.com/settings/keys>, and verify:

```bash
ssh-keygen -t ed25519 -C <alias> -f ~/.ssh/<alias>
ssh -T git@<alias>   # expect: Hi <account>!
```

Only the personal alias is tracked here. Work or client accounts go in
`~/.ssh/config.local` — an alias names the account it belongs to, which is
the owner's to disclose rather than this repo's.

Note for submodules: keep `.gitmodules` on an `https://github.com/...` URL
and set the alias in local `.git/config` instead. `actions/checkout` only
rewrites `git@github.com:` for token auth, so a custom alias committed there
breaks CI on private submodules.
