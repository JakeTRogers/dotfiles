# covers: omz/completions/_git_history omz/completions/_gshp omz/completions/_grias omz/completions/_gresign
# covers: omz/completions/_gcfuh omz/completions/_git_tag_semver omz/completions/_grd
#
# _git_history completes an argument that names a commit from the history of
# HEAD. gshp completes every argument with it, grd both of its refs, and grias,
# gresign, gcfuh --base and git_tag_semver the one that names a commit.
# _describe and _wanted are stubbed so that the candidates it would offer are
# printed: a commit as its hash, a colon and its description, a branch or tag as
# its name. The fixture is main with C1, which the branch feature is on, and
# "fix: C2", tagged v1.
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

# The others complete through _arguments, which is stubbed to run the action of
# the argument that the start of a spec names, as _alternative is the action of
# its commits. Each is given in full as completion|start of the spec.
_history_argument() {  # _history_argument <completion> <start of the spec>: what that argument offers
  TESTCWD="$sandbox/g" _isolated '
    fpath=("${fdir:h}/completions" $fpath)
    autoload -Uz _git_history $1
    start=$2
    _arguments() { local spec; for spec; do [[ $spec == $start* ]] && eval "${spec##*:}"; done; return 0 }
    _alternative() { local spec; for spec; do [[ $spec == commits:* ]] && eval "${spec#*:*:}"; done; return 0 }
    _describe() { print -rl -- "${(@P)argv[-1]}" }
    $1' "$1" "$2"
}
local history_spec
for history_spec in '_grias|1:' '_gresign|1:' '_gcfuh|(-b --base)-b[' '_gcfuh|(-b --base)--base=[' \
  '_git_tag_semver|1:' '_git_tag_semver|2:' '_grd|1:' '_grd|2:'; do
  expect "the commit argument completes from the history: ${history_spec%%|*} ${history_spec#*|}" \
    "$history_c2:fix: C2 (HEAD -> main, tag: v1)" \
    "$(_history_argument "${history_spec%%|*}" "${history_spec#*|}" | head -1)"
done

# The kind of list takes the place of the argument in the context, where
# fzf/fzf.zsh gives a list of commits its order, preview and height
expect "_git_history names its list as one of commits, the branches and tags too" \
  $'complete:gshp:commits\ncomplete:gshp:commits' \
  "$(TESTCWD="$sandbox/g" _isolated '
    fpath=("${fdir:h}/completions" $fpath)
    autoload -Uz _git_history
    curcontext=complete:gshp:argument-1 PREFIX=f
    _describe() { print -r -- "$curcontext" }
    _wanted() { print -r -- "$curcontext" }
    _git_history')"
