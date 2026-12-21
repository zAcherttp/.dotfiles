#!/usr/bin/env bash
set -e

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$HOME/.dotfiles_backup/$(date +%Y%m%d_%H%M%S)"
REX_CLI="/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"
CLAUDE_MD="$HOME/.claude/CLAUDE.md"
CLAUDE_SETTINGS="$HOME/.claude/settings.json"
REX_GUARD_HOOK="$DOTFILES_DIR/agents/claude-rex-guard.sh"

BREW=0; MACOS=0; DEV_VOLUME=0
for arg in "$@"; do
    case "$arg" in
        -b|--brew)    BREW=1 ;;
        -m|--macos)   MACOS=1 ;;
        --all)        BREW=1; MACOS=1 ;;
        --dev-volume) DEV_VOLUME=1 ;;
        *) echo "Unknown option: $arg (use --brew, --macos, --all, --dev-volume)" >&2; exit 2 ;;
    esac
done

link_file() {
    local src="$1" dst="$2"
    mkdir -p "$(dirname "$dst")"
    if [ "$(readlink "$dst" 2>/dev/null)" = "$src" ]; then
        echo "  ✓ Already linked: $dst"
        return 0
    fi
    if [ -e "$dst" ] || [ -L "$dst" ]; then
        mkdir -p "$BACKUP_DIR"
        echo "  ⚠️  Backing up existing $(basename "$dst") to $BACKUP_DIR"
        mv "$dst" "$BACKUP_DIR/"
    fi
    ln -s "$src" "$dst"
    echo "  ✓ Linked: $dst -> $src"
}

write_template_if_missing() {
    local template="$DOTFILES_DIR/templates/$1" dst="$2"
    [ -f "$dst" ] && return 0
    mkdir -p "$(dirname "$dst")"
    install -m 600 "$template" "$dst"
    echo "  ✓ Created template $dst"
}

install_fonts() {
    echo "📦 Installing fonts..."
    mkdir -p "$HOME/Library/Fonts"
    cp -n "$DOTFILES_DIR/fonts/"* "$HOME/Library/Fonts/" 2>/dev/null || true
}

link_configs() {
    echo "🔗 Symlinking configurations..."
    link_file "$DOTFILES_DIR/zsh/.zshrc" "$HOME/.zshrc"
    link_file "$DOTFILES_DIR/zsh/.zprofile" "$HOME/.zprofile"
    link_file "$DOTFILES_DIR/git/.gitconfig" "$HOME/.gitconfig"
    link_file "$DOTFILES_DIR/git/.gitignore_global" "$HOME/.gitignore_global"
    mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
    link_file "$DOTFILES_DIR/ssh/config" "$HOME/.ssh/config"
    link_file "$DOTFILES_DIR/iris/config.toml" "$HOME/.config/iris/config.toml"
    link_file "$DOTFILES_DIR/iris/theme.toml" "$HOME/.config/iris/theme.toml"
    link_file "$DOTFILES_DIR/vscode/settings.json" "$HOME/Library/Application Support/Code/User/settings.json"
    link_file "$DOTFILES_DIR/zed/settings.json" "$HOME/.config/zed/settings.json"
    link_file "$DOTFILES_DIR/uv/uv.toml" "$HOME/.config/uv/uv.toml"
    link_file "$DOTFILES_DIR/bun/.bunfig.toml" "$HOME/.bunfig.toml"
}

link_commands() {
    link_file "$DOTFILES_DIR/bin/gh" "$HOME/.local/bin/gh"
    if [ -x "$REX_CLI" ]; then
        link_file "$REX_CLI" "$HOME/.local/bin/rex"
    else
        echo "  💡 Rex.app not found; run with --brew, then again to link the rex CLI."
    fi
}

write_local_templates() {
    write_template_if_missing zshrc.local "$HOME/.zshrc.local"
    write_template_if_missing zprofile.local "$HOME/.zprofile.local"
    write_template_if_missing gitconfig.local "$HOME/.gitconfig.local"
    write_template_if_missing ssh-config.local "$HOME/.ssh/config.local"
    write_template_if_missing gh-accounts.local "$HOME/.config/gh-accounts.local"
}

wire_agent_rules() {
    echo "🤖 Wiring agent rules..."
    mkdir -p "$HOME/.claude"
    if ! grep -qF 'agents/processes.md' "$CLAUDE_MD" 2>/dev/null; then
        printf '@~/.dotfiles/agents/processes.md\n' >> "$CLAUDE_MD"
        echo "  ✓ Claude imports agents/processes.md"
    fi
    "$DOTFILES_DIR/agents/sync.sh" | sed 's/^/  ✓ /'
    [ -f "$CLAUDE_SETTINGS" ] || echo '{}' > "$CLAUDE_SETTINGS"
    if grep -qF "$REX_GUARD_HOOK" "$CLAUDE_SETTINGS"; then
        return 0
    elif command -v jq >/dev/null 2>&1; then
        jq --arg g "$REX_GUARD_HOOK" '.hooks.PreToolUse += [{"matcher":"Bash","hooks":[{"type":"command","command":$g}]}]' \
            "$CLAUDE_SETTINGS" > "$CLAUDE_SETTINGS.tmp" && mv "$CLAUDE_SETTINGS.tmp" "$CLAUDE_SETTINGS"
        echo "  ✓ Claude rex guard hook added"
    else
        echo "  ⚠️  jq not found; add $REX_GUARD_HOOK as a Bash PreToolUse hook in $CLAUDE_SETTINGS"
    fi
}

install_brew_bundle() {
    command -v brew >/dev/null 2>&1 || return 0
    if [ "$BREW" = 1 ]; then
        echo "🍺 Installing Homebrew dependencies..."
        brew bundle --file="$DOTFILES_DIR/Brewfile"
    else
        echo "💡 Run './install.sh --brew' to install all Brewfile packages."
    fi
}

apply_macos_defaults() {
    [ "$MACOS" = 1 ] || return 0
    echo "⚙️  Running macOS system optimizations..."
    "$DOTFILES_DIR/scripts/macos.sh"
    echo "📂 Setting default apps for file types..."
    swift "$DOTFILES_DIR/scripts/file-associations.swift"
}

set_up_dev_volume() {
    if [ "$DEV_VOLUME" = 1 ]; then
        echo "💽 Setting up the dev volume..."
        "$DOTFILES_DIR/scripts/dev-volume.sh"
    elif [ ! -L "$HOME/dev" ]; then
        echo "💡 Run './install.sh --dev-volume' to move ~/dev onto an unindexed volume."
    fi
}

echo "🚀 Bootstrapping dotfiles from: $DOTFILES_DIR"
install_fonts
link_configs
link_commands
write_local_templates
wire_agent_rules
install_brew_bundle
apply_macos_defaults
set_up_dev_volume
echo ""
echo "🎉 Dotfiles setup complete!"
echo "💡 Once per machine: in Rex Settings, add terminal/VSCodeDark.itermcolors as a"
echo "   custom palette and pick it for dark mode; sign in to Tailscale."
