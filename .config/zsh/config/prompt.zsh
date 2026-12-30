# The prompt answers four questions:
#   1. Where am I?                           → PATH_INFO
#   2. What Git context am I in?             → GIT_INFO (branch/tag/HEAD)
#   3. Is the repo in a notable state?       → 󰁅pull 󰁝push and 󰐕󰏫󰝒 counts
#   4. Did my last command fail?             → CMD_STATUS
#
# Overlay may set KUBE_INFO as an optional prefix; the core leaves it empty.
#
typeset -g PATH_INFO GIT_INFO KUBE_INFO CMD_STATUS
typeset -g _LAST_PWD
typeset -g _GITSTATUS_READY=0
setopt PROMPT_SUBST

# Start the daemon only once, after the shell is interactive
zsh-defer -c '
gitstatus_start -s -1 -u -1 -c -1 -d -1 -e "MY_PROMPT"
_GITSTATUS_READY=1
# Fire the first query asynchronously (no blocking)
gitstatus_query -t 0 -c _gitstatus_async_update "MY_PROMPT"
'

# Git prompt
# Example: 󰘬 main 󰁅3 󰁝2 [merge 󰀦1 󰀼2 󰐕4 󰏫5 󰝒1]
# main ⇡2 ⇣1
git_prompt() {
	emulate -L zsh
	[[ $VCS_STATUS_RESULT == ok-* ]] || return

	local ref
	if [[ -n $VCS_STATUS_LOCAL_BRANCH ]]; then
		ref=$VCS_STATUS_LOCAL_BRANCH
	elif [[ -n $VCS_STATUS_TAG ]]; then
		ref="#$VCS_STATUS_TAG"
	else
		ref="@${VCS_STATUS_COMMIT[1,7]}"
	fi
	(( $#ref > 32 )) && ref[13,-13]="…"

	local p="%F{green}󰘬 ${ref//\%/%%}%f"
	(( VCS_STATUS_COMMITS_BEHIND )) && p+=" %F{cyan}⇣${VCS_STATUS_COMMITS_BEHIND}%f"
	(( VCS_STATUS_COMMITS_AHEAD )) && p+=" %F{yellow}⇡${VCS_STATUS_COMMITS_AHEAD}%f"
	(( VCS_STATUS_PUSH_COMMITS_BEHIND )) && p+=" %F{cyan}⇠${VCS_STATUS_PUSH_COMMITS_BEHIND}%f"
	(( VCS_STATUS_PUSH_COMMITS_AHEAD )) && p+=" %F{yellow}⇢${VCS_STATUS_PUSH_COMMITS_AHEAD}%f"

	(( VCS_STATUS_STASHES )) && p+=" %F{cyan}[${VCS_STATUS_STASHES}stashes]%f"

	local -a segments
	[[ -n $VCS_STATUS_ACTION ]] && segments+=("action${VCS_STATUS_ACTION}")
	(( VCS_STATUS_NUM_CONFLICTED )) && segments+=("⇠conflicts${VCS_STATUS_NUM_CONFLICTED}")
	(( VCS_STATUS_NUM_STAGED + VCS_STATUS_NUM_UNSTAGED )) && segments+=("chngs:$((VCS_STATUS_NUM_STAGED + VCS_STATUS_NUM_UNSTAGED))")
	(( VCS_STATUS_NUM_UNTRACKED )) && segments+=("⇡${VCS_STATUS_NUM_UNTRACKED}")
	(( $#segments )) && p+=" %B%F{red}[${(j. .)segments}]%f%b"


	print -rn -- "$p"
}

_refresh_path_info() {
	# Only recalculate when something actually changed
	if [[ $PWD != ${_LAST_PWD-} ]]; then
		PATH_INFO=$(path_prompt)
		_LAST_PWD=$PWD
	fi
}

# Full path, replacing $HOME with ~
path_prompt() {
	local display_path=${(%):-%~}
	display_path=${display_path//[[:cntrl:]]/}
	print -rn -- "${display_path//\%/%%}"
}

# Called by gitstatus when the async result arrives
_gitstatus_async_update() {
	local old_git=$GIT_INFO old_path=$PATH_INFO
	GIT_INFO=$(git_prompt)
	_refresh_path_info
	# Only redraw if something visible changed
	if [[ $GIT_INFO != $old_git || $PATH_INFO != $old_path ]] && zle; then
		zle reset-prompt
	fi
}

precmd() {
	local st=$?
	CMD_STATUS=${${st:#0}:+%F{red}➜%f}
	CMD_STATUS=${CMD_STATUS:-%F{magenta}➜%f}

	# Pure async – never blocks the prompt
	if (( _GITSTATUS_READY )); then
		gitstatus_query -t 0 -c _gitstatus_async_update 'MY_PROMPT'
	fi

	# path updates on PWD or worktree change
	_refresh_path_info
}

PROMPT=$'\n%F{green}%m%f ${KUBE_INFO}%B%F{blue}${PATH_INFO}%f%b ${GIT_INFO}\n${CMD_STATUS} '
RPROMPT=
PROMPT_EOL_MARK='↩'

# --- Terminal title: (<app>) <cwd> <short-host> ---
# Standard OSC 0 sets the title in terminals that honor it. iTerm2 ignores
# those sequences (Allow Title Setting is off in the zsh-config profile), so
# Claude Code and Codex cannot replace it. The profile's custom window and
# tab titles use the same string, filled from the live job name plus user.cwd
# and user.host published here.
typeset -g _TITLE_HOST=${${HOST%%.*}//[[:cntrl:]]/}
typeset -ga _TITLE_B64_CHARS=({A..Z} {a..z} {0..9} + /)
typeset -g _TITLE_CWD= _TITLE_LAST_PWD= _ITERM_HOST_B64= _ITERM_CWD_B64=
typeset -gi _IS_ITERM=0
[[ ( ${TERM_PROGRAM-} == iTerm.app || ${LC_TERMINAL-} == iTerm2 ) && -z ${TMUX-} ]] && _IS_ITERM=1

_title_b64() {
	emulate -L zsh
	setopt nomultibyte
	local s=$1 out= c
	local -i i=1 n=${#s} b1 b2 b3
	while (( i <= n )); do
		c=$s[i]; b1=$(( #c ))
		if (( i + 1 <= n )); then c=$s[i+1]; b2=$(( #c )); else b2=0; fi
		if (( i + 2 <= n )); then c=$s[i+2]; b3=$(( #c )); else b3=0; fi
		out+=${_TITLE_B64_CHARS[(( (b1 >> 2) + 1 ))]}${_TITLE_B64_CHARS[(( (((b1 & 3) << 4) | (b2 >> 4)) + 1 ))]}
		(( i + 1 <= n )) && out+=${_TITLE_B64_CHARS[(( (((b2 & 15) << 2) | (b3 >> 6)) + 1 ))]} || out+="="
		(( i + 2 <= n )) && out+=${_TITLE_B64_CHARS[(( (b3 & 63) + 1 ))]} || out+="="
		(( i += 3 ))
	done
	REPLY=$out
}

(( _IS_ITERM )) && { _title_b64 "$_TITLE_HOST"; _ITERM_HOST_B64=$REPLY }

_refresh_title_cwd() {
	[[ $PWD == ${_TITLE_LAST_PWD-} ]] && return
	_TITLE_LAST_PWD=$PWD
	if [[ $PWD == $HOME ]]; then
		_TITLE_CWD='~'
	else
		_TITLE_CWD=${PWD:t}
		[[ -z $_TITLE_CWD ]] && _TITLE_CWD=/
	fi
	_TITLE_CWD=${_TITLE_CWD//[[:cntrl:]]/}
	if (( _IS_ITERM )); then
		_title_b64 "$_TITLE_CWD"
		_ITERM_CWD_B64=$REPLY
	fi
}

_term_title_job() {
	local spec=${1:-%+}
	{ REPLY=${jobtexts[$spec]-}; } 2>/dev/null
}

_term_title_cmd() {
	emulate -L zsh
	local -a words=(${(z)1})
	local w
	local -i expanded_job=0
	while (( $#words )); do
		w=$words[1]
		shift words
		case $w in
			*=* | '(' | '{' | '!' | sudo | command | builtin | exec | nocorrect | noglob | time | nohup | env)
				continue
				;;
			-*)
				continue
				;;
			fg)
				if (( ! expanded_job++ )); then
					_term_title_job "${words[1]-}"
					[[ -n $REPLY ]] && { words=(${(z)REPLY}); continue }
				fi
				;;
			%*)
				if (( ! expanded_job++ )); then
					_term_title_job "$w"
					[[ -n $REPLY ]] && { words=(${(z)REPLY}); continue }
				fi
				;;
		esac
		REPLY=${${w:t}//[[:cntrl:]]/}
		[[ -n $REPLY ]] || REPLY=zsh
		return
	done
	REPLY=zsh
}

_term_title_chpwd() {
	_refresh_title_cwd
	(( _IS_ITERM )) && [[ -t 1 && ${TERM-} != dumb ]] &&
		print -rn -- $'\e]1337;SetUserVar=cwd='${_ITERM_CWD_B64}$'\a'
}

_term_title_precmd() {
	[[ -t 1 && ${TERM-} != dumb ]] || return 0
	_refresh_title_cwd
	if (( _IS_ITERM )); then
		print -rn -- $'\e]1337;SetUserVar=cwd='${_ITERM_CWD_B64}$'\a\e]1337;SetUserVar=host='${_ITERM_HOST_B64}$'\a\e]0;(zsh) '${_TITLE_CWD}' '${_TITLE_HOST}$'\a'
	else
		print -rn -- $'\e]0;(zsh) '${_TITLE_CWD}' '${_TITLE_HOST}$'\a'
	fi
}

_term_title_preexec() {
	[[ -t 1 && ${TERM-} != dumb ]] || return 0
	_refresh_title_cwd
	_term_title_cmd "${2:-$1}"
	print -rn -- $'\e]0;('${REPLY}') '${_TITLE_CWD}' '${_TITLE_HOST}$'\a'
}

add-zsh-hook chpwd _term_title_chpwd
add-zsh-hook precmd _term_title_precmd
add-zsh-hook preexec _term_title_preexec
