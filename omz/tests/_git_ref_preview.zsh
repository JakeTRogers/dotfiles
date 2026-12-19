# _git_ref_preview shows what is highlighted in a Tab completion list: the
# recent commits of a branch or tag, the diff of any other commit, and nothing
# for an entry that is not a ref. The fixture is the default branch, main, with
# "feat: add a", "feat: add b" and "feat: extend a", and with
#   v1       a tag on "feat: add a"
#   feat/a&b a branch with one commit more, "fix: both"
#   shared   a branch of the remote origin alone, on "feat: add b"
#   side     a branch with the merge commit "merge: side"
# and a file named like no ref. Each check runs where delta is not installed,
# but for the two that say so.
_fixture_default_branch "$sandbox"
local ref_repo="$sandbox/w" ref_bin="$sandbox/ref-bin"
(
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
  set -e
  cd "$ref_repo"
  git commit -qam 'feat: change both'
  git tag v1 main~3
  git checkout -qb 'feat/a&b'
  print both > both.txt; git add both.txt; git commit -qm 'fix: both'
  git checkout -qb side main
  git merge -q --no-ff -m 'merge: side' 'feat/a&b'
  git checkout -q main
  git update-ref refs/remotes/origin/main main~1
  git update-ref refs/remotes/origin/shared main~2
  git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
) >>"$setup_log" 2>&1 || _fixture_failed "ref preview"

# A PATH with git alone and a home without programs, so a delta on this machine
# is not found
mkdir -p "$ref_bin/git" "$ref_bin/delta" "$sandbox/home" "$sandbox/delta-home/.local/bin"
ln -s "${commands[git]}" "$ref_bin/git/git"
print -r -- '#!/bin/sh
echo "through delta $*"
cat' > "$ref_bin/delta/delta"
chmod +x "$ref_bin/delta/delta"
ln -s "$ref_bin/delta/delta" "$sandbox/delta-home/.local/bin/delta"
# _ref_preview <entry> [bin directory [home]]: what the preview prints, errors
# included, without its colors
_ref_preview() {
  TESTCWD="$ref_repo" _isolated '
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null HOME=$4
    path=($2 $3)
    _git_ref_preview "$1" 2>&1; print -r -- "rc=$?"' "$1" "$ref_bin/git" "${2:-}" "${3:-$sandbox/home}" |
    sed $'s/\e\\[[0-9;]*[mK]//g'
}
# The subjects of the commits in a log, in order
_ref_subjects() { _ref_preview "$@" | grep -oE '(feat|fix|merge): .*' | paste -sd '|' -; }

expect "a branch shows its recent commits" \
  'feat: change both|feat: extend a|feat: add b|feat: add a' "$(_ref_subjects main)"
expect "a name with characters the shell acts on is one name" \
  'fix: both|feat: change both|feat: extend a|feat: add b|feat: add a' "$(_ref_subjects 'feat/a&b')"
expect "zsh's quoting is taken off a name, and a description is left out" \
  'fix: both|feat: change both|feat: extend a|feat: add b|feat: add a' "$(_ref_subjects 'feat/a\&b  -- branch')"
expect "a tag shows its recent commits" 'feat: add a' "$(_ref_subjects v1)"
expect "a remote branch shows its recent commits" \
  'feat: extend a|feat: add b|feat: add a' "$(_ref_subjects 'origin/main ')"
expect "a branch that is on a remote alone, as git switch offers it, shows its recent commits" \
  'feat: add b|feat: add a' "$(_ref_subjects shared)"
expect "the end of a range is the name" 'feat: add a' "$(_ref_subjects 'main..v1')"

local ref_commit="$(git -C "$ref_repo" rev-parse --short main~2)" ref_merge="$(git -C "$ref_repo" rev-parse --short side)"
# The diff's own lines: what a commit changed, without its header
_ref_diff() { _ref_preview "$@" | grep -E '^[-+][^-+]|^through|^rc=' | paste -sd '|' -; }
expect "a commit shows its diff, in git's own words without delta" '+b1|+b2|rc=0' \
  "$(_ref_diff "$ref_commit  -- feat: add b")"
