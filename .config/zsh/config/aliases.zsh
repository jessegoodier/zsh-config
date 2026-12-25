alias bob='bobide'
alias bobcli="${HOMEBREW_PREFIX}/bin/bob"
alias bobshell="${HOMEBREW_PREFIX}/bin/bob"
alias c=clear
alias cursor='cursor --classic'
alias deit='docker exec -i -t'
alias df='df -h'
alias ds='git diff --staged'
alias eks='eksctl get cluster'
alias ez='exec zsh'
alias fed="kgsec federated-store -oyaml|ksd"
alias fonts='fc-list : family | sort -u'
alias gccl='gcloud container clusters list 2>/dev/null'
alias grep='grep --color=auto'
alias gs='git status -s'
alias h='history 1'
alias hru='helm repo update'
alias httproute="kubectl get httproute"
alias httproutes="kubectl get httproute -A"
alias kd='kubectl describe'
alias kdelsts="kubectl delete sts"
alias kdpi="kubectl get pods -o jsonpath='{.items[*].spec.containers[*].image}' | tr -s '[[:space:]]' '\n' | sort -u"
alias kests='kubectl edit sts'
alias kg='kubectl get'
alias kgee='kubectl get events --sort-by=lastTimestamp --field-selector type!=Normal'
alias kgep='kubectl get endpointslices'
alias kgevents="kubectl get events --sort-by='.metadata.creationTimestamp'"
alias kgeventsw="kubectl get events --sort-by='.metadata.creationTimestamp' -w"
alias kgnol='kubectl get nodes --show-labels'
alias kgsts="kubectl get sts"
alias krrsts='kubectl rollout restart sts'
export BAT_PAGER='less -R'
export LESS='-R'
export PAGER=less
export LESS_TERMCAP_mb=$'\e[1;31m'
export LESS_TERMCAP_md=$'\e[1;36m'
export LESS_TERMCAP_me=$'\e[0m'
export LESS_TERMCAP_so=$'\e[01;33m'
export LESS_TERMCAP_se=$'\e[0m'
export LESS_TERMCAP_us=$'\e[1;32m'
export LESS_TERMCAP_ue=$'\e[0m'
unalias hin 2>/dev/null
unalias hun 2>/dev/null
unalias hup 2>/dev/null
alias md='mkdir -p'
alias pre-commit-all='pre-commit run --all-files'
alias sts='aws sts get-caller-identity'
alias ta='tmux attach'
alias ti='trivy image'
alias -- -='cd -'
alias tii='trivy image --ignore-unfixed --table-mode detailed'
alias tkill='tmux kill-server'
alias tks='tmux kill-session -t'
alias tl='tmux list-sessions'
alias tree='eza --tree --icons=auto'
alias whatsmyip='curl -s -X GET -4 https://ifconfig.co'
alias x='extract'
alias zr='exec zsh'
