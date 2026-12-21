# covers: omz/functions/_cheat_data omz/completions/_no_args
#
# ghrvf lists the open pull requests that wait for the user's review, on every
# Git host gh is logged in to, and gives the link of the one picked or checks it
# out where its repository is cloned. Nothing asks GitHub or the network: gh
# answers from $rv_data and logs its calls (_gh_stub), fzf picks the row and
# presses the key a check names (_fzf_stub), fd is a stand-in, and ssh one that
# only names the host it is asked about. clipcopy and open_command, which Oh
# My Zsh defines, are stand-ins that log what they are given.
local rv_home="$sandbox/home" rv_bin="$sandbox/bin" rv_log="$sandbox/log" rv_data="$sandbox/data"
local rv_repos="$rv_home/gitrepos" rv_cwd="$sandbox/elsewhere"
mkdir -p "$rv_bin" "$rv_data" "$rv_repos" "$rv_cwd"
_gh_stub "$rv_bin/gh"
_fzf_stub "$rv_bin/fzf"
_fd_stub "$rv_bin/fd"
print -r -- '#!/bin/sh
[ "$1" = -G ] || exit 255
echo "hostname $2"' > "$rv_bin/ssh"
chmod +x "$rv_bin/ssh"
_delta_stub "$rv_bin/delta"

# Two of the three repositories are cloned, one from each Git host
_fixture_git init -q -b main "$rv_repos/widget"
_fixture_git -C "$rv_repos/widget" remote add origin git@github.com:acme/widget.git
_fixture_git init -q -b main "$rv_repos/work/tool"
_fixture_git -C "$rv_repos/work/tool" remote add origin https://ghe.example.com/Team/Tool.git
# Two forks that are cloned, which name the repository that a pull request is for in
# another remote than origin: one of a repository that is cloned too, whose
# path comes first, and one of a repository that is not
_fixture_git init -q -b main "$rv_repos/a-fork"
_fixture_git -C "$rv_repos/a-fork" remote add origin git@github.com:me/widget.git
_fixture_git -C "$rv_repos/a-fork" remote add upstream https://github.com/acme/widget.git
_fixture_git init -q -b main "$rv_repos/gadget"
_fixture_git -C "$rv_repos/gadget" remote add origin git@github.com:me/gadget.git
_fixture_git -C "$rv_repos/gadget" remote add upstream git@github.com:Acme/Gadget.git

# gh is logged in to two Git hosts, to the first with two accounts. Each Git
# host gives its own pull requests, the newest first.
local rv_hosts='{"hosts": {
  "github.com": [
    {"state": "success", "active": true, "host": "github.com", "login": "me"},
    {"state": "success", "active": false, "host": "github.com", "login": "me-too"}],
  "ghe.example.com": [{"state": "success", "active": true, "host": "ghe.example.com", "login": "me"}]}}'
print -r -- '[
  {"createdAt": "2026-12-18T10:00:00Z", "url": "https://github.com/other/uncloned/pull/3", "number": 3,
   "title": "feat: from a repository that is not cloned", "author": {"login": "octocat"},
   "repository": {"nameWithOwner": "other/uncloned"}, "isDraft": false},
  {"createdAt": "2026-12-10T10:00:00Z", "url": "https://github.com/acme/widget/pull/12", "number": 12,
   "title": "docs: the oldest one", "author": {"login": "monalisa"},
   "repository": {"nameWithOwner": "acme/widget"}, "isDraft": false}
]' > "$rv_data/search-github.com.json"
print -r -- '[
  {"createdAt": "2026-12-15T10:00:00Z", "url": "https://ghe.example.com/team/tool/pull/7", "number": 7,
   "title": "fix: on the second host", "author": {"login": "hubot"},
   "repository": {"nameWithOwner": "team/tool"}, "isDraft": true}
]' > "$rv_data/search-ghe.example.com.json"

local rv_stubs='
  fzf() { "$FZF_STUB" "$@" }
  clipcopy() { cat > "$FZF_LOG/copied" }
  open_command() { print -r -- "$1" > "$FZF_LOG/opened" }
  # As Oh My Zsh has them where it finds no clipboard program and no browser
  if [[ $RV_MACHINE == bare ]]; then
    clipcopy() { print "clipcopy: Platform not supported or xclip/xsel not installed" >&2; return 1 }
    open_command() { print "Platform not supported"; return 1 }
  fi'

