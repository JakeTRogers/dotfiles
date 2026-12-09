# gitrebaseall: fetches origin first, rebases onto origin/<default>, and pushes
# with a lease. Each fixture is a bare origin (up.git), a colleague's clone (gh)
# and the working clone (w). The colleague has landed C2 on the default branch,
# which w has not fetched; w has feat (pushed) and feat2 (local only), both
# based on C1. Every remote is a local path.
local rba rba_out rba_rc rba_c2 rba_x rba_before
integer rba_n=0
_rba() {  # _rba <up.git|gh|w> <git args>: git in one repo of the current fixture
  local repo="$1"; shift
  _fixture_git -C "$rba/$repo" "$@"
}
_rba_commit() {  # _rba_commit <repo> <name>: a commit adding a file called <name>
  print -r -- "$2" > "$rba/$1/$2"
  _rba "$1" add -- "$2"
  _rba "$1" commit -qm "$2"
}
_rba_fixture() {  # _rba_fixture <default>: a fresh fixture, left in $rba
  local def="$1"
  rba="$sandbox/$(( ++rba_n ))"
  mkdir -p "$rba"
  _fixture_git init -q --bare -b "$def" "$rba/up.git"
  _fixture_git init -q -b "$def" "$rba/gh"
  _rba gh remote add origin "$rba/up.git"
  _fixture_identity "$rba/gh"
  _rba_commit gh C1
  _rba gh push -q -u origin "$def"
  _fixture_git clone -q "$rba/up.git" "$rba/w"
  _fixture_identity "$rba/w"
  _rba w checkout -q -b feat
  _rba_commit w F1
  _rba w push -q -u origin feat
  _rba w checkout -q -b feat2 "$def"
  _rba_commit w F2
  _rba w checkout -q "$def"
  _rba_commit gh C2
  _rba gh push -q origin "$def"
  rba_c2="$(git -C "$rba/gh" rev-parse HEAD)"
}
_rba_colleague() {  # _rba_colleague: gh commits X on top of origin's feat, unpushed; X's hash in $rba_x
  _rba gh fetch -q origin
  _rba gh checkout -q -b feat origin/feat
  _rba_commit gh X
  rba_x="$(git -C "$rba/gh" rev-parse HEAD)"
}
_rba_run() {  # _rba_run <snippet>: run in w with no ambient git config; combined output
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$rba/w" _isolated "$@" 2>&1
}
# A git that records the environment of each fetch, and, when STUB_RACE is set,
# runs that command once, just before the first push: a colleague who pushes
# after the fetch.
local rba_stub="$sandbox/stub" rba_fetch_env="$sandbox/fetch_env" rba_git="${commands[git]}"
mkdir -p "$rba_stub"
cat > "$rba_stub/git" <<STUB
#!/bin/sh
case " \$* " in
  *" fetch "*)
    printf '%s|%s|%s\n' "\$GIT_TERMINAL_PROMPT" "\$GIT_ASKPASS" "\$GIT_SSH_COMMAND" >> "$rba_fetch_env" ;;
  *" push "*)
    if [ -n "\$STUB_RACE" ] && [ ! -e "$rba_stub/raced" ]; then
      : > "$rba_stub/raced"
      sh -c "\$STUB_RACE"
    fi ;;
esac
exec "$rba_git" "\$@"
STUB
chmod +x "$rba_stub/git"

# fetches, rebases onto origin's default rather than the stale local copy, and
# pushes; branches go in the order they always have
_rba_fixture main
rba_out="$(PATH="$rba_stub:$PATH" _rba_run 'gitrebaseall --yes')"
rba_rc=$?
expect "gitrebaseall succeeds on a clean fixture" 0 "$rba_rc"
expect "gitrebaseall rebases a pushed branch onto the fetched origin default" \
  "$rba_c2" "$(git -C "$rba/up.git" rev-parse feat~1)"
expect "gitrebaseall rebases a local-only branch onto the fetched origin default and pushes it" \
  "$rba_c2" "$(git -C "$rba/up.git" rev-parse feat2~1)"
expect "gitrebaseall rebases branches in name order" $'feat\nfeat2' \
  "$(print -r -- "$rba_out" | sed -nE 's/.*Rebasing ([^ ]+) onto .*/\1/p')"
expect "gitrebaseall fetches once, with credential prompts off" \
  "0|false" "$(cut -d'|' -f1,2 "$rba_fetch_env")"
expect "gitrebaseall fetches over a batch-mode connection that gives up quickly" 1 \
  "$(grep -c 'BatchMode=yes.*ConnectTimeout=3' "$rba_fetch_env")"
expect "gitrebaseall leaves no globals behind" '' "$(TESTCWD="$rba/w" _leak_diff 'gitrebaseall --yes')"

