# covers: omz/functions/_cheat_data omz/completions/_no_args
#
# ghif lists the open issues of the current repo in fzf and shows the one
# picked in the terminal. Nothing asks GitHub: gh is a stand-in that answers
# from $issue_data and logs its calls (_gh_stub), and fzf one that picks the row
# a check names (_fzf_stub). The current repo is a throwaway one.
local issue_bin="$sandbox/bin" issue_log="$sandbox/log" issue_data="$sandbox/data" issue_repo="$sandbox/repo"
mkdir -p "$issue_bin" "$issue_data"
_gh_stub "$issue_bin/gh"
_fzf_stub "$issue_bin/fzf"
_fixture_git init -q -b main "$issue_repo"
# As gh issue list gives them: the newest first
print -r -- '[
  {"number": 310, "title": "omz: add pickers", "labels": [{"name": "enhancement"}, {"name": "ready-for-agent"}]},
  {"number": 42, "title": "a question", "labels": []},
  {"number": 7, "title": "tmux: wrong color", "labels": [{"name": "bug"}]}
]' > "$issue_data/issue-list.json"

# _ghif_run <pick> [NAME=value]...: what ghif prints, stderr included, and its
# status, then gh's calls. ISSUE_CWD is the directory to run it in, and
# ISSUE_ARGS holds arguments for it.
_ghif_run() {
  rm -rf -- "$issue_log"
  mkdir -p "$issue_log"
  (
    (( $# < 2 )) || export "${@:2}"
    PATH="$issue_bin:$PATH" GH_LOG="$issue_log/gh" GH_DATA="${GH_DATA:-$issue_data}" FZF_STUB="$issue_bin/fzf" \
      FZF_LOG="$issue_log" FZF_PICK="$1" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
      TESTCWD="${ISSUE_CWD:-$issue_repo}" \
      _isolated 'fzf() { "$FZF_STUB" "$@" }
        ghif ${=ISSUE_ARGS} 2>&1
        print -r -- "rc=$?"'
  )
  [[ ! -e $issue_log/gh ]] || cat -- "$issue_log/gh"
}

# The preview asks gh too, before the pick: the second line is its call
expect "ghif shows the issue picked, with its comments, in the terminal" \
  '<issue view 42>
rc=0
gh issue list --state open --limit 101
gh issue view --comments 42
gh issue view --comments 42' "$(_ghif_run '#42')"
expect "ghif's preview shows the body and the comments of the issue" '<issue view 42>' "$(_logged "$issue_log/preview")"
expect "ghif lists each issue by its number, title and labels, the newest first" \
  '#310  omz: add pickers  enhancement, ready-for-agent
 #42  a question
  #7  tmux: wrong color  bug' "$(_logged "$issue_log/rows")"
expect "ghif has fzf keep the newest-first order while filtering" '--no-sort' \
  "$(_logged "$issue_log/options" | grep -x -e --no-sort)"
expect "ghif's footer lists the keys" 'ENTER (show) ╱ CTRL-/ (resize preview)' "$(_logged "$issue_log/footer")"
expect "ghif's prompt names the list" 'issue> ' "$(_logged "$issue_log/prompt")"
expect "ghif shows nothing and returns 1 when the picker is cancelled" \
  $'rc=1\ngh issue list --state open --limit 101' "$(_ghif_run '')"

mkdir -p "$sandbox/no-repo" "$sandbox/none"
expect "ghif outside a git repository says so, asks nothing and opens no picker" \
  $'🔴 ghif: not a git repository\nrc=1\nnothing' "$(_ghif_run '#42' ISSUE_CWD="$sandbox/no-repo"; _logged "$issue_log/rows")"
expect "ghif in a repository that is not on GitHub says what gh says of it" \
  $'🔴 ghif: no git remotes found\nrc=1\ngh issue list --state open --limit 101\nnothing' \
  "$(_ghif_run '#42' GH_FAILS='echo "no git remotes found" >&2; exit 1'; _logged "$issue_log/rows")"
expect "ghif says that gh is not logged in" \
  $'🔴 ghif: gh is not logged in, run gh auth login\nrc=1\ngh issue list --state open --limit 101\nnothing' \
  "$(_ghif_run '#42' GH_FAILS='echo "To get started with GitHub CLI, please run:  gh auth login" >&2; exit 4'
     _logged "$issue_log/rows")"
print -r -- '[]' > "$sandbox/none/issue-list.json"
expect "ghif says that no issue is open, and opens no picker" \
  $'🔵 ghif: no open issues.\nrc=1\ngh issue list --state open --limit 101\nnothing' \
  "$(_ghif_run '#42' GH_DATA="$sandbox/none"; _logged "$issue_log/rows")"

_ghif_help() {  # _ghif_help <option>: how the help starts, the status, and whether gh was asked
  _ghif_run '#42' ISSUE_ARGS="$1" | grep -oE '^(Usage: ghif|rc=.*|gh .*)'
}
expect "ghif -h shows the help and asks nothing" $'Usage: ghif\nrc=0' "$(_ghif_help -h)"
expect "ghif --help shows the help and asks nothing" $'Usage: ghif\nrc=0' "$(_ghif_help --help)"
expect "ghif leaves no globals behind" '' \
  "$(PATH="$issue_bin:$PATH" GH_LOG="$issue_log/gh" GH_DATA="$issue_data" FZF_STUB="$issue_bin/fzf" FZF_LOG="$issue_log" \
     FZF_PICK='#42' TESTCWD="$issue_repo" _leak_diff 'fzf() { "$FZF_STUB" "$@" }; ghif; GH_FAILS="exit 4" ghif')"
expect "cheat lists ghif with the git functions" \
  $'git\tfn\tghif\tPick an open issue of the current repo with fzf and show it in the terminal\tfn:ghif' \
  "$(ZSH_CUSTOM="$repo/omz" _isolated '_cheat_data' | grep $'\tghif\t')"
expect "ghif completes no arguments, as it takes none" '1' \
  "$(sed -n '1s/^#compdef //p' "$repo/omz/completions/_no_args" | tr ' ' '\n' | grep -cx ghif)"
