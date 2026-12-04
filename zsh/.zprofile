[ -x /opt/homebrew/bin/brew ] && eval "$(/opt/homebrew/bin/brew shellenv)"
command -v fnm >/dev/null 2>&1 && eval "$(fnm env)"
[ -d "$HOME/.docker/bin" ] && export PATH="$PATH:$HOME/.docker/bin"
[ -f "$HOME/.zprofile.local" ] && . "$HOME/.zprofile.local"