# a colleague's commit on origin's copy of a branch is fetched, not overwritten
_rba_fixture main
_rba_colleague
_rba gh push -q origin feat
rba_out="$(_rba_run 'gitrebaseall --yes')"
rba_rc=$?
expect "gitrebaseall fails when origin holds commits of a branch that this clone lacks" 1 "$rba_rc"
expect "gitrebaseall does not overwrite a colleague's commit on origin" \
  "$rba_x" "$(git -C "$rba/up.git" rev-parse feat)"
expect "gitrebaseall pushes nothing further once a push is refused" '' \
  "$(git -C "$rba/up.git" rev-parse --verify -q feat2)"

# a colleague who pushes after the fetch is caught by the lease
_rba_fixture main
_rba_colleague
rm -f "$rba_stub/raced"
rba_out="$(PATH="$rba_stub:$PATH" STUB_RACE="$rba_git -C $rba/gh push -q origin feat" _rba_run 'gitrebaseall --yes')"
rba_rc=$?
expect "gitrebaseall fails when origin changes between the fetch and the push" 1 "$rba_rc"
expect "gitrebaseall does not overwrite a commit pushed after its fetch" \
  "$rba_x" "$(git -C "$rba/up.git" rev-parse feat)"

# a default branch other than the trunk names is never rebased or pushed
_rba_fixture trunk
expect "gitrebaseall --dry-run does not list the default branch from origin/HEAD" 0 \
  "$(_rba_run 'gitrebaseall --dry-run' | grep -c '^  trunk ')"
rba_out="$(_rba_run 'gitrebaseall --yes')"
rba_rc=$?
expect "gitrebaseall succeeds when origin's default branch is not a trunk name" 0 "$rba_rc"
expect "gitrebaseall leaves origin's default branch as it was" \
  "$rba_c2" "$(git -C "$rba/up.git" rev-parse trunk)"

# an unreachable origin stops the run before anything is rebased
_rba_fixture main
_rba w remote set-url origin "$rba/nowhere.git"
rba_before="$(git -C "$rba/w" rev-parse feat feat2)"
rba_out="$(_rba_run 'gitrebaseall --yes')"
rba_rc=$?
expect "gitrebaseall fails when origin cannot be fetched" 1 "$rba_rc"
expect "gitrebaseall does not rebase when origin cannot be fetched" "$rba_before" \
  "$(git -C "$rba/w" rev-parse feat feat2)"
expect "gitrebaseall says it could not fetch" 1 \
  "$(print -r -- "$rba_out" | grep -c 'gitrebaseall: could not fetch origin')"

# a branch deleted on origin, as when its pull request is merged, is skipped,
# not recreated: whether this fetch prunes it or an earlier one already has
_rba_fixture main
_rba w config fetch.prune true
_rba gh push -q origin --delete feat
rba_out="$(_rba_run 'gitrebaseall --yes')"
rba_rc=$?
expect "gitrebaseall succeeds when a branch was deleted on origin" 0 "$rba_rc"
expect "gitrebaseall does not recreate a branch the fetch pruned" '' \
  "$(git -C "$rba/up.git" rev-parse --verify -q feat)"
expect "gitrebaseall names a branch deleted on origin as skipped" 1 \
  "$(print -r -- "$rba_out" | grep -cx '  feat')"
expect "gitrebaseall does not rebase a branch deleted on origin" 0 \
  "$(print -r -- "$rba_out" | grep -c 'Rebasing feat ')"
expect "gitrebaseall still pushes the other branches" \
  "$rba_c2" "$(git -C "$rba/up.git" rev-parse feat2~1)"
_rba_fixture main
_rba gh push -q origin --delete feat
_rba w fetch -q --prune origin
rba_out="$(_rba_run 'gitrebaseall --yes')"
expect "gitrebaseall does not recreate a branch whose upstream an earlier fetch pruned" '' \
  "$(git -C "$rba/up.git" rev-parse --verify -q feat)"
expect "gitrebaseall --dry-run lists a branch deleted on origin only as skipped" 0 \
  "$(_rba_run 'gitrebaseall --dry-run' | grep -c '^  feat  ')"

# origin without the default branch: the local one is the rebase target
rba="$sandbox/nodefault"
mkdir -p "$rba"
_fixture_git init -q --bare -b main "$rba/up.git"
_fixture_git init -q -b main "$rba/w"
_fixture_identity "$rba/w"
_rba w remote add origin "$rba/up.git"
_rba_commit w C1
_rba w checkout -q -b feat
_rba_commit w F1
_rba w push -q origin feat
_rba w checkout -q main
_rba_commit w C2
rba_out="$(_rba_run 'gitrebaseall --yes')"
rba_rc=$?
expect "gitrebaseall rebases onto the local default branch when origin has none" 0 "$rba_rc"
expect "gitrebaseall puts the branch on the local default branch" \
  "$(git -C "$rba/w" rev-parse main)" "$(git -C "$rba/up.git" rev-parse feat~1)"