# _ghrvf_run <pick> <key> [NAME=value]...: what ghrvf prints, stderr included,
# its status and the directory it leaves the shell in, then gh's calls, without
# those of the preview. RV_ARGS holds arguments for ghrvf, and RV_SNIPPET
# commands to run before it.
_ghrvf_run() {
  rm -rf -- "$rv_log"
  mkdir -p "$rv_log"
  (
    (( $# < 3 )) || export "${@:3}"
    HOME="$rv_home" PATH="$rv_bin:$PATH" GH_LOG="$rv_log/gh" GH_DATA="${GH_DATA:-$rv_data}" GH_HOSTS="${GH_HOSTS:-$rv_hosts}" \
      FZF_STUB="$rv_bin/fzf" FZF_LOG="$rv_log" FZF_PICK="$1" FZF_KEY="$2" \
      GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$rv_cwd" \
      _isolated "$rv_stubs
        ${RV_SNIPPET-}"'
        ghrvf ${=RV_ARGS} 2>&1
        print -r -- "rc=$? in ${PWD/#$HOME/~}"'
  ) | sed "s#$rv_cwd#<start>#"
  [[ ! -e $rv_log/gh ]] || grep -v -E '^gh pr (view|checks|diff) ' -- "$rv_log/gh"
}
# The Git hosts are asked in the order of their names
# gh auth status tests each account it lists, and renews a token that is about
# to expire unless it is told not to
local rv_asked='gh auth status --active --no-refresh
GH_HOST=ghe.example.com gh search prs --review-requested=@me --state=open --sort=created --order=desc --limit 101
GH_HOST=github.com gh search prs --review-requested=@me --state=open --sort=created --order=desc --limit 101'

expect "ghrvf prints the link of the pull request picked, outside any repository" \
  $'https://github.com/other/uncloned/pull/3\nrc=0 in <start>\n'"$rv_asked" "$(_ghrvf_run uncloned enter)"
expect "Enter copies the link, without a newline, and opens nothing" $'https://github.com/other/uncloned/pull/3|\nnothing' \
  "$(print -r -- "$(_logged "$rv_log/copied")|"; _logged "$rv_log/opened")"
# The second is from the second Git host and the first from a repository that is
# not cloned
expect "ghrvf lists the pull requests of every Git host together, the newest first" \
  'other/uncloned#3             feat: from a repository that is not cloned  octocat
ghe.example.com/team/tool#7  fix: on the second host  hubot · draft
acme/widget#12               docs: the oldest one  monalisa' "$(_logged "$rv_log/rows")"
expect "ghrvf has fzf keep the newest-first order while filtering" '--no-sort' \
  "$(_logged "$rv_log/options" | grep -x -e --no-sort)"
expect "ghrvf's footer lists the keys" \
  $'ENTER (copy link) ╱ CTRL-O (copy and open)\nALT-C (check out, where cloned) ╱ CTRL-/ (resize preview)' "$(_logged "$rv_log/footer")"
expect "ghrvf's prompt names the list" 'review> ' "$(_logged "$rv_log/prompt")"
expect "ghrvf's preview is that of a pull request, which the link names" \
  '<pr view https://github.com/other/uncloned/pull/3>

<pr checks https://github.com/other/uncloned/pull/3>

delta: <pr diff https://github.com/other/uncloned/pull/3>' "$(_logged "$rv_log/preview")"

expect "CTRL-O prints the link too" $'https://ghe.example.com/team/tool/pull/7\nrc=0 in <start>\n'"$rv_asked" \
  "$(_ghrvf_run team/tool ctrl-o)"
expect "CTRL-O copies the link and opens it" \
  $'https://ghe.example.com/team/tool/pull/7|\nhttps://ghe.example.com/team/tool/pull/7' \
  "$(print -r -- "$(_logged "$rv_log/copied")|"; _logged "$rv_log/opened")"
local rv_bare='⏭️ ghrvf: not copied, no clipboard program was found
https://github.com/acme/widget/pull/12'
expect "Enter without a clipboard program still prints the link and returns 0" "$rv_bare"$'\nrc=0 in <start>' \
  "$(_ghrvf_run widget enter RV_MACHINE=bare | head -n 3)"
expect "CTRL-O without a clipboard program or a browser still prints the link and returns 0" \
  "$rv_bare"$'\nPlatform not supported\n⏭️ ghrvf: not opened, no browser could be started\nrc=0 in <start>' \
  "$(_ghrvf_run widget ctrl-o RV_MACHINE=bare | head -n 5)"
expect "ghrvf prints nothing and returns 1 when the picker is cancelled" $'rc=1 in <start>\nnothing nothing' \
  "$(_ghrvf_run '' enter | head -n 1; print -r -- "$(_logged "$rv_log/copied") $(_logged "$rv_log/opened")")"

# ALT-C goes to the repository under ~/gitrepos whose remote names the pull
# request's, and checks it out there by its link, which names the Git host too
expect "ALT-C changes to the cloned repository and checks the pull request out there" \
  "🔵 ghrvf: checking out acme/widget#12 in ~/gitrepos/widget
checked out https://github.com/acme/widget/pull/12
rc=0 in ~/gitrepos/widget
$rv_asked
gh pr checkout https://github.com/acme/widget/pull/12 in $rv_repos/widget" "$(_ghrvf_run widget alt-c)"
expect "ALT-C copies and opens nothing" 'nothing nothing' "$(print -r -- "$(_logged "$rv_log/copied") $(_logged "$rv_log/opened")")"
# GitHub ignores case in the names of an owner and a repository
expect "ALT-C finds a repository of the second Git host, whatever the case of its remote" \
  "🔵 ghrvf: checking out ghe.example.com/team/tool#7 in ~/gitrepos/work/tool
checked out https://ghe.example.com/team/tool/pull/7
rc=0 in ~/gitrepos/work/tool
$rv_asked
gh pr checkout https://ghe.example.com/team/tool/pull/7 in $rv_repos/work/tool" "$(_ghrvf_run team/tool alt-c)"
# A fork that is cloned is found by its other remote, and only after a repository
# whose origin names the one that the pull request is for: ~/gitrepos/a-fork
# was not taken for acme/widget above
mkdir -p "$sandbox/fork"
cp -- "$rv_data/search-ghe.example.com.json" "$sandbox/fork/"
print -r -- '[{"createdAt": "2026-12-19T10:00:00Z", "url": "https://github.com/acme/gadget/pull/5",
  "title": "feat: for the repository that a fork is of", "author": {"login": "octocat"}, "isDraft": false}]' \
  > "$sandbox/fork/search-github.com.json"
