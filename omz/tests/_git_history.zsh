# covers: omz/completions/_git_history omz/completions/_gshp
#
# _git_history completes an argument that names a commit from the history of
# HEAD, and gshp completes every argument with it. _describe and _wanted are
# stubbed so that the candidates it would offer are printed: a commit as its
# hash, a colon and its description, a branch or tag as its name. The fixture
# is main with C1, which the branch feature is on, and "fix: C2", tagged v1.
_fixture_git init -q -b main "$sandbox/g"
_fixture_identity "$sandbox/g"
_fixture_git -C "$sandbox/g" commit -q --allow-empty -m C1
_fixture_git -C "$sandbox/g" branch feature
_fixture_git -C "$sandbox/g" commit -q --allow-empty -m 'fix: C2'
_fixture_git -C "$sandbox/g" tag v1
local history_c1 history_c2
history_c1=$(git -C "$sandbox/g" rev-parse --short HEAD~)
history_c2=$(git -C "$sandbox/g" rev-parse --short HEAD)

_history_offers() {  # _history_offers <completion> <word>: what it offers for the word typed so far
  TESTCWD="$sandbox/g" _isolated '
    fpath=("${fdir:h}/completions" $fpath)
    autoload -Uz _git_history $1
    PREFIX=$2
    _describe() { print -rl -- "${(@P)argv[-1]}" }
    _wanted() { print -rl -- "${(@P)argv[-1]}" }
    $1' "$1" "$2"
}

expect "the history of HEAD comes newest first, each commit by its subject and the refs at it" \
  "$history_c2:fix: C2 (HEAD -> main, tag: v1)
$history_c1:C1 (feature)" \
  "$(_history_offers _git_history '')"
expect "the branches and tags come once a name is begun" \
  "feature v1" \
  "$(_history_offers _git_history f | grep -xE 'feature|v1' | paste -sd ' ' -)"
expect "gshp completes a commit from the history" \
  "$history_c2:fix: C2 (HEAD -> main, tag: v1)" \
  "$(_history_offers _gshp '' | head -1)"
