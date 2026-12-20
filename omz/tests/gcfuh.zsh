# covers: omz/completions/_gcfuh
#
# The fixture is the default branch with a dirty tree: b.txt changes a line of
# one commit (c2), a.txt lines of two (c1 and c3), and new.txt is untracked.
_fixture_default_branch "$sandbox"
local c1 c2 c3
c1="$(git -C "$sandbox/w" rev-parse --short HEAD~2)"
c2="$(git -C "$sandbox/w" rev-parse --short HEAD~1)"
c3="$(git -C "$sandbox/w" rev-parse --short HEAD)"

# gcfuh -a places only what is unambiguous; stdin is /dev/null, so the
# confirmation reads nothing and no commit is made. Reduce the plan to
# "section:file" pairs, where a section is a target hash, split or unassigned.
local gcfuh_stubs='_fzf_git_check() { git rev-parse --git-dir >/dev/null 2>&1 }
  _fzf_git_fzf() { cat >/dev/null }
  fzf() { : }'
local plan
plan="$(TESTCWD="$sandbox/w" _isolated "$gcfuh_stubs; gcfuh -a" 2>&1 |
  awk '/^  [0-9a-f]+: /{s=substr($1, 1, length($1) - 1)}
       /^  Split:/{s="split"} /^  Unassigned:/{s="unassigned"}
       /^    /{printf "%s:%s ", s, $1}')"
expect "gcfuh -a assigns single-owner files and leaves split and new files" \
  "$c2:b.txt split:a.txt unassigned:new.txt " "$plan"
expect "gcfuh -a commits nothing without confirmation" \
  "$c3" "$(git -C "$sandbox/w" rev-parse --short HEAD)"

expect "gcfuh -a leaves no globals behind" '' \
  "$(TESTCWD="$sandbox/w" _leak_diff "$gcfuh_stubs; gcfuh -a")"
expect "gcfuh commit-first mode leaves no globals behind" '' \
  "$(TESTCWD="$sandbox/w" _leak_diff "$gcfuh_stubs; gcfuh")"

# Cancelling one file's picker ends the run, and b.txt, which its only commit
# claimed without a picker, is not committed either. stdin answers y, so a run
# that went on to the confirmation would commit it.
expect "gcfuh FILE says a cancelled picker made no fixup commits, and makes none" \
  "⏭️ Selection cancelled. No fixup commits were created."$'\n'"$c3" \
  "$(TESTCWD="$sandbox/w" _isolated "$gcfuh_stubs; gcfuh b.txt a.txt <<< y" 2>&1 | tail -n 1
     git -C "$sandbox/w" rev-parse --short HEAD)"

# Diff previews go through delta when it is installed. fzf runs a preview in
# its own shell, so the stub keeps each --preview gcfuh hands it, answers the
# single-select pickers with their top line and cancels the file picker; the
# test then runs the kept previews the way fzf would, with {} filled in.
local preview_dir="$scratch/previews"
mkdir -p "$preview_dir"
local preview_stub='
  preview_dir="$1"
  _fzf_git_fzf() {
    local prev a
    for a in "$@"; do
      [[ $prev == --preview ]] && print -r -- "$a" > "$(mktemp "$preview_dir/p.XXXXXX")"
      prev=$a
    done
    if (( ${argv[(Ie)--no-multi]} )); then head -n 1; else cat >/dev/null; fi
  }'
# a PATH with only what the previews need, so a delta installed here is absent,
# and one that adds a stub delta marking the output that passed through it
local bare_bin="$scratch/bare-bin" delta_bin="$scratch/delta-bin"
mkdir -p "$bare_bin" "$delta_bin"
local tool
for tool in git cut head cat sed grep xargs less; do ln -sf "${commands[$tool]}" "$bare_bin/$tool"; done
printf '#!/bin/sh\necho DELTA\ncat\n' > "$delta_bin/delta"
chmod +x "$delta_bin/delta"
local bare_path="$bare_bin" delta_path="$delta_bin:$bare_bin"
_run_preview() {  # _run_preview <preview file> <value for {}> <PATH>
  local cmd
  cmd="$(<"$1")"
  cmd="${cmd//\{\}/${(q)2}}"
  ( cd -- "$sandbox/w" &&
    env -i PATH="$3" HOME="$scratch/no-home" GIT_CONFIG_NOSYSTEM=1 "${commands[zsh]}" -f -c "$cmd" )
}
_kept_preview() {  # _kept_preview <pattern>: the file holding the kept preview that has it
  grep -l -- "$1" "$preview_dir"/p.* 2>/dev/null | head -n 1
}
local file_diff diff_preview commit_line
file_diff="$(env -i PATH="$bare_path" HOME="$scratch/no-home" GIT_CONFIG_NOSYSTEM=1 \
  git -C "$sandbox/w" diff --no-ext-diff --color=always -- a.txt)"