expect "ALT-C finds a fork that is cloned, by the remote that names the repository of the pull request" \
  "🔵 ghrvf: checking out acme/gadget#5 in ~/gitrepos/gadget
checked out https://github.com/acme/gadget/pull/5
rc=0 in ~/gitrepos/gadget
$rv_asked
gh pr checkout https://github.com/acme/gadget/pull/5 in $rv_repos/gadget" "$(_ghrvf_run gadget alt-c GH_DATA="$sandbox/fork")"
expect "ALT-C returns the status of a checkout that fails" 'rc=3 in ~/gitrepos/widget' \
  "$(_ghrvf_run widget alt-c GH_CHECKOUT_RC=3 | grep '^rc=')"
expect "ALT-C refuses a repository that is not cloned, and changes nothing" \
  $'🔴 ghrvf: other/uncloned is not cloned under ~/gitrepos.\nrc=1 in <start>\n'"$rv_asked" "$(_ghrvf_run uncloned alt-c)"

# Why it cannot list
expect "ghrvf says that gh is not logged in, and opens no picker" \
  $'🔴 ghrvf: gh is not logged in, run gh auth login\nrc=1 in <start>\ngh auth status --active --no-refresh\nnothing' \
  "$(_ghrvf_run widget enter GH_HOSTS='{"hosts": {}}'; _logged "$rv_log/rows")"
expect "ghrvf says that gh is too old when it does not know an option that names the Git hosts" \
  $'🔴 ghrvf: gh is too old to name its Git hosts, install a newer one (unknown flag: --json)\nrc=1 in <start>\nnothing' \
  "$(_ghrvf_run widget enter GH_FAILS='echo "unknown flag: --json" >&2; echo "Usage:  gh auth status [flags]" >&2; exit 1' |
       head -n 2; _logged "$rv_log/rows")"
expect "ghrvf says what gh says when it cannot name the Git hosts for another reason" \
  $'🔴 ghrvf: failed to read configuration\nrc=1 in <start>\nnothing' \
  "$(_ghrvf_run widget enter GH_FAILS='echo "failed to read configuration" >&2; exit 1' | head -n 2; _logged "$rv_log/rows")"
mkdir -p "$sandbox/one-host" "$sandbox/none"
cp -- "$rv_data/search-github.com.json" "$sandbox/one-host/"
expect "ghrvf says which Git host gave no answer, and lists the pull requests of the others" \
  '⚠️ ghrvf: ghe.example.com gave no answer: error connecting to ghe.example.com
https://github.com/acme/widget/pull/12
rc=0 in <start>
other/uncloned#3  feat: from a repository that is not cloned  octocat
acme/widget#12    docs: the oldest one  monalisa' \
  "$(_ghrvf_run widget enter GH_DATA="$sandbox/one-host" | head -n 3; _logged "$rv_log/rows")"
