# Shared completion behavior (required for fzf-tab; override in the overlay if needed)
setopt COMPLETE_IN_WORD ALWAYS_TO_END AUTO_PARAM_SLASH PATH_DIRS
unsetopt MENU_COMPLETE LIST_BEEP

# AWS CLI's zsh completion is `complete -C aws_completer aws`, which compsys
# invokes as `_bash_complete`. ez-compinit persists that binding in zcompdump
# without loading bashcompinit, so tab fails with "command not found: _bash_complete".
autoload -Uz bashcompinit && bashcompinit

# clap-based CLIs (just) ship `_<cmd>`, which sources `<CMD>_COMPLETE=zsh <cmd>` to
# define _clap_dynamic_completer_<cmd> and rebind compdef to it. ez-compinit persists
# that rebinding in zcompdump, so new shells call the completer before `_<cmd>` has
# defined it: "command not found: _clap_dynamic_completer_just". Route it through
# `_<cmd>`, which defines the real completer (replacing this stub) and calls it.
for _clap_cmd in just; do
	functions[_clap_dynamic_completer_$_clap_cmd]="_$_clap_cmd \"\$@\""
done
unset _clap_cmd

zstyle ':completion:*:git-checkout:*' sort false
zstyle ':completion:*:descriptions' format '[%d]'
zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}
zstyle ':completion:*' menu no

# exact -> case/hyphen-insensitive -> separator-aware -> substring
zstyle ':completion:*' matcher-list \
	'' \
	'm:{[:lower:][:upper:]-_}={[:upper:][:lower:]_-}' \
	'r:|[._-]=* r:|=*' \
	'l:|=* r:|=*'

zstyle ':completion:*' completer _complete _ignored
zstyle ':completion:*' accept-exact '*(N)'
zstyle ':completion:*' accept-exact-dirs true
zstyle ':completion:*' squeeze-slashes true
zstyle ':completion:*' list-dirs-first true

# Match Ctrl-R: 50% popup; colors/border/margin come from FZF_DEFAULT_OPTS_FILE.
# fzf-tab appends fzf-flags last, so this overrides its candidate-count height.
zstyle ':fzf-tab:*' fzf-flags --height=${FZF_TMUX_HEIGHT:-50%}

# Homebrew completions live in $HOMEBREW_PREFIX/share/zsh/site-functions (fpath is
# set in .zshenv/plugins.zsh). ez-compinit caches the dump for 20h, so drop it after
# brew changes packages; the next prompt regenerates it and new completions appear.
brew() {
	command brew "$@" || return
	case $1 in
	install | reinstall | upgrade | uninstall | remove | rm | bundle | link | unlink | tap | untap | update)
		rm -f -- "${ZSH_COMPDUMP:-${XDG_CACHE_HOME:-$HOME/.cache}/zsh/zcompdump}"{,.zwc} 2>/dev/null
		(( $+functions[run-compinit] )) && run-compinit
		;;
	esac
}
