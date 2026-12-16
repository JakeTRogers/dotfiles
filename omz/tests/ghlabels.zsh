# covers: omz/completions/_ghlabels
#
# ghlabels, driven through a fake gh that logs each label it is asked to write to
# $ghlabels_log. It answers `repo view` with the URL of the repo named, or of
# o/r, the current one, unless $GHLABELS_NO_REPO is set. It answers `label list`
# with $GHLABELS_LABELS as ghlabels' --jq prints it, "<name>\t<color>\t<description>"
# a line, and fails to write the label named $GHLABELS_FAIL, with a status
# ghlabels never returns of its own accord.
local ghlabels_bin="$scratch/ghlabels-bin" ghlabels_log="$sandbox/ghlabels.log"
mkdir -p "$ghlabels_bin"
cat > "$ghlabels_bin/gh" <<'SH'
#!/bin/sh
cmd="$1 $2"; shift 2
repo= color= description= force= name=
while [ $# -gt 0 ]; do
  case "$1" in
    -R) repo="$2"; shift ;;
    --color) color="$2"; shift ;;
    --description) description="$2"; shift ;;
    --json|--jq|--limit) shift ;;
    --force) force=forced ;;
    --) ;;
    *) name="$1" ;;
  esac
  shift
done
case "$cmd" in
  'repo view')
    [ -n "$name" ] || [ -z "$GHLABELS_NO_REPO" ] || { echo "not a git repository" >&2; exit 4; }
    echo "https://github.com/${name:-o/r}" ;;
  'label list')
    echo "list $repo" >> "$GHLABELS_LOG"
    [ -z "$GHLABELS_LABELS" ] || printf '%s\n' "$GHLABELS_LABELS" ;;
  'label create')
    [ "$name" != "$GHLABELS_FAIL" ] || { echo "HTTP 403" >&2; exit 4; }
    echo "write $repo $name $color $force: $description" >> "$GHLABELS_LOG" ;;
  *)
    echo "unexpected gh $cmd" >> "$GHLABELS_LOG"; exit 1 ;;
esac
SH
chmod +x "$ghlabels_bin/gh"

_ghlabels_run() {  # _ghlabels_run <GHLABELS_LABELS> [argument...]: its output and status, then the gh calls
  : > "$ghlabels_log"
  PATH="$ghlabels_bin:$PATH" GHLABELS_LOG="$ghlabels_log" GHLABELS_LABELS="$1" \
    _isolated 'ghlabels "$@" 2>&1; print -r -- "status $?"' "${@:2}"
  cat -- "$ghlabels_log"
}

# The triage Label set as a repo holds it
local ghlabels_done=$'bug\td73a4a\tSomething isn\'t working
needs-triage\tfbca04\tMaintainer needs to evaluate this issue
needs-info\tfea048\tWaiting on reporter for more information
ready-for-agent\t46af1e\tFully specified, ready for an AFK agent
ready-for-human\t1d76db\tRequires human implementation
wontfix\tcfd3d7\tWill not be actioned'

# --- Arguments ---------------------------------------------------------------
expect "ghlabels with no Label set names the sets without calling gh" \
  $'🔴 ghlabels: a Label set must be provided (sets: triage)\nRun \'ghlabels --help\' for usage.\nstatus 1' \
  "$(_ghlabels_run '')"
expect "ghlabels with an unknown Label set names the sets without calling gh" \
  $'🔴 ghlabels: unknown Label set: nope (sets: triage)\nRun \'ghlabels --help\' for usage.\nstatus 1' \
  "$(_ghlabels_run '' nope)"
expect "ghlabels with two Label sets gives a usage error without calling gh" \
  $'🔴 ghlabels: unexpected argument: triage\nRun \'ghlabels --help\' for usage.\nstatus 1' \
  "$(_ghlabels_run '' triage triage)"
expect "ghlabels with an unknown option gives a usage error without calling gh" \
  $'🔴 ghlabels: unknown option: --nope\nRun \'ghlabels --help\' for usage.\nstatus 1' \
  "$(_ghlabels_run '' triage --nope)"
# An empty one, as from an unset variable, must not fall back to the current repo
local arg
for arg in -R --repo --repo=; do
  expect "ghlabels $arg without a repo gives a usage error without calling gh" \
    $'🔴 ghlabels: '"${arg%=}"$' needs a repository\nRun \'ghlabels --help\' for usage.\nstatus 1' \
    "$(_ghlabels_run '' triage $arg)"
done

# --- Applying ----------------------------------------------------------------
expect "ghlabels creates every label of the set in a repo with none" \
  $'🔵 ghlabels: triage on github.com/o/r