print -r -- '[]' > "$sandbox/none/search-github.com.json"
print -r -- '[]' > "$sandbox/none/search-ghe.example.com.json"
expect "ghrvf says that no pull request waits, and opens no picker" \
  $'🔵 ghrvf: no pull request waits for your review.\nrc=1 in <start>\nnothing' \
  "$(_ghrvf_run widget enter GH_DATA="$sandbox/none" | head -n 2; _logged "$rv_log/rows")"
expect "ghrvf says that no Git host gave an answer, and opens no picker" \
  '⚠️ ghrvf: ghe.example.com gave no answer: error connecting to ghe.example.com
⚠️ ghrvf: github.com gave no answer: error connecting to github.com
🔴 ghrvf: no Git host gave an answer.
rc=1 in <start>
nothing' "$(_ghrvf_run widget enter GH_DATA="$sandbox/no-such" | head -n 4; _logged "$rv_log/rows")"
# Each Git host is asked for one more than is listed of it, which tells that
# more wait there
mkdir -p "$sandbox/many"
cp -- "$rv_data/search-ghe.example.com.json" "$sandbox/many/"
# One for each year, so that the newest is the first
jq -n '[range(150; 49; -1) | {createdAt: "\(1900 + .)-01-01T00:00:00Z", url: "https://github.com/acme/widget/pull/\(.)",
        title: "one of many", author: {login: "octocat"}, isDraft: false}]' > "$sandbox/many/search-github.com.json"
# With the one of the second Git host
expect "ghrvf says on which Git host more than 100 pull requests wait, and lists the newest 100 of it" \
  '⚠️ ghrvf: more than 100 pull requests wait on github.com, only the newest 100 are listed
https://github.com/acme/widget/pull/51
rc=0 in <start>
101 rows, the last acme/widget#51' \
  "$(_ghrvf_run 'widget#51' enter GH_DATA="$sandbox/many" | head -n 3
     print -r -- "$(_logged "$rv_log/rows" | wc -l) rows, the last $(_logged "$rv_log/rows" | tail -n 1 | grep -o '^[^ ]*')")"
expect "ghrvf without gh names it" $'🔴 ghrvf: gh is required, but not found.\nrc=1 in <start>' \
  "$(_ghrvf_run widget enter RV_SNIPPET='command() { [[ $2 != gh ]] && builtin command "$@" }')"
# ALT-C needs fd, and a pick is too late to say so
expect "ghrvf without fd names it, and asks nothing" $'🔴 ghrvf: fd is required, but not found.\nrc=1 in <start>' \
  "$(_ghrvf_run widget enter RV_SNIPPET='command() { [[ $2 != fd* ]] && builtin command "$@" }')"
expect "ghrvf without fzf names it, and asks nothing" $'🔴 ghrvf: fzf is required, but not found.\nrc=1 in <start>' \
  "$(_ghrvf_run widget enter RV_SNIPPET='command() { [[ $2 != fzf ]] && builtin command "$@" }')"

_ghrvf_help() {  # _ghrvf_help <option>: how the help starts, the status, and whether gh was asked
  _ghrvf_run widget enter RV_ARGS="$1" | grep -oE '^(Usage: ghrvf|rc=[0-9]+|gh .*)'
}
expect "ghrvf -h shows the help and asks nothing" $'Usage: ghrvf\nrc=0' "$(_ghrvf_help -h)"
expect "ghrvf --help shows the help and asks nothing" $'Usage: ghrvf\nrc=0' "$(_ghrvf_help --help)"
# ALT-C changes the directory
expect "ghrvf leaves no globals behind" '' \
  "$(HOME="$rv_home" PATH="$rv_bin:$PATH" GH_LOG="$rv_log/gh" GH_DATA="$rv_data" GH_HOSTS="$rv_hosts" FZF_STUB="$rv_bin/fzf" \
     FZF_LOG="$rv_log" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$rv_cwd" \
     _leak_diff "$rv_stubs"'
       FZF_PICK=widget FZF_KEY=ctrl-o ghrvf; FZF_PICK=widget FZF_KEY=alt-c ghrvf; FZF_PICK=uncloned FZF_KEY=alt-c ghrvf
       GH_DATA=/no-such ghrvf' | grep -vx PWD)"
expect "cheat lists ghrvf with the git functions" \
  $'git\tfn\tghrvf\tPick a pull request that waits for your review, in any repository, and get its link or check it out\tfn:ghrvf' \
  "$(ZSH_CUSTOM="$repo/omz" _isolated '_cheat_data' | grep $'\tghrvf\t')"
expect "ghrvf completes no arguments, as it takes none" '1' \
  "$(sed -n '1s/^#compdef //p' "$repo/omz/completions/_no_args" | tr ' ' '\n' | grep -cx ghrvf)"
