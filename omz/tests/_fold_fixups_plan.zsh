# _fold_fixups_plan: the Fixups a fold would replay and which target each
# folds into, for gresign, its dry run and gwtland. Each check starts from a
# fresh repo: R1, which the fold goes onto, then feat: z, feat: a, feat: b,
# and a fixup! and a squash! of feat: a and an amend! of feat: b.
local ffp ffp_base
integer ffp_n=0
_ffp_repo() {  # a fresh repo in $ffp, with $ffp_base set
  ffp="$sandbox/r$(( ++ffp_n ))"
  _root_repo "$ffp" 1
  local name
  for name in z a b; do
    print 1 > "$ffp/$name"
    _fixture_git -C "$ffp" add "$name"
    _fixture_git -C "$ffp" commit -qm "feat: $name"
  done
  print 2 > "$ffp/a"
  _fixture_git -C "$ffp" commit -qam 'fixup! feat: a'
  print 2 > "$ffp/b"
  _fixture_git -C "$ffp" commit -qam 'amend! feat: b' -m 'feat: b, renamed'
  print 3 > "$ffp/a"
  _fixture_git -C "$ffp" commit -qam 'squash! feat: a'
  ffp_base="$(git -C "$ffp" rev-parse HEAD~6)"
}
_ffp_commit() {  # _ffp_commit <file> <subject>: commit a change to that file in $ffp
  print -r -- "$2" >> "$ffp/$1"
  _fixture_git -C "$ffp" add -- "$1"
  _fixture_git -C "$ffp" commit -qm "$2"
}
# The plan in $ffp, by subject: "rc=N fixups=... pairs=<fixup> > <target>|...
# unfolded=... start=..."
_ffp_plan() {  # _ffp_plan [arg]...: the arguments of _fold_fixups_plan
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$ffp" _isolated '
    f() {
      local -a fold_fixups fold_pairs fold_unfolded subjects
      local fold_start sha pair
      integer rc
      _fold_fixups_plan "$@"
      rc=$?
      s() { git log -1 --format=%s "$1"; }
      for sha in "${fold_fixups[@]}"; do subjects+=("$(s "$sha")"); done
      print -rn -- "rc=$rc fixups=${(j:|:)subjects}"
      subjects=()
      for pair in "${fold_pairs[@]}"; do subjects+=("$(s "${pair% *}") > $(s "${pair#* }")"); done
      print -rn -- " pairs=${(j:|:)subjects}"
      subjects=()
      for sha in "${fold_unfolded[@]}"; do subjects+=("$(s "$sha")"); done
      print -r -- " unfolded=${(j:|:)subjects} start=${fold_start:+$(s "$fold_start")}"
    }
    f "$@"' "$@" 2>>"$setup_log"
}
local ffp_all='fixups=squash! feat: a|amend! feat: b|fixup! feat: a pairs=fixup! feat: a > feat: a|squash! feat: a > feat: a|amend! feat: b > feat: b unfolded='

_ffp_repo
expect "_fold_fixups_plan pairs each fixup, squash and amend with its target, oldest target first" \
  "rc=0 $ffp_all start=feat: a" "$(_ffp_plan "$ffp_base")"
expect "_fold_fixups_plan starts at the oldest target when the commit that must change anyway is newer" \
  "rc=0 $ffp_all start=feat: a" "$(_ffp_plan "$ffp_base" "$(git -C "$ffp" rev-parse HEAD~4)")"
expect "_fold_fixups_plan starts at the commit that must change anyway when it is older than every target" \
  "rc=0 $ffp_all start=feat: z" "$(_ffp_plan "$ffp_base" "$(git -C "$ffp" rev-parse HEAD~5)")"
expect "_fold_fixups_plan gives full hashes" \
  "$(git -C "$ffp" rev-parse HEAD~2 HEAD~4 | tr '\n' ' ')$(git -C "$ffp" rev-parse HEAD~4)" \
  "$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$ffp" _isolated '
     f() {
       local -a fold_fixups fold_pairs fold_unfolded
       local fold_start
       _fold_fixups_plan "$1" && print -rn -- "${fold_pairs[1]} $fold_start"
     }
     f "$@"' "$ffp_base" 2>>"$setup_log")"

# The todo list as git's settings write it: abbreviated, with update-ref lines
# for a stacked branch, with another comment character, or another format
local ffp_setting
for ffp_setting in rebase.abbreviateCommands=true rebase.updateRefs=true \
  core.commentChar=';' rebase.instructionFormat='%an: %s'; do
  _ffp_repo
  _fixture_git -C "$ffp" config "${ffp_setting%%=*}" "${ffp_setting#*=}"
  _fixture_git -C "$ffp" branch stacked HEAD~2
  expect "_fold_fixups_plan reads the todo list with $ffp_setting" \
    "rc=0 $ffp_all start=feat: a" "$(_ffp_plan "$ffp_base")"
done

# A Fixup whose target is the commit the fold goes onto has none to fold into
_ffp_repo
_ffp_commit f1 'fixup! R1'
expect "_fold_fixups_plan lists a fixup whose target is not replayed as unfolded" \
  "rc=0 fixups=fixup! R1|${${ffp_all#fixups=}%% unfolded=*} unfolded=fixup! R1 start=feat: a" \
  "$(_ffp_plan "$ffp_base")"
expect "_fold_fixups_plan with no commit to go onto folds into the root commit too" \
  "rc=0 fixups=fixup! R1|${${ffp_all#fixups=}%% pairs=*} pairs=fixup! R1 > R1|${${ffp_all#* pairs=}%% unfolded=*} unfolded= start=R1" \
  "$(_ffp_plan '')"

# The probe is an autostashing rebase, which works on a copy of the index: a
# change staged in part stays as it was, staged in the index and all of it in
# the file
_ffp_repo
print 4 >> "$ffp/z"
_fixture_git -C "$ffp" add z
print 5 >> "$ffp/z"
expect "_fold_fixups_plan pairs the fixups and leaves a change staged in part as it was" \
  "rc=0 $ffp_all start=feat: a|1 4|1 4 5" \
  "$(_ffp_plan "$ffp_base")|$(git -C "$ffp" show :z | xargs)|$(xargs < "$ffp/z")"

# The probe rewrites the uncommitted changes in the files and puts them back,
# so it runs only when there is a Fixup to pair, and never with --list
_ffp_repo
print 4 > "$ffp/z"
_fixture_git -C "$ffp" add z
expect "_fold_fixups_plan --list lists the fixups and leaves staged changes staged" \
  'rc=0 fixups=squash! feat: a|amend! feat: b|fixup! feat: a pairs= unfolded= start=|z' \
  "$(_ffp_plan --list "$ffp_base")|$(git -C "$ffp" diff --cached --name-only)"
_root_repo "$sandbox/plain" 2
print 4 > "$sandbox/plain/f1"
_fixture_git -C "$sandbox/plain" add f1
expect "_fold_fixups_plan with no fixups leaves staged changes staged, and starts where it is told" \
  'rc=0 fixups= pairs= unfolded= start=R2|f1' \
  "$(ffp="$sandbox/plain" _ffp_plan "$(git -C "$sandbox/plain" rev-parse HEAD~1)" "$(git -C "$sandbox/plain" rev-parse HEAD)")|$(git -C "$sandbox/plain" diff --cached --name-only)"

# A commit that the branch it goes onto already has a copy of is not replayed:
# main has a copy of the squash!, which adds a file of its own
ffp="$sandbox/copied"
_root_repo "$ffp" 1
_fixture_git -C "$ffp" checkout -q -b topic
_ffp_commit a 'feat: a'
_ffp_commit a2 'squash! feat: a'
_ffp_commit a 'fixup! feat: a'
_fixture_git -C "$ffp" checkout -q main
_fixture_git -C "$ffp" cherry-pick topic~1
_fixture_git -C "$ffp" checkout -q topic
expect "_fold_fixups_plan leaves out a fixup that the branch it goes onto has a copy of" \
  'rc=0 fixups=fixup! feat: a pairs=fixup! feat: a > feat: a unfolded= start=feat: a' \
  "$(_ffp_plan refs/heads/main)"

# --fork-point leaves out the commits that a rebase with --fork-point leaves
# out: main had feat: a and its fixup, which topic is built on, and moved back
ffp="$sandbox/fork"
_root_repo "$ffp" 1
_ffp_commit a 'feat: a'
_ffp_commit a 'fixup! feat: a'
local ffp_fork="$(git -C "$ffp" rev-parse HEAD)"
_fixture_git -C "$ffp" checkout -q -b topic
_ffp_commit t 'feat: t'
_ffp_commit t 'fixup! feat: t'
_fixture_git -C "$ffp" branch -f main main~2
expect "_fold_fixups_plan --fork-point leaves out the commits the fork point has" \
  'rc=0 fixups=fixup! feat: t pairs=fixup! feat: t > feat: t unfolded= start=feat: t' \
  "$(_ffp_plan --fork-point "$ffp_fork" refs/heads/main)"
expect "_fold_fixups_plan without --fork-point replays every commit main lacks" \
  'rc=0 fixups=fixup! feat: t|fixup! feat: a pairs=fixup! feat: a > feat: a|fixup! feat: t > feat: t unfolded= start=feat: a' \
  "$(_ffp_plan refs/heads/main)"
expect "_fold_fixups_plan --fork-point with no fork point replays every commit main lacks" \
  'rc=0 fixups=fixup! feat: t|fixup! feat: a pairs=fixup! feat: a > feat: a|fixup! feat: t > feat: t unfolded= start=feat: a' \
  "$(_ffp_plan --fork-point '' refs/heads/main)"

# A probe that git refuses to start is an error, not a plan with no pairs
_ffp_repo
print -r -- '#!/bin/sh
exit 1' > "$ffp/.git/hooks/pre-rebase"
chmod +x "$ffp/.git/hooks/pre-rebase"
expect "_fold_fixups_plan returns 1 when git refuses to list the fixups" \
  'rc=1' "$(_ffp_plan "$ffp_base" | cut -d' ' -f1)"
expect "_fold_fixups_plan says it could not list the fixups" \
  '🔴 could not list the fixups' \
  "$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$ffp" _isolated '
     f() {
       local -a fold_fixups fold_pairs fold_unfolded
       local fold_start
       _fold_fixups_plan "$1"
     }
     f "$@"' "$ffp_base" 2>&1 | grep -o '🔴\|could not list the fixups' | tr '\n' ' ' | sed 's/ $//')"

_ffp_repo
expect "_fold_fixups_plan leaves no globals behind but the four its caller declares" '' \
  "$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$ffp" \
     _leak_diff "f() { local -a fold_fixups fold_pairs fold_unfolded; local fold_start; _fold_fixups_plan $ffp_base HEAD~4; }; f")"
