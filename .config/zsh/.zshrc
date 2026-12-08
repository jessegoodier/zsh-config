# Enable zsh hook management
autoload -U add-zsh-hook
if [[ -t 0 ]]; then
	export GPG_TTY=$(tty)
fi

# Source plugins
source "$ZDOTDIR/plugins.zsh"

# Load modular configs
local -a configs=(prompt history keybinds completion aliases fzf functions)
for f in $configs; do
	[[ -r "$ZSH_CONFIG_DIR/$f.zsh" ]] && source "$ZSH_CONFIG_DIR/$f.zsh"
done

# Global tools from ~/.venv stay on PATH, but do not `activate` (that sets
# VIRTUAL_ENV and makes uv ignore a project .venv).
# -U drops duplicate entries when this file is sourced again.
typeset -U path
if [[ -d $HOME/.venv/bin ]]; then
	path=($HOME/.venv/bin $path)
fi

# Load personal overlay last (optional). Private secrets stay out of git.
[[ -r $ZDOTDIR/personal-config.zsh ]] && source "$ZDOTDIR/personal-config.zsh"
[[ -r $HOME/.zsh-config-private.zsh ]] && source "$HOME/.zsh-config-private.zsh"

# OMZ snippets and cloned plugins are zsh-defer'd, so they load after the
# first functions.zsh source and would win (aliases shadow functions).
# Re-apply after those tasks. Private overlay is not re-sourced here.
zsh-defer -c "[[ -r $ZSH_CONFIG_DIR/functions.zsh ]] && source $ZSH_CONFIG_DIR/functions.zsh"

if (( $+commands[zoxide] )); then
	unalias z zi 2>/dev/null
	eval "$(zoxide init zsh)"
fi

if [[ -d $HOME/.git-ai/bin ]]; then
	path=($HOME/.git-ai/bin $path)
fi

if [[ -d $HOME/.antigravity-ide/antigravity-ide/bin ]]; then
	path=($HOME/.antigravity-ide/antigravity-ide/bin $path)
fi

# Vite+ (https://viteplus.dev): PATH, vp wrapper, completions
[[ -r $XDG_CONFIG_HOME/vite-plus/env ]] && source "$XDG_CONFIG_HOME/vite-plus/env"

# Added by Kiro CLI
case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="${PATH:+$PATH:}$HOME/.local/bin" ;; esac

# T3 Code desktop app installs its `t3` CLI launcher here
if [[ -d $HOME/.t3/bin ]]; then
	path=($HOME/.t3/bin $path)
fi
