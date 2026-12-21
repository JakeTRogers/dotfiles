# covers: omz/functions/_cheat_data omz/completions/_no_args
#
# ghprf lists the open pull requests of the current repo in fzf and checks the
# one picked out. Nothing asks GitHub: gh is a stand-in that answers from
# $pr_data and logs its calls (_gh_stub), and fzf one that picks the row a
# check names (_fzf_stub). The current repo is a throwaway one.
local pr_bin="$sandbox/bin" pr_log="$sandbox/log" pr_data="$sandbox/data" pr_repo="$sandbox/repo"
mkdir -p "$pr_bin" "$pr_data"
_gh_stub "$pr_bin/gh"
_fzf_stub "$pr_bin/fzf"
_fixture_git init -q -b main "$pr_repo"
# As gh pr list gives them: the newest first
print -r -- '[
  {"number": 101, "title": "feat: the newest one", "author": {"login": "octocat"}, "headRefName": "feat/newest", "isDraft": true},
  {"number": 79, "title": "fix: an older one", "author": {"login": "app/dependabot"}, "headRefName": "dependabot/x", "isDraft": false},
  {"number": 8, "title": "docs: the oldest one", "author": {"login": "hubot"}, "headRefName": "docs", "isDraft": false}
]' > "$pr_data/pr-list.json"

# _ghprf_run <pick> [NAME=value]...: what ghprf prints, stderr included, and
# its status, then gh's calls, without those of the preview. PR_CWD is the directory to run it in, PR_ARGS
# holds arguments for it and PR_SNIPPET commands to run before it.
_ghprf_run() {
  rm -rf -- "$pr_log"
  mkdir -p "$pr_log"
  (
    (( $# < 2 )) || export "${@:2}"
    PATH="$pr_bin:$PATH" GH_LOG="$pr_log/gh" GH_DATA="${GH_DATA:-$pr_data}" FZF_STUB="$pr_bin/fzf" FZF_LOG="$pr_log" FZF_PICK="$1" \
      GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="${PR_CWD:-$pr_repo}" \
      _isolated 'fzf() { "$FZF_STUB" "$@" }'"
        ${PR_SNIPPET-}"'
        ghprf ${=PR_ARGS} 2>&1
        print -r -- "rc=$?"'
  )
  [[ ! -e $pr_log/gh ]] || grep -v -E '^gh pr (view|checks|diff) ' -- "$pr_log/gh"
}

expect "ghprf checks out the pull request picked, as gh co does" \
  $'checked out 79\nrc=0\ngh pr list --state open --limit 101\ngh pr checkout 79 in '"$pr_repo" "$(_ghprf_run '#79')"

# The list: gh gives the newest first, and fzf keeps that order while filtering
# only when it is told not to rank the matches
expect "ghprf lists each pull request by its number, title, author and branch, the newest first" \
  '#101  feat: the newest one  octocat · feat/newest · draft
 #79  fix: an older one  app/dependabot · dependabot/x
  #8  docs: the oldest one  hubot · docs' "$(_logged "$pr_log/rows")"
expect "ghprf has fzf keep the newest-first order while filtering" '--no-sort' \
  "$(_logged "$pr_log/options" | grep -x -e --no-sort)"
expect "ghprf's footer lists the keys" 'ENTER (check out) ╱ CTRL-/ (resize preview)' "$(_logged "$pr_log/footer")"
expect "ghprf's prompt names the list" 'pr> ' "$(_logged "$pr_log/prompt")"

# The preview runs in a shell that fzf starts, with none of this one's
# functions. delta is a stand-in that marks what it is given.
_delta_stub "$pr_bin/delta"
_ghprf_run '#79' > /dev/null
expect "ghprf's preview shows the description, the checks and the diff through delta" \
  $'<pr view 79>\n\n<pr checks 79>\n\ndelta: <pr diff 79>' "$(_logged "$pr_log/preview")"
_ghprf_run '#79' NO_COLOR=1 > /dev/null
expect "ghprf's preview shows the diff as gh prints it when color is off" \
  $'<pr view 79>\n\n<pr checks 79>\n\n<pr diff 79>' "$(_logged "$pr_log/preview")"

expect "ghprf checks nothing out and returns 1 when the picker is cancelled" \
  $'rc=1\ngh pr list --state open --limit 101' "$(_ghprf_run '')"
expect "ghprf returns the status of a checkout that fails" \
  $'checked out 8\nrc=3\ngh pr list --state open --limit 101\ngh pr checkout 8 in '"$pr_repo" \
  "$(_ghprf_run '#8' GH_CHECKOUT_RC=3)"

# Why it cannot list, in a 🔴 line: gh says so itself, except outside a git
# repository, where what it says is git's
mkdir -p "$sandbox/no-repo"
expect "ghprf outside a git repository says so, asks nothing and opens no picker" \
  $'🔴 ghprf: not a git repository\nrc=1\nnothing' "$(_ghprf_run '#79' PR_CWD="$sandbox/no-repo"; _logged "$pr_log/rows")"
# GH_REPO names a repository for gh to list, but none to check out in
expect "ghprf outside a git repository refuses also when GH_REPO names one on GitHub" \
  $'🔴 ghprf: not a git repository\nrc=1\nnothing' \
  "$(_ghprf_run '#79' PR_CWD="$sandbox/no-repo" GH_REPO=acme/widget; _logged "$pr_log/rows")"
local pr_no_github='none of the git remotes configured for this repository point to a known GitHub host. To tell gh about a new GitHub host, please use `gh auth login`'
expect "ghprf in a repository that is not on GitHub says what gh says of it" \
  "🔴 ghprf: $pr_no_github"$'\nrc=1\ngh pr list --state open --limit 101\nnothing' \
  "$(_ghprf_run '#79' GH_FAILS="echo '$pr_no_github' >&2; exit 1"; _logged "$pr_log/rows")"
expect "ghprf says that gh is not logged in" \
  $'🔴 ghprf: gh is not logged in, run gh auth login\nrc=1\ngh pr list --state open --limit 101\nnothing' \
  "$(_ghprf_run '#79' GH_FAILS='echo "To get started with GitHub CLI, please run:  gh auth login" >&2; exit 4'
     _logged "$pr_log/rows")"
expect "ghprf says how gh failed when gh says nothing" \
  $'🔴 ghprf: gh failed with status 2\nrc=1\ngh pr list --state open --limit 101' "$(_ghprf_run '#79' GH_FAILS='exit 2')"
expect "ghprf without gh names it" $'🔴 ghprf: gh is required, but not found.\nrc=1' \
  "$(_ghprf_run '#79' PR_SNIPPET='command() { [[ $2 != gh ]] && builtin command "$@" }')"
expect "ghprf without fzf names it, and asks nothing" $'🔴 ghprf: fzf is required, but not found.\nrc=1' \
  "$(_ghprf_run '#79' PR_SNIPPET='command() { [[ $2 != fzf ]] && builtin command "$@" }')"
print -r -- '[]' > "$sandbox/empty.json"
expect "ghprf says that no pull request is open, and opens no picker" \
  $'🔵 ghprf: no open pull requests.\nrc=1\ngh pr list --state open --limit 101\nnothing' \
  "$(mkdir -p "$sandbox/none"; cp -- "$sandbox/empty.json" "$sandbox/none/pr-list.json"
     _ghprf_run '#79' GH_DATA="$sandbox/none"; _logged "$pr_log/rows")"

