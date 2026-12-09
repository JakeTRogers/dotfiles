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

_root_repo "$sandbox/leak1" 1
expect "gundo on the root commit leaves no globals behind" '' \
  "$(TESTCWD="$sandbox/leak1" _leak_diff 'gundo')"
