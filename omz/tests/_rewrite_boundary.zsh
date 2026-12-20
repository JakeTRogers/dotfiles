# _rewrite_boundary: the Rewrite boundary's name and commit, from one detection
_rewrite_boundary_in() {  # _rewrite_boundary_in <repo> [ref]: "<name> <commit>", then rc=N
  TESTCWD="$1" _isolated 'f() {
      local boundary boundary_name
      _rewrite_boundary "$@"
      print -r -- "$boundary_name $boundary rc=$?"
    }
    f "$@"' "${@:2}" 2>/dev/null
}

# on a feature branch the Rewrite boundary is the Branch base, also on a
# detached HEAD
local w="$sandbox/feat/w"
_fixture_feature_branch "$sandbox/feat"
expect "_rewrite_boundary uses the Branch base on a feature branch" \
  "origin/main $(git -C "$w" rev-parse origin/main) rc=0" "$(_rewrite_boundary_in "$w")"
_fixture_git -C "$w" checkout -q --detach
expect "_rewrite_boundary uses the Branch base on a detached HEAD" \
  "origin/main $(git -C "$w" rev-parse origin/main) rc=0" "$(_rewrite_boundary_in "$w")"

# an explicit ref keeps its name as typed, for the messages
expect "_rewrite_boundary keeps an explicit ref's name as typed" \
  "HEAD~1 $(git -C "$w" rev-parse HEAD~1) rc=0" "$(_rewrite_boundary_in "$w" HEAD~1)"

# the default branch ahead of origin is still the default branch: the newest
# tag is the Rewrite boundary
_fixture_git -C "$w" checkout -q -B main origin/main
_fixture_git -C "$w" tag v0.1.0 HEAD~1
_fixture_git -C "$w" commit -q --allow-empty -m "ahead of origin"
expect "_rewrite_boundary stops at the newest tag on a default branch ahead of origin" \
  "v0.1.0 $(git -C "$w" rev-parse HEAD~2) rc=0" "$(_rewrite_boundary_in "$w")"

# on the default branch itself the merge base is HEAD, so the scope falls back
# to the whole history until the first tag, then to everything after the newest
w="$sandbox/default/w"
_fixture_default_branch "$sandbox/default"
expect "_rewrite_boundary puts the whole history in scope on an untagged default branch" \
  '  rc=0' "$(_rewrite_boundary_in "$w")"
_fixture_git -C "$w" tag v0.1.0 HEAD~1
expect "_rewrite_boundary stops at the newest tag on the default branch" \
  "v0.1.0 $(git -C "$w" rev-parse HEAD~1) rc=0" "$(_rewrite_boundary_in "$w")"
_fixture_git -C "$w" branch -m topic
expect "_rewrite_boundary includes the root when no default branch is discoverable" \
  '  rc=0' "$(_rewrite_boundary_in "$w")"

# A ref given explicitly is checked, and the failure names the function that
# asked for the Rewrite boundary, not the helper
expect "_rewrite_boundary leaves both empty and fails when the ref is not a commit" \
  '  rc=1' "$(_rewrite_boundary_in "$w" no-such-ref)"
expect "_rewrite_boundary names its caller when the ref is not a commit" \
  $'🔴 gresign: not a commit: no-such-ref\nrc=1' \
  "$(TESTCWD="$w" _isolated 'gresign no-such-ref; print -r -- "rc=$?"' 2>&1)"
# side: a commit off HEAD~1, which HEAD does not descend from
_fixture_git -C "$w" update-ref refs/heads/side \
  "$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$w" commit-tree -p HEAD~1 -m S 'HEAD~1^{tree}')"
expect "_rewrite_boundary names its caller when HEAD does not descend from the ref" \
  $'🔴 gresign: side is not an ancestor of HEAD\nrc=1' \
  "$(TESTCWD="$w" _isolated 'gresign side; print -r -- "rc=$?"' 2>&1)"

expect "_rewrite_boundary leaves no globals behind but the two its caller declares" '' \
  "$(TESTCWD="$w" _leak_diff 'f() { local boundary boundary_name; _rewrite_boundary; }; f; unfunction f')"