expect "a commit shows its author, date and message above its diff" 'Author: t <t@t>|Date:|feat: add b|+b1' \
  "$(_ref_preview "$ref_commit  -- feat: add b" | grep -oE '^(Author: .*|Date:)|^    feat: add b$|^\+b1' | sed 's/^    //' | paste -sd '|' -)"
expect "the commit that HEAD and its like name shows its diff" '+b1|+b2|rc=0' "$(_ref_diff 'HEAD~2  -- feat: add b')"
expect "a merge commit shows what it brought in" '+both|rc=0' "$(_ref_diff "$ref_merge")"
expect "a commit's diff goes through delta where it is installed" 'through delta --paging=never' \
  "$(_ref_preview "$ref_commit" "$ref_bin/delta" | grep -oE '^through delta --paging=never')"
expect "delta is found in ~/.local/bin when PATH lacks it, as in a tmux popup" 'through delta --paging=never' \
  "$(_ref_preview "$ref_commit" '' "$sandbox/delta-home" | grep -oE '^through delta --paging=never')"
expect "without delta the diff is in git's colors" '2' \
  "$(TESTCWD="$ref_repo" _isolated \
    'path=("$1") HOME=$2 GIT_CONFIG_GLOBAL=/dev/null; _git_ref_preview "$3"' "$ref_bin/git" "$sandbox/home" "$ref_commit" | grep -c $'^\e\\[32m+')"
_ref_escapes() {  # _ref_escapes <entry> [bin directory]: yes or no, whether the preview has escape sequences
  TESTCWD="$ref_repo" _isolated 'path=($2 $3) HOME=$4 GIT_CONFIG_GLOBAL=/dev/null; _git_ref_preview "$1" 2>&1' \
    "$1" "$ref_bin/git" "${2:-}" "$sandbox/home" | grep -q $'\e' && print yes || print no
}
expect "a branch is in color, although fzf reads it through a pipe" 'yes' "$(_ref_escapes main)"
expect "a branch is without color with NO_COLOR" 'no' "$(NO_COLOR=1 _ref_escapes main)"
expect "a commit is without color with NO_COLOR" 'no' "$(NO_COLOR=1 _ref_escapes "$ref_commit")"
expect "a commit's diff does not go through delta, which would color it, with NO_COLOR" '+b1|+b2|rc=0' \
  "$(NO_COLOR=1 _ref_diff "$ref_commit" "$ref_bin/delta")"

# Not a ref: options, files (also one whose name starts like a ref, or is a
# pattern that would match one), a remote, a subcommand, no repository
local ref_entry
for ref_entry in --track -05 a.txt 'main copy.txt' 'main\ copy.txt' '*' 'sha*' origin feat add '' ' '; do
  expect "an entry that is not a ref has an empty preview: ${(qq)ref_entry}" 'rc=0' "$(_ref_preview "$ref_entry")"
done
expect "outside a repository every preview is empty" 'rc=0' "$(ref_repo="$sandbox" _ref_preview main)"

# Every character git allows in a ref's name, put to use as a shell would
local ref_hostile
for ref_hostile in 'x$(id>ran)' 'x;id>ran' 'x`id>ran`' "x'\$(id>ran)'" '$(id>ran)'; do
  git -C "$ref_repo" update-ref "refs/heads/$ref_hostile" v1
  expect "nothing in a ref's name is run: $ref_hostile" 'feat: add a' "$(_ref_subjects "$ref_hostile")"
  expect "nothing in a ref's name is run: ${(q)ref_hostile}" 'feat: add a' "$(_ref_subjects "${(q)ref_hostile}")"
done
expect "no ref's name left a file behind" 'no' "$([[ -e "$ref_repo/ran" ]] && print yes || print no)"

expect "_git_ref_preview leaves no globals behind" '' \
  "$(TESTCWD="$ref_repo" HOME="$sandbox/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
     _leak_diff "_git_ref_preview 'main..v1  -- tag'; _git_ref_preview shared; _git_ref_preview $ref_commit")"
