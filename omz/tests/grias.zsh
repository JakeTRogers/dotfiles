# grias: fold the fixups after the Rewrite boundary. The fixture is a feature
# branch (C3, C4, then fixup! C3) on a pushed main, which then moves on, so the
# ref that names the Rewrite boundary, origin/main, no longer names its commit.
# GIT_SEQUENCE_EDITOR=: takes the todo list as git writes it.
_fixture_feature_branch "$sandbox"
local w="$sandbox/w" grias_base grias_tree grias_out
(
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
  set -e
  cd "$w"
  print 4 > g; git add -A; git commit -qm C4
  print 3b >> f; git add -A; git commit -qm "fixup! C3"
  git checkout -q --detach origin/main
  print moved > m; git add -A; git commit -qm "C5 on main"
  git push -q origin HEAD:main
  git checkout -q feat
) >>"$setup_log" 2>&1 || _fixture_failed "grias"
grias_base="$(git -C "$w" merge-base HEAD origin/main~1)"
grias_tree="$(git -C "$w" rev-parse 'HEAD^{tree}')"

grias_out="$(TESTCWD="$w" _isolated 'GIT_CONFIG_GLOBAL=/dev/null GIT_SEQUENCE_EDITOR=: grias' 2>&1)"
expect "grias succeeds on a feature branch whose default branch has moved on" 0 "$?"
expect "grias keeps the branch on its Branch base when the default branch has moved on" \
  "$grias_base" "$(git -C "$w" merge-base HEAD origin/main)"
expect "grias folds the fixup into its target" 'C3|C4|' \
  "$(git -C "$w" log --reverse --format=%s "$grias_base..HEAD" | tr '\n' '|')"
expect "grias keeps the files when the default branch has moved on" \
  "$grias_tree" "$(git -C "$w" rev-parse 'HEAD^{tree}')"

# grias <ref> rebases onto the ref as typed, as git rebase does, so naming the
# default branch moves the branch onto its new tip
TESTCWD="$w" _isolated 'GIT_CONFIG_GLOBAL=/dev/null GIT_SEQUENCE_EDITOR=: grias origin/main' >/dev/null 2>&1
expect "grias <ref> rebases onto the ref as typed" \
  "$(git -C "$w" rev-parse origin/main)" "$(git -C "$w" merge-base HEAD origin/main)"

expect "grias leaves no globals behind" '' \
  "$(TESTCWD="$w" _leak_diff 'GIT_CONFIG_GLOBAL=/dev/null GIT_SEQUENCE_EDITOR=: grias')"
