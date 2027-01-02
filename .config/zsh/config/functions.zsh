# Drop plugin aliases with these names so this file's functions/aliases win.
# (zsh aliases shadow functions; deferred OMZ plugins load after the first source.)
() {
	local n
	for n in y extract tar-cwd port myip pingmap weather uvi nai kai kla klap klaf \
		cat ll l la ls scan_image password_gen mdcd mdtmpcd kpf ksd kgpv ki
	do
		unalias "$n" 2>/dev/null
	done
}

# Colors
autoload -Uz colors && colors

C_RED=${fg[red]}
C_GREEN=${fg[green]}
C_YELLOW=${fg[yellow]}
C_CYAN=${fg[cyan]}
C_NC=${reset_color}

brewup() {
	local token
	token=$(gh auth token) || return
	HOMEBREW_GITHUB_API_TOKEN=$token brew update &&
		HOMEBREW_GITHUB_API_TOKEN=$token brew upgrade
}

# open yazi either at the given directory or at the one zoxide suggests.
# On exit, cd into whatever directory yazi was in when you quit.
y() {
	local cwd target dir
	cwd=$(mktemp) || return
	{
		if [[ -n $1 ]]; then
			if [[ -d $1 ]]; then
				target=$1
			else
				target=$(zoxide query -- "$1") || return
			fi
		fi

		yazi ${target:+"$target"} --cwd-file="$cwd" || return
		dir=$(<"$cwd")
		if [[ -n $dir && $dir != "$PWD" ]]; then
			builtin cd -- "$dir"
		fi
	} always {
		rm -f -- "$cwd"
	}
}