# gh is asked for one more than is listed, which tells that more are open
mkdir -p "$sandbox/many" "$sandbox/full"
jq -n '[range(150; 49; -1) | {number: ., title: "pr \(.)", author: {login: "octocat"}, headRefName: "b\(.)", isDraft: false}]' \
  > "$sandbox/many/pr-list.json"
jq '.[:100]' "$sandbox/many/pr-list.json" > "$sandbox/full/pr-list.json"
expect "ghprf says that more than 100 pull requests are open, and lists the newest 100" \
  '⚠️ ghprf: more than 100 pull requests are open, only the newest 100 are listed
checked out 51
rc=0
100 rows, the last #51' \
  "$(_ghprf_run '#51' GH_DATA="$sandbox/many" | head -n 3
     print -r -- "$(_logged "$pr_log/rows" | wc -l) rows, the last $(_logged "$pr_log/rows" | tail -n 1 | grep -o '#[0-9]*')")"
expect "ghprf lists 100 pull requests without a word" $'checked out 51\nrc=0\n100 rows' \
  "$(_ghprf_run '#51' GH_DATA="$sandbox/full" | head -n 2; print -r -- "$(_logged "$pr_log/rows" | wc -l) rows")"

_ghprf_help() {  # _ghprf_help <option>: how the help starts, the status, and whether gh was asked
  _ghprf_run '#79' PR_ARGS="$1" | grep -oE '^(Usage: ghprf|rc=.*|gh .*)'
}
expect "ghprf -h shows the help and asks nothing" $'Usage: ghprf\nrc=0' "$(_ghprf_help -h)"
expect "ghprf --help shows the help and asks nothing" $'Usage: ghprf\nrc=0' "$(_ghprf_help --help)"
expect "ghprf leaves no globals behind" '' \
  "$(PATH="$pr_bin:$PATH" GH_LOG="$pr_log/gh" GH_DATA="$pr_data" FZF_STUB="$pr_bin/fzf" FZF_LOG="$pr_log" FZF_PICK='#79' \
     TESTCWD="$pr_repo" _leak_diff 'fzf() { "$FZF_STUB" "$@" }; ghprf; GH_FAILS="exit 4" ghprf')"
expect "cheat lists ghprf with the git functions" \
  $'git\tfn\tghprf\tPick an open pull request of the current repo with fzf and check it out\tfn:ghprf' \
  "$(ZSH_CUSTOM="$repo/omz" _isolated '_cheat_data' | grep $'\tghprf\t')"
expect "ghprf completes no arguments, as it takes none" '1' \
  "$(sed -n '1s/^#compdef //p' "$repo/omz/completions/_no_args" | tr ' ' '\n' | grep -cx ghprf)"
