# _gcfuh_base: the fixup scope, printed as the boundary's name (-n) or hash
_gcfuh_base_in() {  # _gcfuh_base_in <repo>: "<name> <hash>"
  print -r -- "$(TESTCWD="$1" _isolated '_gcfuh_base -n') $(TESTCWD="$1" _isolated '_gcfuh_base')"
}

# on a feature branch the scope is the branch base
_fixture_feature_branch "$sandbox/feat"
expect "_gcfuh_base uses the branch base on a feature branch" \
  "origin/main $(git -C "$sandbox/feat/w" rev-parse origin/main)" "$(_gcfuh_base_in "$sandbox/feat/w")"

# on the default branch itself the merge base is HEAD, so the scope falls back
# to the whole history until the first tag, then to everything after the newest
local w="$sandbox/default/w"
_fixture_default_branch "$sandbox/default"
expect "_gcfuh_base puts the whole history in scope on an untagged default branch" \
  ' ' "$(_gcfuh_base_in "$w")"
_fixture_git -C "$w" tag v0.1.0 HEAD~1
expect "_gcfuh_base stops at the newest tag on the default branch" \
  "v0.1.0 $(git -C "$w" rev-parse HEAD~1)" "$(_gcfuh_base_in "$w")"
_fixture_git -C "$w" branch -m topic
expect "_gcfuh_base includes the root when no default branch is discoverable" \
  ' ' "$(_gcfuh_base_in "$w")"
