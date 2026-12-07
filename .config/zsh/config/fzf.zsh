# FZF default options & preview
# Unified preview: directories -> tree, files -> bat
FZF_PREVIEW="--preview '${XDG_CONFIG_HOME:-$HOME/.config}/fzf/preview.sh {}'"
export FZF_DEFAULT_OPTS_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/fzf/config"

# Ctrl+T options: multi-select + open selected files in the current editor.
export FZF_CTRL_T_OPTS="$FZF_PREVIEW \
--multi \
--bind 'ctrl-o:execute(\${EDITOR:-nvim} {+})+abort'"

# Alt+C options: directory preview
export FZF_ALT_C_OPTS="$FZF_PREVIEW"

# Ctrl+R options: reverse history search with inline info
export FZF_CTRL_R_OPTS="\
--height ${FZF_TMUX_HEIGHT:-50%} \
--reverse \
--scheme=history \
--exact \
--ansi \
--inline-info"

# FZF initialization
_fzf_init() {
	emulate -L zsh
	(( $+commands[fzf] )) || return
	local init
	init="$(fzf --zsh 2>/dev/null)" || return
	eval "$init" || return
	unfunction _fzf_init
}

# Lazy load Ctrl+R history search.
# Use fzf's widget so multi-line history is restored with newlines intact
# (fc -l / LBUFFER assignment flattens them to spaces).
_fzf_history_lazy() {
	(( $+functions[_fzf_init] )) && _fzf_init
	if (( $+widgets[fzf-history-widget] )); then
		zle fzf-history-widget
	else
		zle .history-incremental-search-backward
	fi
}
zle -N _fzf_history_lazy
bindkey '^R' _fzf_history_lazy

# Lazy load Ctrl+T file finder
_fzf_file_widget_lazy() {
	(( $+functions[_fzf_init] )) && _fzf_init
	if (( $+widgets[fzf-file-widget] )); then
		zle fzf-file-widget
	else
		zle .transpose-chars
	fi
}
zle -N _fzf_file_widget_lazy
bindkey '^T' _fzf_file_widget_lazy

# Lazy load Alt+C directory finder
_fzf_cd_widget_lazy() {
	(( $+functions[_fzf_init] )) && _fzf_init
	if (( $+widgets[fzf-cd-widget] )); then
		zle fzf-cd-widget
	else
		zle .capitalize-word
	fi
}
zle -N _fzf_cd_widget_lazy
bindkey '^[c' _fzf_cd_widget_lazy

# Lazy git-fzf integration
# Override git command to source fzf-git only when git is used
git() {
	unfunction git
	local fzf_git="${XDG_CONFIG_HOME}/fzf-git/fzf-git.sh"
	[[ -f "$fzf_git" ]] && source "$fzf_git" 2>/dev/null
	command git "$@"
}

# FZF SSH quick connect
fzf_ssh() {
	emulate -L zsh
	local host
	[[ -r ~/.ssh/config ]] || return
	host=$(awk 'tolower($1) == "host" {
		for (i = 2; i <= NF && $i !~ /^#/; i++)
			if ($i !~ /[*?!]/) print $i
	}' ~/.ssh/config | fzf --preview 'dig {} +short; ping -c1 {} 2>/dev/null | head -1') || return
	[[ -n $host ]] && ssh -- "$host"
}

# FZF process killer
fkill() {
	emulate -L zsh
	local pid
	if [[ $UID -ne 0 ]]; then
		pid=$(ps -U "$UID" -o pid=,comm= | fzf -m | awk '{print $1}')
	else
		pid=$(ps -ef | awk 'NR>1 {print $2, $8}' | fzf -m | awk '{print $1}')
	fi

	[[ -n $pid ]] && kill -"${1:-TERM}" -- ${(f)pid}
}
