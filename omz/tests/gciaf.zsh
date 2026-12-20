# covers: omz/functions/gcif omz/completions/_gciaf omz/completions/_gcif omz/completions/_commits_since_merge
#
# gciaf and gcif complete the fixup scope through _commits_since_merge. No
# message or description format style is set in this config, and without one
# zsh's _message displays only a raw (-r) message, so the stub prints only those.
local fixup_probe='
  fpath=("${fdir:h}/completions" $fpath)
  autoload -Uz _gciaf _gcif _commits_since_merge
  _arguments() { _commits_since_merge }
  _describe() {
    [[ "$1" == -V ]] || { print -r -- "sorted completion"; return 1; }
    print -rl -- "${(@P)argv[-1]}"
  }
  _message() { [[ "$1" == -r ]] && print -r -- "message: $2" }'
local fixup_completion expected_candidates n w="$sandbox/feat/w"
local -a candidates

# Fixups of all three kinds are left out, by their subject alone: C5's message
# body has a line that starts as a Fixup's subject does
_fixture_feature_branch "$sandbox/feat"
_fixture_git -C "$w" commit -q --allow-empty -m C4
_fixture_git -C "$w" branch topic
_fixture_git -C "$w" commit -q --allow-empty -m C5 -m "fixup! C3"
_fixture_git -C "$w" commit -q --allow-empty -m "fixup! C3"
_fixture_git -C "$w" commit -q --allow-empty -m "amend! C3" -m C3
_fixture_git -C "$w" commit -q --allow-empty -m "squash! C3"
expected_candidates="$(git -C "$w" rev-parse --short HEAD~3):C5"$'\n'
expected_candidates+="$(git -C "$w" rev-parse --short HEAD~4):C4 (topic)"$'\n'
expected_candidates+="$(git -C "$w" rev-parse --short HEAD~5):C3"
for fixup_completion in _gciaf _gcif; do
  expect "${fixup_completion#_} completes feature branch commits newest first, each by its subject and the refs at it, Fixups excluded" \
    "$expected_candidates" "$(TESTCWD="$w" _isolated "$fixup_probe; $fixup_completion")"
done

# Without a Rewrite boundary, the newest 25 commits are offered, counted after
# the Fixups are left out, so that Fixups at the top do not crowd out older
# targets: 23 commits and two Fixups on top of the fixture's three
w="$sandbox/untagged/w"
_fixture_default_branch "$sandbox/untagged"
for n in {1..23}; do
  _fixture_git -C "$w" commit -q --allow-empty -m "C$n"
done
_fixture_git -C "$w" commit -q --allow-empty -m "fixup! C1"
_fixture_git -C "$w" commit -q --allow-empty -m "amend! C2" -m C2
candidates=("${(@f)$(TESTCWD="$w" _isolated "$fixup_probe; _gciaf")}")
candidates=("${(@)candidates:#}")
expect "gciaf offers 25 commits without a Rewrite boundary, Fixups not counted" 25 "${#candidates}"
expect "gciaf offers the 25th commit after the Fixups without a Rewrite boundary" \
  "$(git -C "$w" rev-parse --short HEAD~26):feat: add b" "${candidates[-1]}"

# with HEAD itself released the scope is empty, which must not look broken
w="$sandbox/default/w"
_fixture_default_branch "$sandbox/default"
_fixture_git -C "$w" tag v0.2.0 HEAD
for fixup_completion in _gciaf _gcif; do
  expect "${fixup_completion#_} explains an empty scope on a released HEAD" \
    'message: no commits after v0.2.0 to fix up' "$(TESTCWD="$w" _isolated "$fixup_probe; $fixup_completion")"
done

# The kind of list takes the place of the argument in the context, as in
# _git_history
expect "_commits_since_merge names its list as one of commits" 'complete:gciaf:commits' \
  "$(TESTCWD="$sandbox/feat/w" _isolated "$fixup_probe"'
    curcontext=complete:gciaf:argument-1
    _describe() { print -r -- "$curcontext" }
    _gciaf')"