# Extract one or more archive files based on their extension
# (format list adapted from https://github.com/xvoland/Extract)
extract() {
	if [[ "$1" == "help" || "$1" == "-h" || -z "$1" ]]; then
		echo "${C_CYAN}📦 extract${C_NC}: Universal archive extractor (supports multiple files)."
		echo "Usage: ${C_YELLOW}extract <archive> [archive...]${C_NC}"
		return 0
	fi

	local file archive mnt rc=0
	for file in "$@"; do
		if [[ ! -f "$file" ]]; then
			print -ru2 -- "${C_RED}❌ '$file' is not a valid file.${C_NC}"
			rc=1
			continue
		fi

		print -r -- "${C_CYAN}Extracting '$file'...${C_NC}"
		# Some extractors don't support --. Keep relative paths from looking like options.
		archive=$file
		[[ $archive == /* ]] || archive=./$archive
		# Compound tar suffixes must precede their single-compression counterparts
		case "$file" in
			*.tar.lz4)   tar --use-compress-program=lz4 -xvf "$archive" ;;
			*.tar.br)    tar --use-compress-program=brotli -xvf "$archive" ;;
			*.tar.zst)   tar --use-compress-program=zstd -xvf "$archive" ;;
			*.tar|*.tar.bz2|*.tar.gz|*.tar.xz|*.tbz2|*.tgz|*.txz|*.cbt)
			             tar -xvf "$archive" ;;
			*.bz2)       bunzip2 -k "$archive" ;;
			*.gz)        gunzip -k "$archive" ;;
			*.xz)        unxz -k "$archive" ;;
			*.lzma)      unlzma -k "$archive" ;;
			*.lz4)       lz4 -d -k "$archive" ;;
			*.zst)       zstd -d "$archive" ;;
			*.Z)         gunzip -k "$archive" ;;
			*.rar|*.cbr) unrar x -ad "$archive" ;;
			*.zip|*.cbz|*.epub)
			             unzip "$archive" ;;
			*.7z|*.apk|*.arj|*.cab|*.cb7|*.chm|*.deb|*.iso|*.lzh|*.msi|*.pkg|*.rpm|*.udf|*.wim|*.xar|*.vhd)
			             7z x "$archive" ;;
			*.exe)       cabextract "$archive" ;;
			*.cpio)      cpio -id <"$archive" ;;
			*.ace|*.cba) unace x "$archive" ;;
			*.zpaq)      zpaq x "$archive" ;;
			*.arc)       arc e "$archive" ;;
			*.dmg)
				mnt=$(mktemp -d) && hdiutil attach "$archive" -mountpoint "$mnt" &&
					echo "Mounted at ${C_YELLOW}$mnt${C_NC} (detach with: hdiutil detach \"$mnt\")"
				;;
			*)
				print -ru2 -- "${C_RED}❌ '$file' cannot be extracted via extract().${C_NC}"
				rc=1
				continue
				;;
		esac || { print -ru2 -- "${C_RED}❌ Failed to extract '$file'.${C_NC}"; rc=1; }
	done

	(( rc == 0 )) && echo "${C_GREEN}✅ Extraction complete!${C_NC}"
	return $rc
}

# Tar the current directory into the parent folder as a .tgz.
# Keeps the directory name as the archive root; includes .git and other
# hidden paths except clearly non-portable dependency/cache dirs.
tar-cwd() {
	if [[ "$1" == "help" || "$1" == "-h" ]]; then
		echo "${C_CYAN}📦 tar-cwd${C_NC}: Archive the current directory into the parent folder."
		echo "Usage: ${C_YELLOW}tar-cwd${C_NC}"
		echo "Skips: .venv, node_modules, and similar dependency/cache dirs."
		echo "Includes: .git and vendor."
		echo "In ~/projects/quark8s, also skips Cargo target directories and service binaries."
		return 0
	fi

	local dir_name parent archive
	dir_name=${PWD:t}
	parent=${PWD:h}

	if [[ -z "$dir_name" || "$dir_name" == "/" || "$parent" == "$PWD" ]]; then
		echo "${C_RED}❌ Cannot archive from filesystem root.${C_NC}"
		return 1
	fi

	archive="$parent/${dir_name}.tgz"

	local -a excludes=(
		--exclude='.venv'
		--exclude='venv'
		--exclude='node_modules'
		--exclude='__pycache__'
		--exclude='.pytest_cache'
		--exclude='.mypy_cache'
		--exclude='.ruff_cache'
		--exclude='.tox'
		--exclude='.eggs'
		--exclude='*.egg-info'
		--exclude='__pypackages__'
		--exclude='.direnv'
		--exclude='.npm'
		--exclude='.yarn'
		--exclude='.pnpm-store'
		--exclude='.turbo'
		--exclude='.next'
		--exclude='.nuxt'
		--exclude='.parcel-cache'
		--exclude='.bundle'
		--exclude='.gradle'
	)

	if [[ "${PWD:A}" == "${HOME:A}/projects/quark8s" ]]; then
		excludes+=(
			--exclude='target'
			--exclude="$dir_name/services/bedrock-finops-proxy/bedrock-finops-proxy"
			--exclude="$dir_name/services/github-credential-provider/github-credential-provider"
			--exclude="$dir_name/services/workspace-gateway/workspace-gateway"
		)
	fi

	echo "${C_CYAN}Archiving ${C_YELLOW}${dir_name}${C_CYAN} → ${C_YELLOW}${archive}${C_NC}"
	if tar -czvf "$archive" \
		"${excludes[@]}" \
		-C "$parent" -- "$dir_name"
	then
		local size
		size=$(du -h "$archive" | cut -f1)
		echo "${C_GREEN}✅ Created ${archive} (${size})${C_NC}"
	else
		rm -f -- "$archive"
		echo "${C_RED}❌ Failed to create archive.${C_NC}"
		return 1
	fi
}

# Find folders by name under the current directory and show each one's
# last commit and last edited file.
#   find-last-edit src
#   find-last-edit -a config   (also search hidden folders, ~/Library, etc.)
find-last-edit() {
	"$ZDOTDIR/scripts/find_last_edit.py" "$@"
}

# Inspect a port and optionally terminate the process using it
port() {
	if [[ "$1" == "help" || "$1" == "-h" || -z "$1" ]]; then
		echo "${C_CYAN}🔌 port${C_NC}: See what's running on a port and optionally kill it."
		echo "Usage: ${C_YELLOW}port <number> [kill]${C_NC}"
		echo "Examples:"
		echo "  port 8080       (Views processes on port 8080)"
		echo "  port 3000 kill  (Kills the process running on port 3000)"
		return 0
	fi

	local target_port=$1
	if [[ $target_port != <1-65535> ]]; then
		print -ru2 -- "port: expected a port number from 1 to 65535"
		return 2
	fi
	if [[ "$2" == "kill" ]]; then
		local pids
		pids=$(lsof -nP -t -iTCP:"$target_port" -sTCP:LISTEN)
		if [[ -z $pids ]]; then
			print -r -- "No TCP listeners found on port $target_port."
			return 1
		fi
		kill -TERM -- ${(f)pids} || return
		print -r -- "Sent SIGTERM to TCP listeners on port $target_port."
	else
		echo "${C_CYAN}Processes using port $target_port:${C_NC}"
		lsof -nP -i :"$target_port" || echo "${C_YELLOW}No active processes on this port.${C_NC}"
	fi
}

# Display local, public, and approximate geolocation information for your IP
myip() {
	if [[ "$1" == "help" || "$1" == "-h" ]]; then
		echo "${C_CYAN}🌐 myip${C_NC}: Fetches your networking info."
		echo "Usage: ${C_YELLOW}myip${C_NC}"
		return 0
	fi

	echo "${C_CYAN}Fetching IP details...${C_NC}"
	local local_ip
	if [[ "$OSTYPE" == darwin* ]]; then
		local_ip=$(route -n get default 2>/dev/null | awk '/interface:/{print $2}' | xargs ipconfig getifaddr 2>/dev/null)
	else
		local_ip=$(ip -4 -o route get 1 2>/dev/null | awk '{for (i = 1; i < NF; i++) if ($i == "src") {print $(i+1); exit}}')
	fi
	[[ -z "$local_ip" ]] && local_ip="127.0.0.1"
	local public_ip=$(curl -fsS --max-time 10 https://ifconfig.me)
	local geo_info=$(curl -fsS --max-time 10 "https://ipinfo.io/${public_ip}/city")
	local country_info=$(curl -fsS --max-time 10 "https://ipinfo.io/${public_ip}/country")

	echo "🏠 ${C_YELLOW}Local IP:${C_NC}  $local_ip"
	echo "🌍 ${C_YELLOW}Public IP:${C_NC} $public_ip"
	echo "📍 ${C_YELLOW}Location:${C_NC}  $geo_info, $country_info"
}

# Measure HTTP request timing and connection latency for a URL
pingmap() {
	if [[ "$1" == "help" || "$1" == "-h" || -z "$1" ]]; then
		echo "${C_CYAN}📍 pingmap${C_NC}: Detailed connection latency breakdown."
		echo "Usage: ${C_YELLOW}pingmap <url> ${C_NC}"
		echo "Example: pingmap google.com"
		return 0
	fi

	local url="$1"

	# Prepend https:// when the URL has no scheme
	[[ $url != (http|https)://* ]] && url="https://$url"

	echo "${C_CYAN}Mapping network route to: $url${C_NC}"
	echo "----------------------------------------"
	curl -w "  HTTP Status   : %{http_code}\n  DNS Lookup    : %{time_namelookup}s\n  TCP Connect   : %{time_connect}s\n  TLS Handshake : %{time_appconnect}s\n  Pre-Transfer  : %{time_pretransfer}s\n  First Byte    : %{time_starttransfer}s\n----------------------------------------\n  ${C_GREEN}Total Time    : %{time_total}s${C_NC}\n\n" -o /dev/null -s "$url"
}

# Fetch terminal weather and forecast information with optional display formats
weather() {
	if [[ "$1" == "help" || "$1" == "-h" ]]; then
		echo "${C_CYAN}☁️  weather${C_NC}: Advanced terminal weather and forecast."
		echo "Usage: ${C_YELLOW}weather [options] [location]${C_NC}"
		echo ""
		echo "Options:"
		echo "  ${C_YELLOW}-s, --short${C_NC}    Single-line compact format (Temp & Condition)"
		echo "  ${C_YELLOW}-o, --oneline${C_NC}  Rich single-line format (Temp, Wind, Humidity)"
		echo "  ${C_YELLOW}-f, --forecast${C_NC} Detailed visual graph forecast"
		echo "  ${C_YELLOW}-m, --moon${C_NC}    Show current moon phase"
		echo ""
		echo "Examples:"
		echo "  weather London          (Default 3-day text forecast)"
		echo "  weather -o New York     (One-line rich weather)"
		echo "  weather -f              (Detailed forecast for your current IP)"
		return 0
	fi

	local format="" arg
	local args=()

	for arg in "$@"; do
		case "$arg" in
			-s|--short) format="?format=3" ;;
			-o|--oneline) format="?format=4" ;;
			-f|--forecast) format="?format=v2" ;;
			-m|--moon) format="?Moon" ;;
			-*)
				echo "${C_RED}❌ Unknown option: $arg${C_NC}"
				echo "Run ${C_YELLOW}weather -h${C_NC} for usage."
				return 1
				;;
			*) args+=("$arg") ;;
		esac
	done

	local loc="${args[*]}"
	loc="${loc// /+}"

	echo "${C_CYAN}Fetching weather data...${C_NC}"
	curl -fsS --max-time 10 "https://wttr.in/${loc}${format}"
}

uvi() {
	if [[ ! -f pyproject.toml && ! -f requirements.txt && ! -f requirements-dev.txt ]]; then
		print -ru2 -- "No requirements file found"
		return 1
	fi

	if [[ -f pyproject.toml ]]; then
		UV_PROJECT_ENVIRONMENT="$PWD/.venv" uv sync --all-extras --inexact || return
	else
		local requirements=requirements.txt
		[[ -f $requirements ]] || requirements=requirements-dev.txt
		if [[ ! -d .venv ]]; then
			uv venv .venv || return
		fi
		uv pip install --python .venv/bin/python -r "$requirements" || return
	fi
	source .venv/bin/activate
}
nai() {
  helm template kubecost-nightly --repo https://kubecost.github.io/nightly-helm-chart kubecost \
  --set networkCosts.enabled=true \
  --set clusterController.enabled=true \
  --set global.platforms.cicd.skipSanityChecks=true \
    "$@" \
    --skip-tests | yq -r ".. | .image? | select(. != null)" | sort -u
}

# kubecost all images
kai() {
  helm template kubecost-ga --repo https://kubecost.github.io/kubecost kubecost \
    "$@" \
    --skip-tests | yq -r ".. | .image? | select(. != null)" | sort -u
}
kla() {
  if [[ -n $(kubectl get pods -l app=aggregator -o name 2>/dev/null) ]]; then
    kubectl logs -l app=aggregator -c aggregator --tail=-1
  else
    kubectl logs -l app=cost-analyzer -c aggregator --tail=-1
  fi
}
klap() {
  if [[ -n $(kubectl get pods -l app=aggregator -o name 2>/dev/null) ]]; then
    kubectl logs -l app=aggregator -c aggregator --previous
  else
    kubectl logs -l app=cost-analyzer -c aggregator --previous
  fi
}
klaf() {
  if [[ -n $(kubectl get pods -l app=aggregator -o name 2>/dev/null) ]]; then
    kubectl logs -l app=aggregator -c aggregator --tail=-1 --follow
  else
    kubectl logs -l app=cost-analyzer -c aggregator --tail=-1 --follow
  fi
}
cat() {
  if (( $+commands[bat] )) && [[ -t 1 && $# -gt 0 && "$1" != -* ]]; then
    bat --plain --paging=never "$@"
  else
    command cat "$@"
  fi
}
if [ "$(command -v eza)" ]; then
  alias ll='eza -l --color auto --icons -a -s type'
  alias l='eza --color auto --icons -a -s type'
  alias la='ll'
  alias ls='eza -G  --color auto --icons -a -s type'
fi
scan_image() {
    emulate -L zsh

    local image="$1"
    local image_type="${2:-unknown}"

    if [[ -z "$image" ]]; then
      echo "Usage: scan_image <image> [image_type]" >&2
      return 2
    fi

    echo "Scanning $image_type image: $image"

    local tmpdir raw temp_result temp_combined
    tmpdir=$(mktemp -d) || return 1
    {
      raw="$tmpdir/trivy.json"
      temp_result="$tmpdir/result.json"
      temp_combined="$tmpdir/combined.json"

      command trivy image --quiet --format json --exit-code 0 --ignore-unfixed \
        --severity CRITICAL,HIGH,MEDIUM,LOW "$image" > "$raw" || return

      # Keep ANSI color codes out of the saved JSON.
      command jq -M --arg img "$image" --arg type "$image_type" '
        {
          "image": $img,
          "type": $type,
          "base_vulnerabilities": (
            [
              (.Results // [])[] |
              select(.Class == "os-pkgs") |
              .Vulnerabilities // []
            ] | flatten |
            group_by(.Severity) |
            map({
              severity: .[0].Severity,
              count: length,
              vulnerabilities: map({
                id: .VulnerabilityID,
                package: .PkgName,
                version: .InstalledVersion
              })
            })
          ),
          "binary_vulnerabilities": (
            [
              (.Results // [])[] |
              select(.Class == "lang-pkgs") |
              .Vulnerabilities // []
            ] | flatten |
            group_by(.Severity) |
            map({
              severity: .[0].Severity,
              count: length,
              vulnerabilities: map({
                id: .VulnerabilityID,
                package: .PkgName,
                version: .InstalledVersion
              })
            })
          )
        }' "$raw" > "$temp_result" || {
          echo "Error: failed to parse trivy JSON for $image" >&2
          return 1
        }

      [[ -f scan_results.json ]] || echo "[]" > scan_results.json

      command jq -M -s '.[0] + [.[1]]' scan_results.json "$temp_result" > "$temp_combined" || return
      mv "$temp_combined" scan_results.json && echo "Scan results updated in scan_results.json"
    } always {
      rm -rf -- "$tmpdir"
    }
  }
password_gen() {
	local str
	while true; do
		str=$(LC_ALL=C tr -dc 'a-zA-Z0-9_' < /dev/urandom | head -c 16)
		if [[ "$str" == *_* && "$str" != _* && "$str" != *_ ]]; then
			echo "$str"
			break
		fi
	done
}
### Make a directory and cd into it, parents included.
###   mdcd ~/src/new/project
### https://github.com/mattmc3/zephyr/blob/main/functions/mkcd
mdcd() {
  emulate -L zsh

  [[ -n "${1:-}" ]] || { print -ru2 -- "mdcd: expecting a directory argument"; return 1 }
  mkdir -p -- "$1" && builtin cd -- "$1"
}
mdtmpcd() {
  emulate -L zsh

  # The template is spelled out because GNU and BSD mktemp disagree about -t.
  local dir tmp=${${TMPDIR:-/tmp}%/}
  dir=$(mktemp -d "$tmp/${1:-tmp}.XXXXXXXX") || return 1
  builtin cd -- "$dir" && print -r -- "$PWD"
}

if (( $+commands[kubectl] && $+commands[kubectl-images] )); then
  alias ki="kubectl images"
fi

if [[ -f ~/git/utils-python/orchestrator-info-rich.py ]]; then
  alias orch="~/git/utils-python/orchestrator-info-rich.py"
fi

if [[ -f ~/git/utils-python/epoch-converter.py ]]; then
  alias ep="~/git/utils-python/epoch-converter.py"
fi

if [ "$commands[kubectx]" ]; then
  alias kn='kubens'
  alias kx='kubectx'
fi

pypi_lookup() {
  curl -fsS "https://pypi.org/pypi/${1:?usage: pypi_lookup <package>}/json" | jq -r .info.version
}

# Sign in an AWS profile. credsd SSO opens the device page with the code filled in;
# profiles with op_otp_item get their MFA code from 1Password.
#   aws-sso-helper --profile data-science-admin
# Only defined on machines that have the script, which lives in another project.
if [[ -f ~/.aws/aws_sso_helper.py ]]; then
  aws-sso-helper() {
    ~/.aws/aws_sso_helper.py "$@"
  }
fi
