[[ -z "$CLAUDECODE" ]] && eval "$(iris init zsh)"

export ZSH="$HOME/.oh-my-zsh"
ZSH_THEME="cobalt2"
plugins=(git z)
source $ZSH/oh-my-zsh.sh

export PATH="$PATH:$HOME/.lmstudio/bin"

export PNPM_HOME="$HOME/Library/pnpm"
case ":$PATH:" in
  *":$PNPM_HOME/bin:"*) ;;
  *) export PATH="$PNPM_HOME/bin:$PATH" ;;
esac

[[ -f "$HOME/.zshrc.local" ]] && source "$HOME/.zshrc.local"

command -v fnm >/dev/null 2>&1 && eval "$(fnm env --use-on-cd --shell zsh)"
export PATH="$HOME/.local/bin:$PATH"
[[ -d "$HOME/.opencode/bin" ]] && export PATH="$HOME/.opencode/bin:$PATH"

fpath=("${XDG_DATA_HOME:-$HOME/.local/share}/zsh/site-functions" $fpath)