rm -f "$preview_dir"/p.*
TESTCWD="$sandbox/w" _isolated "$gcfuh_stubs; $preview_stub; gcfuh" "$preview_dir" >/dev/null 2>&1
diff_preview="$(_kept_preview 'git diff')"
expect "gcfuh's file picker previews a file's diff plainly without delta" \
  "$file_diff" "$(_run_preview "$diff_preview" '  a.txt' "$bare_path")"
expect "gcfuh's file picker previews a file's diff through delta when it is installed" \
  "DELTA"$'\n'"$file_diff" "$(_run_preview "$diff_preview" '  a.txt' "$delta_path")"

commit_line="$(git -C "$sandbox/w" log -1 --format='%h %s' HEAD)"
rm -f "$preview_dir"/p.*
TESTCWD="$sandbox/w" _isolated "$gcfuh_stubs; $preview_stub; gcfuh a.txt" "$preview_dir" >/dev/null 2>&1
diff_preview="$(_kept_preview 'git show')"
file_diff="$(env -i PATH="$bare_path" HOME="$scratch/no-home" GIT_CONFIG_NOSYSTEM=1 \
  git -C "$sandbox/w" show --color=always "${commit_line%% *}" -- a.txt)"
expect "gcfuh's commit picker previews the commit's change to the file plainly without delta" \
  "$file_diff" "$(_run_preview "$diff_preview" "$commit_line" "$bare_path")"
expect "gcfuh's commit picker previews the commit's change to the file through delta when it is installed" \
  "DELTA"$'\n'"$file_diff" "$(_run_preview "$diff_preview" "$commit_line" "$delta_path")"

# The pickers keep the order gcfuh lists targets in while filtering
local picker_probe='
  _fzf_git_fzf() {
    cat >/dev/null
    if (( ${argv[(Ie)--no-sort]} )); then
      print -r -- "picker-order=preserved" >&2
    else
      print -r -- "picker-order=sorted" >&2
    fi
  }'
local picker_command
for picker_command in 'gcfuh' 'gcfuh a.txt'; do
  expect "$picker_command preserves target order while filtering" 'picker-order=preserved' \
    "$(TESTCWD="$sandbox/w" _isolated "$gcfuh_stubs; $picker_probe; $picker_command" 2>&1 |
       grep '^picker-order=')"
done

# The completion says so when there is nothing to complete. As in the fixup
# probe of gciaf's tests, the stub prints only raw (-r) messages: without a
# message format style, those are the only ones zsh shows.
_fixture_git init -q -b main "$sandbox/clean"
_fixture_identity "$sandbox/clean"
_fixture_git -C "$sandbox/clean" commit -q --allow-empty -m C1
expect "gcfuh's completion says so when there are no changes" \
  'message: no staged or unstaged changes' \
  "$(TESTCWD="$sandbox/clean" _isolated '
     fpath=("${fdir:h}/completions" $fpath)
     autoload -Uz _gcfuh
     _arguments() { _gcfuh_changed_files }
     _message() { [[ "$1" == -r ]] && print -r -- "message: $2" }
     _gcfuh')"

# File names that `git status -s` prints in quotes: one with a space, and one
# outside ASCII, which git quotes as "\303\251.txt". Each fixture is a main of
# four commits that add one file each, so every change has a single owner, and
# each case dirties a fresh one, answers y to the confirmation and n to the
# rebase offer, and reads back the fixup commits and what is left uncommitted.
local names names_out
integer names_n=0
_gcfuh_names_fixture() {  # a fresh fixture, left in $names
  names="$sandbox/names-$(( ++names_n ))"
  _fixture_git init -q -b main "$names"
  _fixture_identity "$names"
  mkdir -p "$names/sub"
  local name
  for name in 'my notes.txt' 'é.txt' 'plain.txt' 'sub/in.txt'; do
    print 1 > "$names/$name"
    _fixture_git -C "$names" add -A
    _fixture_git -C "$names" commit -qm "feat: add $name"
  done
}
_gcfuh_names_run() {  # _gcfuh_names_run <directory> <snippet>: run there, answering y then n
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$1" \
    _isolated "$gcfuh_stubs; $2 <<< \$'y\\nn'" 2>&1
}
_gcfuh_names_result() {  # each fixup commit as "subject=files", then what is still uncommitted
  local hash
  for hash in ${(f)"$(git -C "$names" log --reverse --format=%h --grep='^fixup! ')"}; do
    print -rn -- "$(git -C "$names" log -1 --format=%s "$hash")="
    print -rn -- "$(git -C "$names" diff-tree -r -z --no-commit-id --name-only "$hash" | tr '\0' '\n' | paste -sd, -); "
  done
  print -r -- "left: $(git -C "$names" status --porcelain | tr '\n' ' ')"
}

