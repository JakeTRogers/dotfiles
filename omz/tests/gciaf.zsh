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
local fixup_completion expected_candidates w="$sandbox/feat/w"

_fixture_feature_branch "$sandbox/feat"
_fixture_git -C "$w" commit -q --allow-empty -m C4
_fixture_git -C "$w" branch topic
_fixture_git -C "$w" commit -q --allow-empty -m "fixup! C3"
expected_candidates="$(git -C "$w" rev-parse --short HEAD~1):C4 (topic)"$'\n'
expected_candidates+="$(git -C "$w" rev-parse --short HEAD~2):C3"
for fixup_completion in _gciaf _gcif; do
  expect "${fixup_completion#_} completes feature branch commits newest first, each by its subject and the refs at it, fixups excluded" \
    "$expected_candidates" "$(TESTCWD="$w" _isolated "$fixup_probe; $fixup_completion")"
done

# with HEAD itself released the scope is empty, which must not look broken
w="$sandbox/default/w"
_fixture_default_branch "$sandbox/default"
_fixture_git -C "$w" tag v0.2.0 HEAD
for fixup_completion in _gciaf _gcif; do
  expect "${fixup_completion#_} explains an empty scope on a released HEAD" \
    'message: no commits after v0.2.0 to fix up' "$(TESTCWD="$w" _isolated "$fixup_probe; $fixup_completion")"
done
