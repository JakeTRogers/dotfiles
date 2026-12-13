# gundo on a repository's root commit, which has no parent for `HEAD~1` to
# name. Each repo below is a fresh chain of commits R1..Rn, since gundo
# rewrites the one it runs in.
local root_out

# gundo on the first commit: git reset --soft HEAD~1 has no HEAD~1 to reset to,
# so HEAD is deleted instead, which leaves the index staged
_root_repo "$sandbox/one" 1
root_out="$(TESTCWD="$sandbox/one" _isolated 'gundo' 2>&1)"
expect "gundo on the root commit says it undid the first commit" \
  "🔵 Undid the first commit; its changes are staged" "$root_out"
expect "gundo on the root commit leaves the changes staged" "A  f1" \
  "$(git -C "$sandbox/one" status --porcelain)"
expect "gundo on the root commit leaves the branch unborn" \
  "refs/heads/main 1" \
  "$(git -C "$sandbox/one" symbolic-ref HEAD) $(git -C "$sandbox/one" rev-parse --verify -q HEAD >/dev/null; print $?)"

# anywhere else gundo is the soft reset it always was
_root_repo "$sandbox/two" 2
root_out="$(TESTCWD="$sandbox/two" _isolated 'gundo' 2>&1)"
expect "gundo on a later commit prints nothing" '' "$root_out"
expect "gundo on a later commit moves HEAD back one commit" "R1" \
  "$(git -C "$sandbox/two" log -1 --format=%s)"

# a detached HEAD has no branch to delete: update-ref -d HEAD would remove the
# HEAD file itself and leave no repository
_root_repo "$sandbox/detached" 1
_fixture_git -C "$sandbox/detached" checkout -q --detach
TESTCWD="$sandbox/detached" _isolated 'gundo' >/dev/null 2>&1
expect "gundo on a detached root commit leaves the repository intact" \
  "R1" "$(git -C "$sandbox/detached" log -1 --format=%s 2>&1)"

# at a shallow clone's boundary HEAD^ fails as on a first commit, but the
# commit has a parent that was only not fetched: the branch must stay
_root_repo "$sandbox/deep" 2
_fixture_git clone -q --depth 1 "file://$sandbox/deep" "$sandbox/shallow"
TESTCWD="$sandbox/shallow" _isolated 'gundo' >/dev/null 2>&1
expect "gundo at a shallow clone's boundary fails rather than undo a first commit" 128 "$?"
expect "gundo at a shallow clone's boundary keeps the branch" \
  "R2" "$(git -C "$sandbox/shallow" log -1 --format=%s 2>&1)"

# --help and -h show the usage and change nothing: gundo takes no other
# argument, and one it ignored would undo a commit, or on a branch's first
# commit delete the branch. Without TERM, as under cron, the help is folded to
# 80 columns rather than lost.
_gundo_state() {  # _gundo_state <dir>: HEAD, the branch and every branch and tag
  git -C "$1" rev-parse HEAD 2>&1
  git -C "$1" symbolic-ref HEAD
  git -C "$1" for-each-ref --format='%(refname) %(objectname)' refs/heads refs/tags
}
local gundo_flag gundo_where gundo_repo gundo_before
integer gundo_commits gundo_n=0
for gundo_flag gundo_commits gundo_where in \
    --help 2 'a later commit' -h 2 'a later commit' --help 1 "a branch's first commit"; do
  gundo_repo="$sandbox/help$(( ++gundo_n ))"
  _root_repo "$gundo_repo" $gundo_commits
  _fixture_git -C "$gundo_repo" tag v1.0.0
  gundo_before="$(_gundo_state "$gundo_repo")"
  root_out="$(unset TERM; TESTCWD="$gundo_repo" _isolated "gundo $gundo_flag" 2>&1)"
  expect "gundo $gundo_flag on $gundo_where shows its usage and succeeds" \
    'Usage: gundo status 0' "${${(@f)root_out}[1]} status $?"
  expect "gundo $gundo_flag on $gundo_where leaves HEAD, the branch and the tags as they were" \
    "$gundo_before" "$(_gundo_state "$gundo_repo")"
done

# A mistyped --help is refused, not ignored: the commit stays
_root_repo "$sandbox/typo" 2
gundo_before="$(_gundo_state "$sandbox/typo")"
expect "gundo with an argument it does not know gives a usage error" \
  $'🔴 gundo: unexpected argument: --hlep\nRun \'gundo --help\' for usage.\nstatus 1' \
  "$(TESTCWD="$sandbox/typo" _isolated 'gundo --hlep 2>&1; print -r -- "status $?"')"
expect "gundo with an argument it does not know undoes nothing" \
  "$gundo_before" "$(_gundo_state "$sandbox/typo")"

_root_repo "$sandbox/leak1" 1
expect "gundo on the root commit leaves no globals behind" '' \
  "$(TESTCWD="$sandbox/leak1" _leak_diff 'gundo')"