_gcfuh_names_fixture
print 2 >> "$names/my notes.txt"; print 2 >> "$names/é.txt"; print 2 >> "$names/plain.txt"
names_out="$(_gcfuh_names_run "$names" 'gcfuh -a')"
expect "gcfuh -a skips no file whose name git status quotes" 0 \
  "$(print -r -- "$names_out" | grep -c 'Skipping unknown file')"
expect "gcfuh -a makes a fixup commit for a name with a space and one outside ASCII" \
  'fixup! feat: add my notes.txt=my notes.txt; fixup! feat: add plain.txt=plain.txt; fixup! feat: add é.txt=é.txt; left: ' \
  "$(_gcfuh_names_result)"

# git status -z names every path from the top of the repository, and gcfuh runs
# its git commands in the current directory
_gcfuh_names_fixture
print 2 >> "$names/my notes.txt"; print 2 >> "$names/sub/in.txt"
_gcfuh_names_run "$names/sub" 'gcfuh -a' >/dev/null
expect "gcfuh -a finds the same files from a subdirectory" \
  'fixup! feat: add my notes.txt=my notes.txt; fixup! feat: add sub/in.txt=sub/in.txt; left: ' \
  "$(_gcfuh_names_result)"

# A staged rename is two entries in -z output, the new name first
_gcfuh_names_fixture
_fixture_git -C "$names" mv plain.txt 'plain renamed.txt'
_gcfuh_names_run "$names" 'gcfuh -a' >/dev/null
expect "gcfuh -a keeps both halves of a staged rename to a name with a space" \
  'fixup! feat: add plain.txt=plain renamed.txt,plain.txt; left: ' "$(_gcfuh_names_result)"

_gcfuh_names_fixture
_fixture_git -C "$names" mv plain.txt 'sub/plain renamed.txt'
_gcfuh_names_run "$names/sub" 'gcfuh -a' >/dev/null
expect "gcfuh -a keeps both halves of a staged rename from a subdirectory" \
  'fixup! feat: add plain.txt=plain.txt,sub/plain renamed.txt; left: ' "$(_gcfuh_names_result)"

# Commit-first mode: the stub picks the newest commit, then every file listed
_gcfuh_names_fixture
print 2 >> "$names/my notes.txt"; print 2 >> "$names/é.txt"
_gcfuh_names_run "$names" '_fzf_git_fzf() { if (( ${argv[(Ie)--no-multi]} )); then head -n 1; else cat; fi }
  gcfuh' >/dev/null
expect "gcfuh commit-first mode stages the files whose names git status quotes" \
  'fixup! feat: add sub/in.txt=my notes.txt,é.txt; left: ' "$(_gcfuh_names_result)"

# Yes to the rebase offer folds the new fixups after the Rewrite boundary that
# -b named. HEAD~2 names the target once the fixup has moved HEAD, so a rebase
# onto the ref rather than its commit would leave the fixup unfolded.
_gcfuh_names_fixture
print 2 >> "$names/plain.txt"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$names" \
  _isolated "$gcfuh_stubs; GIT_SEQUENCE_EDITOR=: gcfuh -a -b HEAD~2 <<< \$'y\\ny'" >/dev/null 2>&1
expect "gcfuh -b HEAD~2 folds its fixups into their targets when the rebase is accepted" \
  'feat: add my notes.txt|feat: add é.txt|feat: add plain.txt|feat: add sub/in.txt|left: ' \
  "$(git -C "$names" log --reverse --format=%s | tr '\n' '|'; print -r -- "left: $(git -C "$names" status --porcelain)")"

# The completion offers each name as gcfuh takes it, never as git status quotes
# it. _wanted is a stub, so no ZLE session is needed.
_gcfuh_names_fixture
print 2 >> "$names/my notes.txt"; print 2 >> "$names/é.txt"; print 1 > "$names/sub/a:b.txt"
_fixture_git -C "$names" mv plain.txt 'plain renamed.txt'
expect "gcfuh completes the files whose names git status quotes, and a rename's new name" \
  $'../my notes.txt\n../plain renamed.txt\n../é.txt\na:b.txt' \
  "$(_gcfuh_names_run "$names/sub" '
    fpath=("${fdir:h}/completions" $fpath)
    autoload -Uz _gcfuh
    _arguments() { _gcfuh_changed_files }
    _wanted() { print -rl -- "${(@P)argv[-1]}" }
    _gcfuh')"
