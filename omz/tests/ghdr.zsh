# covers: omz/completions/_ghdr
#
# ghdr, driven through a fake gh that logs each call to $ghdr_log: the pull
# request it names, and for `pr comment` the body it would post. It answers
# `pr view` with $GHDR_VIEW as ghdr's --jq prints it, "<author login> <STATE>",
# and fails as gh does for a pull request it cannot find when that is empty,
# with a status ghdr never returns of its own accord. The current repo is o/r,
# or none when $GHDR_NO_REPO is set.
local ghdr_bin="$scratch/ghdr-bin" ghdr_log="$sandbox/gh.log"
mkdir -p "$ghdr_bin"
cat > "$ghdr_bin/gh" <<'SH'
#!/bin/sh
cmd="$1 $2"; shift 2
if [ "$cmd" = 'repo view' ]; then
  [ -z "$GHDR_NO_REPO" ] || { echo "not a git repository" >&2; exit 4; }
  echo https://github.com/o/r; exit
fi
pr= body=
while [ $# -gt 0 ]; do
  case "$1" in
    --body) body="$2"; shift ;;
    --json|--jq) shift ;;
    --) ;;
    *) pr="$1" ;;
  esac
  shift
done
case "$cmd" in
  'pr view')
    echo "view $pr" >> "$GHDR_LOG"
    [ -n "$GHDR_VIEW" ] || { echo "no pull requests found for branch \"$pr\"" >&2; exit 4; }
    echo "$GHDR_VIEW" ;;
  'pr comment')
    echo "comment on $pr: $body" >> "$GHDR_LOG"
    echo "https://github.com/o/r/pull/$pr#issuecomment-1" ;;
  *)
    echo "unexpected gh $cmd" >> "$GHDR_LOG"; exit 1 ;;
esac
SH
chmod +x "$ghdr_bin/gh"

_ghdr_run() {  # _ghdr_run <GHDR_VIEW> [ghdr argument...]: its output and status, then the gh calls
  : > "$ghdr_log"
  PATH="$ghdr_bin:$PATH" GHDR_LOG="$ghdr_log" GHDR_VIEW="$1" \
    _isolated 'ghdr "$@" 2>&1; print -r -- "status $?"' "${@:2}"
  cat -- "$ghdr_log"
}

expect "ghdr with no argument says what is missing without calling gh" \
  $'🔴 ghdr: a pull request must be provided\nRun \'ghdr --help\' for usage.\nstatus 1' "$(_ghdr_run '')"
expect "ghdr with an empty argument says what is missing without calling gh" \
  $'🔴 ghdr: a pull request must be provided\nRun \'ghdr --help\' for usage.\nstatus 1' "$(_ghdr_run 'app/dependabot OPEN' '')"
expect "ghdr with two arguments gives a usage error without calling gh" \
  $'🔴 ghdr: unexpected argument: 42\nRun \'ghdr --help\' for usage.\nstatus 1' "$(_ghdr_run 'app/dependabot OPEN' 41 42)"

# A typo'd number must not post a public comment on someone else's pull request
expect "ghdr refuses a pull request a person opened" \
  $'🔴 ghdr: pull request 42 was opened by octocat, not Dependabot\nstatus 1\nview 42' \
  "$(_ghdr_run 'octocat OPEN' 42)"
expect "ghdr refuses a Dependabot pull request that is closed" \
  $'🔴 ghdr: pull request 42 is closed, not open\nstatus 1\nview 42' \
  "$(_ghdr_run 'app/dependabot CLOSED' 42)"
expect "ghdr stops at gh's error when there is no such pull request" \
  $'no pull requests found for branch "nope"\nstatus 4\nview nope' "$(_ghdr_run '' nope)"
# gh would act on the repo in the URL, whatever the current one is
expect "ghdr refuses a URL in another repo without looking it up" \
  $'🔴 ghdr: https://github.com/o/r2/pull/42 is not a pull request in https://github.com/o/r\nstatus 1' \
  "$(_ghdr_run 'app/dependabot OPEN' https://github.com/o/r2/pull/42)"
expect "ghdr refuses a URL outside a repo, with gh's error" \
  $'not a git repository\nstatus 4' \
  "$(GHDR_NO_REPO=1 _ghdr_run 'app/dependabot OPEN' https://github.com/o/r/pull/42)"
expect "ghdr takes a URL in the current repo, in any case and with a trailing path" \
  $'view https://github.com/O/R/pull/42/files\ncomment on https://github.com/O/R/pull/42/files: @dependabot rebase' \
  "$(_ghdr_run 'app/dependabot OPEN' https://github.com/O/R/pull/42/files | tail -n 2)"
expect "ghdr asks Dependabot to rebase its open pull request" \
  $'https://github.com/o/r/pull/42#issuecomment-1\nstatus 0\nview 42\ncomment on 42: @dependabot rebase' \
  "$(_ghdr_run 'app/dependabot OPEN' 42)"
expect "ghdr leaves no globals behind" '' \
  "$(PATH="$ghdr_bin:$PATH" GHDR_LOG="$ghdr_log" GHDR_VIEW='app/dependabot OPEN' _leak_diff 'ghdr https://github.com/o/r/pull/42')"

# Its completion names its list as one of pull requests, whose kind takes the
# place of the argument in the context, where fzf/fzf.zsh keeps their order
expect "ghdr's completion names its list as one of pull requests" 'complete:ghdr:pull-requests 7:Bump x' \
  "$(_isolated '
    fpath=("${fdir:h}/completions" $fpath)
    autoload -Uz _ghdr
    gh() { print -r -- "7:Bump x" }
    _arguments() { __ghdr_pull_requests }
    _describe() { print -r -- "$curcontext ${(@P)argv[-1]}" }
    curcontext=complete:ghdr:argument-1
    _ghdr')"