✅ needs-triage: created
✅ needs-info: created
✅ ready-for-agent: created
✅ ready-for-human: created
✅ wontfix: created
status 0
list github.com/o/r
write github.com/o/r needs-triage fbca04 forced: Maintainer needs to evaluate this issue
write github.com/o/r needs-info fea048 forced: Waiting on reporter for more information
write github.com/o/r ready-for-agent 46af1e forced: Fully specified, ready for an AFK agent
write github.com/o/r ready-for-human 1d76db forced: Requires human implementation
write github.com/o/r wontfix cfd3d7 forced: Will not be actioned' \
  "$(_ghlabels_run '' triage)"

# GitHub keeps the case a name and a color were given in, and ignores it
local ghlabels_mixed=${${${ghlabels_done/needs-triage/Needs-Triage}/fbca04/FBCA04}/fea048/D876E3}
ghlabels_mixed=${ghlabels_mixed/Will not be actioned/This will not be worked on}
expect "ghlabels writes only the labels that differ, ignoring case" \
  $'🔵 ghlabels: triage on github.com/o/r
🔵 needs-triage: already set
✅ needs-info: updated (color d876e3 to fea048)
🔵 ready-for-agent: already set
🔵 ready-for-human: already set
✅ wontfix: updated (description)
status 0
list github.com/o/r
write github.com/o/r needs-info fea048 forced: Waiting on reporter for more information
write github.com/o/r wontfix cfd3d7 forced: Will not be actioned' \
  "$(_ghlabels_run "$ghlabels_mixed" triage)"
expect "ghlabels updates a label that has no description" \
  '✅ needs-info: updated (color c5def5 to fea048, description)' \
  "$(_ghlabels_run $'needs-info\tC5DEF5\t' triage | grep needs-info: | head -n 1)"
expect "ghlabels --dry-run says what it would write, and writes nothing" \
  $'🔵 ghlabels: triage on github.com/o/r, dry run
🔵 needs-triage: would be created
🔵 needs-info: would be updated (color d876e3 to fea048)
🔵 ready-for-agent: would be created
🔵 ready-for-human: would be created
🔵 wontfix: would be created
status 0
list github.com/o/r' \
  "$(_ghlabels_run $'needs-info\td876e3\tWaiting on reporter for more information' --dry-run triage)"

local -a ghlabels_repo_args
for arg in '-R a/b' '-Ra/b' '--repo a/b' '--repo=a/b'; do
  ghlabels_repo_args=(${=arg})
  expect "ghlabels $arg acts on that repo outside any other" \
    $'🔵 ghlabels: triage on github.com/a/b\nlist github.com/a/b' \
    "$(GHLABELS_NO_REPO=1 _ghlabels_run "$ghlabels_done" triage $ghlabels_repo_args | grep -F github.com)"
done

# --- Failures ----------------------------------------------------------------
expect "ghlabels outside a repo stops at gh's error" \
  $'not a git repository\nstatus 4' "$(GHLABELS_NO_REPO=1 _ghlabels_run '' triage)"
expect "ghlabels stops at the first label gh cannot write, with gh's status" \
  $'🔵 ghlabels: triage on github.com/o/r
✅ needs-triage: created
HTTP 403
🔴 ghlabels: could not write needs-info on github.com/o/r
status 4
list github.com/o/r
write github.com/o/r needs-triage fbca04 forced: Maintainer needs to evaluate this issue' \
  "$(GHLABELS_FAIL=needs-info _ghlabels_run '' triage)"

# --- Listing -----------------------------------------------------------------
expect "ghlabels --list shows the sets and their labels without calling gh" \
  $'triage
  needs-triage     fbca04  Maintainer needs to evaluate this issue
  needs-info       fea048  Waiting on reporter for more information
  ready-for-agent  46af1e  Fully specified, ready for an AFK agent
  ready-for-human  1d76db  Requires human implementation
  wontfix          cfd3d7  Will not be actioned
status 0' \
  "$(_ghlabels_run '' --list)"
# gh refuses a color that is not six hex digits, and GitHub a description over
# 100 characters, so a set that has one would stop halfway through
expect "every label in every Label set has a color and description GitHub takes" '' \
  "$(_isolated 'ghlabels --list' | grep '^ ' | grep -vE '^  .+  [0-9a-f]{6}  .{1,100}$')"
# The help is fixed text, so a set that is added has to be added there too
expect "ghlabels --help names the sets ghlabels --list names" \
  "Label sets: $(_isolated 'print -r -- ${$(ghlabels --list | grep "^[^ ]")}')" \
  "$(_isolated 'ghlabels --help' | grep '^Label sets: ')"
expect "the completion offers the sets ghlabels --list names" 'triage' \
  "$(_isolated '
    fpath=("${fdir:h}/completions" $fpath)
    autoload -Uz _ghlabels
    _arguments() { : }
    _describe() { print -rl -- "${(@P)@[-1]}" }
    _ghlabels
    __ghlabels_sets')"

expect "ghlabels leaves no globals behind" '' \
  "$(PATH="$ghlabels_bin:$PATH" GHLABELS_LOG="$ghlabels_log" GHLABELS_LABELS="$ghlabels_mixed" \
    _leak_diff 'ghlabels triage; ghlabels --list')"
