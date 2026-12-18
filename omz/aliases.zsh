# general stuff
# Tag and push the versions cz bump wrote on the default branch (git_tag_semver)
alias czt='git_tag_semver'
# Short-form DNS lookup honoring the search domain
alias digg='dig +short +search '
# Long listing
alias dir='ls -l'
# grep with color always enabled
alias grep='grep --color=auto'
# Join stdin lines into one pipe-delimited alternation
alias grepify=' tr -s "\n" "|" | sed "s/|$//"'
# Show shell history
alias h='history'
# IPv4 address per interface, loopback excluded, as a table
alias ip4="command ip -o -4 a | grep -v ': lo' | sed 's/[0-9]\+\:\s*//;s/\// \//' | column -t"
# kubectl
alias k=kubectl
# List all, long, with type indicators
alias l='ls -alF'
# List all, long
alias la='ls -la'
# List all, long, oldest modified first
alias lal='ls -altr'
# List only directories
alias ldir='ll -d */'
# Long listing
alias ll='ls -l'
# Long listing (typo guard)
alias ls-l='ls -l'
# Colorized ls with type indicators
alias ls='ls -F --color=auto'
# Long listing, oldest modified first
alias lt='ls -ltr'
# Long listing, oldest accessed first
alias lu='ls -ltur'
# ls (typo guard)
alias sl='ls'
# ⚠ ssh with host key checking disabled
alias sssh='ssh -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no'
# ⚠ scp with host key checking disabled
alias sscp='scp -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no'
# Convert whitespace-separated stdin into CSV
alias toCSV="awk 'BEGIN { OFS=\",\" } { \$1=\$1; print }'"

# git stuff
# List the open issues in the current GitHub repo (gh issue list)
alias ghil='gh issue list'
# List the open issues labeled needs-triage (gh issue list --label needs-triage)
alias ghilnt='gh issue list --label needs-triage'
# Watch a GitHub Actions run until it finishes (gh run watch)
alias ghrw='gh run watch'
# ⚠ Unstage and discard changes to the given paths
alias grsw='git restore --staged --worktree'
# ⚠ Commit without running the pre-commit hooks (git commit --no-verify)
alias gcnv='git commit --no-verify'

# date stuff
# Today as YYYY-MM-DD
alias d='date +%Y-%m-%d'
# Now as YYYY-MM-DD-HH:MM
alias dt='date +%Y-%m-%d-%H:%M'
# Today as YYYYMMDD
alias sd='date +%Y%m%d'
# Now as YYYYMMDD-HHMM
alias sdt='date +%Y%m%d-%H%M'

# zsh stuff
# Open nvim
alias n=nvim

# bat stuff
# bat with no decorations (plain output)
alias batp='bat --plain'

# just stuff
# Pick just recipes to run with fzf, each previewed (just --choose)
alias jc='just --choose'
