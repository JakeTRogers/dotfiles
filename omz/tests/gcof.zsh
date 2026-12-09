# gcof: a ref picked with fzf lands on a branch, not a detached HEAD, whenever
# it names one. The picker is stubbed to return a fixed ref. The fixture is a
# working repo whose origin has branches it keeps no local copy of, and one
# local branch that has moved ahead of its remote branch.
(
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
  set -e
  git init -q --bare -b main "$sandbox/up.git"
  git clone -q "$sandbox/up.git" "$sandbox/w"
  cd "$sandbox/w" || exit 1
  _fixture_identity "$sandbox/w"
  git checkout -q -b main
  print 1 > f; git add -A; git commit -qm C1
  git tag v1
  git push -q -u origin main
  local branch
  for branch in feature team/topic; do
    git checkout -q -b "$branch"
    git commit -q --allow-empty -m "$branch"
    git push -q -u origin "$branch"
    git checkout -q main
    git branch -q -D "$branch"
  done
) >"$setup_log" 2>&1 || {
  fail "gcof fixture setup failed"
  sed 's/^/       /' "$setup_log"
}
_gcof() {  # _gcof <ref>: gcof with the picker returning <ref>; its output
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$sandbox/w" \
    _isolated "_fzf_git_each_ref() { print -r -- ${(q)1} }; gcof" 2>&1
}
_gcof_state() {  # where HEAD is: the branch and what it tracks, or the commit it detaches at
  local head_branch
  head_branch="$(git -C "$sandbox/w" symbolic-ref -q --short HEAD)" || {
    print -r -- "detached at $(git -C "$sandbox/w" rev-parse --short HEAD)"
    return
  }
  print -r -- "$head_branch tracks $(git -C "$sandbox/w" rev-parse --abbrev-ref "$head_branch@{upstream}" 2>/dev/null)"
}

# a remote branch with no local copy: a local branch is created to track it
_gcof origin/feature >/dev/null
expect "gcof on a remote branch switches to a new local branch tracking it" \
  'feature tracks origin/feature' "$(_gcof_state)"

# the local branch now exists and matches the remote branch: switch to it
local gcof_out
_fixture_git -C "$sandbox/w" checkout -q main
gcof_out="$(_gcof origin/feature)"
expect "gcof on a remote branch switches to the local branch that already exists" \
  'feature tracks origin/feature' "$(_gcof_state)"
expect "gcof says nothing extra when the local branch matches the remote branch" 0 \
  "$(print -r -- "$gcof_out" | grep -c 'gcof:')"

# the local branch has moved on: it is switched to as it is, never reset to the
# remote branch, and the notice says the two differ
local gcof_tip
_fixture_git -C "$sandbox/w" checkout -q feature
_fixture_git -C "$sandbox/w" commit -q --allow-empty -m "local work"
gcof_tip="$(git -C "$sandbox/w" rev-parse feature)"
_fixture_git -C "$sandbox/w" checkout -q main
gcof_out="$(_gcof origin/feature)"
expect "gcof switches to a local branch that differs from the remote branch" \
  'feature tracks origin/feature' "$(_gcof_state)"
expect "gcof does not reset a local branch that differs from the remote branch" \
  "$gcof_tip" "$(git -C "$sandbox/w" rev-parse feature)"
expect "gcof says a local branch differs from the remote branch" 1 \
  "$(print -r -- "$gcof_out" | grep -c '^🔵 gcof: feature differs from origin/feature')"

# a remote's name may hold a slash: the branch is what follows the whole name
_fixture_git -C "$sandbox/w" remote add my/fork "$sandbox/up.git"
_fixture_git -C "$sandbox/w" fetch -q my/fork
_fixture_git -C "$sandbox/w" checkout -q main
_gcof my/fork/team/topic >/dev/null
expect "gcof strips a remote name that holds a slash from a remote branch" \
  'team/topic tracks my/fork/team/topic' "$(_gcof_state)"
# even when another remote's name (my) is the start of it. git remote add
# refuses that remote, but git remote rename makes one, as does the config
_fixture_git -C "$sandbox/w" checkout -q main
_fixture_git -C "$sandbox/w" branch -q -D team/topic
_fixture_git -C "$sandbox/w" config remote.my.url "$sandbox/up.git"
_gcof my/fork/team/topic >/dev/null
expect "gcof picks the longest remote name that a remote branch starts with" \
  'team/topic tracks my/fork/team/topic' "$(_gcof_state)"
_fixture_git -C "$sandbox/w" remote remove my

# a local branch is switched to
_fixture_git -C "$sandbox/w" checkout -q main
gcof_out="$(_gcof feature)"
expect "gcof on a local branch switches to it" 'feature tracks origin/feature' "$(_gcof_state)"
expect "gcof says nothing extra when switching to a local branch" 0 \
  "$(print -r -- "$gcof_out" | grep -c 'gcof:')"

# a tag or a commit is no branch: HEAD detaches there, and the notice says so
local gcof_ref
for gcof_ref in v1 "$(git -C "$sandbox/w" rev-parse --short main)"; do
  _fixture_git -C "$sandbox/w" checkout -q main
  gcof_out="$(_gcof "$gcof_ref")"
  expect "gcof on $gcof_ref detaches HEAD at it" \
    "detached at $(git -C "$sandbox/w" rev-parse --short "$gcof_ref^{commit}")" "$(_gcof_state)"
  expect "gcof says $gcof_ref detaches HEAD" 1 \
    "$(print -r -- "$gcof_out" | grep -c "^🔵 gcof: $gcof_ref is not a branch; detached HEAD there")"
done

# a remote-tracking ref whose remote is gone has no branch to track
_fixture_git -C "$sandbox/w" checkout -q main
_fixture_git -C "$sandbox/w" update-ref refs/remotes/gone/x main
gcof_out="$(_gcof gone/x)"
expect "gcof detaches at a remote-tracking ref whose remote no longer exists" \
  "detached at $(git -C "$sandbox/w" rev-parse --short main)" "$(_gcof_state)"
expect "gcof creates no local branch for a remote-tracking ref whose remote is gone" '' \
  "$(git -C "$sandbox/w" branch --list 'gone/*')"

_fixture_git -C "$sandbox/w" checkout -q main
_fixture_git -C "$sandbox/w" branch -q -D feature
expect "gcof leaves no globals behind when it creates a tracking branch" '' \
  "$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$sandbox/w" \
     _leak_diff '_fzf_git_each_ref() { print -r -- origin/feature }; gcof')"
