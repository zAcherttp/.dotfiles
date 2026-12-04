# Dotfiles

Public repo, symlinked into `$HOME` by `install.sh`.

- **Tracked files stay generic.** Anything identifying the owner (accounts,
  emails, employers, hosts, usernames, tokens) goes in a `.local` file the
  tracked config pulls in; see README, "Zero-Leak Privacy Architecture".
  Check `git diff --cached` for names before committing.
- **A new config** gets a `link_file` line in `install.sh`, a `templates/`
  file if part of it is machine-specific, and an entry in the
  README tree.
- **Code explains itself.** Name functions and variables for what they do;
  write no comments. Tool directives (`# shellcheck`) are code.
- **Verify:** `shellcheck install.sh`, then `./install.sh` prints only
  `Already linked` for existing links. A `Backing up` line moved a real file:
  report it.
- **Git:** branch, Conventional Commits with a why-body, PR to `main`.
