# Plugins that track their default branch instead of stable semver tags.
# gitstatus tags are for gitstatusd binary releases; upstream recommends master.
typeset -ga ZSH_PLUGIN_BRANCH_TRACK=(gitstatus)

# Return the highest stable semver tag (e.g. v1.3.0, 1.12.0) from a remote URL
# or configured remote name, ignoring prereleases (-rc, -beta, etc.).
# Exit codes: 0 = tag found, 1 = reachable but no stable tag, 2 = remote error.
_plugin-latest-tag() {
	emulate -L zsh
	local target=$1 repo_dir=${2:-}
	local -a cmd=(git)
	[[ -n $repo_dir ]] && cmd+=(-C "$repo_dir")
	local out
	out=$("${cmd[@]}" ls-remote --tags --refs --sort=-v:refname "$target" 2>/dev/null) || return 2
	local sha ref tag
	while IFS=$'\t' read -r sha ref; do
		tag=${ref#refs/tags/}
		if [[ $tag =~ '^v?[0-9]+\.[0-9]+(\.[0-9]+)?$' ]]; then
			print -r -- "$tag"
			return 0
		fi
	done <<< "$out"
	return 1
}

# Clone a plugin on first use (if missing)
plugin-path() {
	emulate -L zsh

	# Validate arguments
	(($# >= 2)) || {
		print -u2 -P "%F{red}usage: plugin-path <owner> <repo> %f"
		return 1
	}

	local owner=$1
	local repo=$2
	local dir="$ZSH_PLUGIN_DIR/$repo"

	# Clone the plugin if it's not installed
	if [[ ! -d "$dir" ]]; then
		mkdir -p "$ZSH_PLUGIN_DIR" || return 1
		print -u2 -P "→ ${(r:29:)repo} %F{cyan}installing...%f"

		local url="https://github.com/$owner/$repo"
		local tag=""
		if (( ! ${ZSH_PLUGIN_BRANCH_TRACK[(Ie)$repo]} )); then
			tag=$(_plugin-latest-tag "$url") || tag=""
		fi

		local -a clone_args=(clone --depth=1 --quiet)
		[[ -n $tag ]] && clone_args+=(--branch "$tag")
		if ! git -c advice.detachedHead=false "${clone_args[@]}" "$url" "$dir"; then
			rm -rf "$dir"
			print -u2 -P "→ ${(r:29:)repo} %F{red}✗ clone failed%f"
			return 1
		fi
		print -u2 -P "→ ${(r:29:)repo} %F{green}✓ installed${tag:+ ($tag)}%f"
	fi

	# Prefer the conventional entry points
	local entry
	for entry in \
		"$dir/$repo.plugin.zsh" \
		"$dir"/*.plugin.zsh(N) \
		"$dir/$repo.zsh"; do
		[[ -r $entry ]] && {
			print -r -- $entry
			return 0
		}
	done

	# Last resort: only if there is exactly one *.zsh in the root
	local -a candidates=("$dir"/*.zsh(N))
	if (( $#candidates == 1 )) && [[ -r $candidates[1] ]]; then
		print -r -- $candidates[1]
		return 0
	fi

	print -u2 -P "→ ${(r:29:)repo} %F{red}✗ missing plugin entry%f ($dir)"
	return 1
}

# Clone and build zsh-patina. Activation stays deferred so the daemon
# is not started on the first prompt.
load-zsh-patina() {
	emulate -L zsh
	local name=zsh-patina
	local dir="$ZSH_PLUGIN_DIR/$name"

	# Clone on first use
	if [[ ! -d "$dir" ]]; then
		print -u2 -P "→ ${(r:29:)name} %F{cyan}installing...%f"
		local url="https://github.com/michel-kraemer/zsh-patina.git"
		local tag=""
		if (( ! ${ZSH_PLUGIN_BRANCH_TRACK[(Ie)$name]} )); then
			tag=$(_plugin-latest-tag "$url") || tag=""
		fi
		local -a clone_args=(clone --depth=1 --quiet)
		[[ -n $tag ]] && clone_args+=(--branch "$tag")
		if ! git -c advice.detachedHead=false "${clone_args[@]}" "$url" "$dir"; then
			rm -rf "$dir"
			print -u2 -P "→ ${(r:29:)name} %F{red}✗ clone failed%f"
			return 1
		fi
		print -u2 -P "→ ${(r:29:)name} %F{green}✓ installed${tag:+ ($tag)}%f"
	fi

	# Build the binary if it is missing
	if [[ ! -x $ZSH_PATINA_PATH ]]; then
		if ! (( $+commands[cargo] )); then
			print -u2 -P "→ ${(r:29:)name} %F{yellow}⚠ cargo is missing%f"
			print -u2 -P "  Install Rust from https://rustup.rs and then run:"
			print -u2 -P "  (cd $dir && cargo build --release)"
			return 1
		fi

		print -u2 -P "→ ${(r:29:)name} %F{cyan}building...%f"
		if ! (cd "$dir" && env -u CARGO_TARGET_DIR cargo build --release --quiet); then
			print -u2 -P "→ ${(r:29:)name} %F{red}✗ build failed%f"
			return 1
		fi
		git -C "$dir" rev-parse HEAD > "$dir/target/release/.built-rev" 2>/dev/null
		print -u2 -P "→ ${(r:29:)name} %F{green}✓ built%f"
	fi

	# Final sanity check
	if [[ ! -x $ZSH_PATINA_PATH ]]; then
		print -u2 -P "→ ${(r:29:)name} %F{red}✗ binary not found at $ZSH_PATINA_PATH%f"
		return 1
	fi
}

# Update all installed plugin repositories in parallel
update-plugin() {
	emulate -L zsh
	setopt localoptions nomonitor nobgnice

	local -a plugins=("$ZSH_PLUGIN_DIR"/*(/N))
	(( $#plugins )) || {
		print -P "%F{yellow}No plugins found in $ZSH_PLUGIN_DIR%f"
		return 0
	}

	print -P "%F{cyan}Updating ${#plugins} plugins...%f"

	local dir name
	for dir in $plugins; do
		[[ -d "$dir/.git" ]] || continue
		name=${dir:t}

		(
			local old new tag="" rc=1
			old=$(git -C "$dir" rev-parse HEAD 2>/dev/null) || {
				print -P "⎔ ${(r:29:)name} %F{red}✗ not a valid git repo%f"
				exit 1
			}

			if (( ! ${ZSH_PLUGIN_BRANCH_TRACK[(Ie)$name]} )); then
				tag=$(_plugin-latest-tag origin "$dir")
				rc=$?
				if (( rc == 2 )); then
					print -P "⎔ ${(r:29:)name} %F{red}✗ fetch failed%f"
					exit 1
				fi
			fi

			if [[ -n $tag ]]; then
				# Track latest stable semver release tag; skip fetch if already on it.
				local tag_commit
				tag_commit=$(git -C "$dir" rev-parse --verify --quiet "refs/tags/$tag^{commit}")
				if [[ -n $tag_commit && $old == $tag_commit ]]; then
					new=$old
				else
					# Preserve local edits or unpushed commits before switching tags.
					if [[ -n $(git -C "$dir" status --porcelain 2>/dev/null) ]]; then
						print -P "⎔ ${(r:29:)name} %F{red}✗ local changes%f"
						exit 1
					fi
					if git -C "$dir" symbolic-ref --quiet HEAD >/dev/null 2>&1; then
						local ahead
						ahead=$(git -C "$dir" rev-list --count "@{u}..HEAD" 2>/dev/null) || ahead=0
						if (( ahead > 0 )); then
							print -P "⎔ ${(r:29:)name} %F{red}✗ local commits%f"
							exit 1
						fi
					fi
					if [[ -z $tag_commit ]] && ! git -C "$dir" fetch --depth=1 --quiet origin "refs/tags/${tag}:refs/tags/${tag}" 2>/dev/null; then
						print -P "⎔ ${(r:29:)name} %F{red}✗ fetch failed%f"
						exit 1
					fi
					if ! git -C "$dir" -c advice.detachedHead=false checkout --quiet --detach "refs/tags/${tag}" 2>/dev/null; then
						print -P "⎔ ${(r:29:)name} %F{red}✗ update failed%f"
						exit 1
					fi
					new=$(git -C "$dir" rev-parse HEAD)
				fi
			else
				if ! git -C "$dir" fetch --quiet origin 2>/dev/null; then
					print -P "⎔ ${(r:29:)name} %F{red}✗ fetch failed%f"
					exit 1
				fi

				# Preserve local changes if the clone cannot fast-forward.
				if ! git -C "$dir" merge --ff-only --quiet FETCH_HEAD 2>/dev/null; then
					print -P "⎔ ${(r:29:)name} %F{red}✗ update failed%f"
					exit 1
				fi
				new=$(git -C "$dir" rev-parse HEAD)
			fi

			local label=${tag:+ ($tag)}
			local needs_build=0
			if [[ $name == zsh-patina ]]; then
				local built_rev=""
				[[ -r "$dir/target/release/.built-rev" ]] &&
					read -r built_rev < "$dir/target/release/.built-rev"
				if [[ $old != $new || ! -x $ZSH_PATINA_PATH || $built_rev != $new ]]; then
					needs_build=1
				fi
			fi

			if [[ $old == $new && $needs_build == 0 ]]; then
				print -P "⎔ ${(r:29:)name} %F{8}○ already up to date${label}%f"
			elif [[ $name != zsh-patina ]]; then
				print -P "⎔ ${(r:29:)name} %F{green}✓ updated${label}%f"
			elif ! (( $+commands[cargo] )); then
				if [[ $old == $new ]]; then
					print -P "⎔ ${(r:29:)name} %F{yellow}⚠ up to date${label}, but cargo is missing%f"
				else
					print -P "⎔ ${(r:29:)name} %F{yellow}⚠ updated${label}, but cargo is missing%f"
				fi
			elif (cd "$dir" && env -u CARGO_TARGET_DIR cargo build --release --quiet); then
				print -r -- "$new" > "$dir/target/release/.built-rev" 2>/dev/null
				if [[ $old == $new ]]; then
					print -P "⎔ ${(r:29:)name} %F{green}✓ rebuilt${label}%f"
				else
					print -P "⎔ ${(r:29:)name} %F{green}✓ updated & rebuilt${label}%f"
				fi
			else
				if [[ $old == $new ]]; then
					print -P "⎔ ${(r:29:)name} %F{yellow}⚠ up to date${label}, but rebuild failed%f"
				else
					print -P "⎔ ${(r:29:)name} %F{yellow}⚠ updated${label}, but rebuild failed%f"
				fi
			fi
		) &
	done
	wait

	print -P "%F{green}Done.%f"
}

# Check once per shell launch; the shared timestamp limits attempts to every 24h.
# A process lock prevents simultaneous terminals from starting duplicate updates
# and is released automatically if the worker exits or is interrupted.
update-plugins-daily() {
	emulate -L zsh
	unsetopt bgnice
	(
		zmodload zsh/datetime || exit 1
		zmodload zsh/system || exit 1
		local state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/zsh"
		local last=0
		mkdir -p "$state_dir" || exit 1
		: >> "$state_dir/plugin-update.lock"
		zsystem flock -t 0 "$state_dir/plugin-update.lock" || exit 0
		[[ -r "$state_dir/plugin-update.timestamp" ]] &&
			read -r last < "$state_dir/plugin-update.timestamp"
		[[ $last == <-> ]] || last=0
		(( EPOCHSECONDS - last >= 86400 )) || exit 0
		# Record attempts too, so offline terminals do not retry on every launch.
		print -r -- "$EPOCHSECONDS" > "$state_dir/plugin-update.timestamp"
		update-plugin > "$state_dir/plugin-update.log" 2>&1
	) </dev/null >/dev/null 2>&1 &!
}

# Install every plugin now
plugin-path romkatv gitstatus                       >/dev/null
plugin-path romkatv zsh-defer                       >/dev/null
plugin-path mattmc3 ez-compinit                     >/dev/null
plugin-path zsh-users zsh-completions               >/dev/null
plugin-path aloxaf fzf-tab                          >/dev/null
plugin-path zsh-users zsh-autosuggestions           >/dev/null
plugin-path zsh-users zsh-history-substring-search  >/dev/null

# Ensure zsh-patina is cloned + built early (so the binary is ready)
load-zsh-patina >/dev/null

# Load the critical ones immediately
source "$(plugin-path romkatv gitstatus)"
source "$(plugin-path romkatv zsh-defer)"

# Completions must exist before anything calls `compdef` (personal-config, OMZ snippets)
# Stock /bin/zsh omits Apple Silicon Homebrew; without this, `compdef _kubectl …`
# autoloads a function whose file is never on fpath.
typeset -gU fpath
fpath=(${HOMEBREW_PREFIX:-/opt/homebrew}/share/zsh/site-functions(/N) $fpath)
zstyle ':plugin:ez-compinit' 'use-cache' yes
source "$(plugin-path mattmc3 ez-compinit)"
source "$(plugin-path zsh-users zsh-completions)"
# keybinds.zsh binds Up/Down to these widgets; load before config modules run.
source "$(plugin-path zsh-users zsh-history-substring-search)"

# One deferred task: avoid five precmd + reset-prompt cycles.
# Patina is built above; activate it here, after the other ZLE plugins.
zsh-defer -c "
source \"$(plugin-path aloxaf fzf-tab)\"
source \"$(plugin-path zsh-users zsh-autosuggestions)\"
eval \"\$(\"$ZSH_PATINA_PATH\" activate)\"
if (( ! \$+functions[_zsh-patina] )); then
	eval \"\$(\"$ZSH_PATINA_PATH\" completion)\"
fi
update-plugins-daily
"
