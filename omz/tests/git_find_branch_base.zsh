# git_find_branch_base: origin/HEAD wins, and the remote-tracking ref is
# preferred over a stale local trunk
_fixture_feature_branch "$sandbox/feat"
expect "git_find_branch_base prefers origin/HEAD's branch" 'origin/main' \
  "$(TESTCWD="$sandbox/feat/w" _isolated 'git_find_branch_base -n')"
expect "git_find_branch_base ignores a stale local trunk" \
  "$(git -C "$sandbox/feat/w" rev-parse origin/main)" \
  "$(TESTCWD="$sandbox/feat/w" _isolated 'git_find_branch_base')"

# with no origin/HEAD to ask it tries each trunk name in turn, through
# _is_trunk_branch --list, down to the last of them
local w="$sandbox/production/w"
_fixture_git init -q -b production "$w"
_fixture_identity "$w"
_fixture_git -C "$w" commit -q --allow-empty -m C1
_fixture_git -C "$w" checkout -q -b feat
_fixture_git -C "$w" commit -q --allow-empty -m C2
expect "git_find_branch_base falls back to a trunk name when origin does not say" production \
  "$(TESTCWD="$w" _isolated 'git_find_branch_base -n')"
