# covers: fzf/fzf-git.sh
#
# gaf stages what is picked in fzf-git's file picker, which returns a name as
# `git status --short` shows it: in double quotes, with a backslash before each
# double quote and backslash, when it holds a space or one of those two. The
# picker is the real one up to fzf, which a stub stands in for: it picks the
# lines a check names, so a line git does not show that way picks nothing.
local names_repo="$sandbox/names"
_fixture_git init -q -b main "$names_repo"
_fixture_identity "$names_repo"
_fixture_git -C "$names_repo" commit -q --allow-empty -m C1

_gaf_run() {  # _gaf_run <repo> [line]...: gaf's status, with any error; with no line, the picker is cancelled
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$1" _isolated '
    export NO_COLOR=1
    source "${fdir:h:h}/fzf/fzf-git.sh" --run check
    picks=("$@")
    _fzf_git_fzf() {
      if (( ${#picks} )); then grep -xF -- "${(F)picks}"; else cat >/dev/null; return 130; fi
    }
    gaf
    print -r -- "rc=$?"' "${@:2}" 2>&1
}
_gaf_staged() {  # _gaf_staged [line]...: _gaf_run in $names_repo, then each file it staged, unstaged again
  _gaf_run "$names_repo" "$@"
  git -C "$names_repo" diff --cached --name-only -z | tr '\0' '\n'
  _fixture_git -C "$names_repo" reset -q
}

print 1 > "$names_repo/my notes.txt"
expect "gaf stages a picked file whose name has a space" \
  $'rc=0\nmy notes.txt' "$(_gaf_staged '?? "my notes.txt"')"

# git escapes a double quote and a backslash inside its quotes. The last name
# holds shell syntax that is never closed, which git leaves as it is.
mkdir -p "$names_repo/sub dir"
local file line
for file line in \
    'a"b.txt'            '?? "a\"b.txt"' \
    'back\slash.txt'     '?? "back\\slash.txt"' \
    '\" both.txt'        '?? "\\\" both.txt"' \
    'é é.txt'            '?? "é é.txt"' \
    'sub dir/a note.txt' '?? "sub dir/a note.txt"' \
    'a `tick $(x.txt'    '?? "a `tick $(x.txt"'; do
  print 1 > "$names_repo/$file"
  expect "gaf stages $file, which git shows in quotes" \
    "rc=0"$'\n'"$file" "$(_gaf_staged "$line")"
done

# git add reads its arguments as patterns, so a name can match other files too
print 1 > "$names_repo/all *.txt"
print 1 > "$names_repo/all 1.txt"
expect "gaf stages only the picked file when its name matches another as a pattern" \
  $'rc=0\nall *.txt' "$(_gaf_staged '?? "all *.txt"')"

# git quotes no name for its single quotes, so these are not its quotes to undo
for file in plain.txt "it's.txt" "a'b'c.txt"; do
  print 1 > "$names_repo/$file"
  expect "gaf stages $file, which git shows as it is" \
    "rc=0"$'\n'"$file" "$(_gaf_staged "?? $file")"
done

expect "gaf stages every file picked at once, quoted or not" \
  $'rc=0\na\'b\'c.txt\nback\\slash.txt\nmy notes.txt\nplain.txt' \
  "$(_gaf_staged '?? "my notes.txt"' '?? plain.txt' '?? "back\\slash.txt"' "?? a'b'c.txt")"

expect "gaf stages nothing and returns 1 when the picker is cancelled" \
  'rc=1' "$(_gaf_staged)"

# A rename is listed as "<old> -> <new>". Here it is staged already, and gaf has
# to stage what changed in the file since.
local renamed="$sandbox/renamed"
_fixture_git init -q -b main "$renamed"
_fixture_identity "$renamed"
print -l 1 2 3 4 5 > "$renamed/plain.txt"
_fixture_git -C "$renamed" add -A
_fixture_git -C "$renamed" commit -qm C1
_fixture_git -C "$renamed" mv plain.txt 'my renamed.txt'
print 6 >> "$renamed/my renamed.txt"
expect "gaf stages a file renamed to a name with a space" \
  $'rc=0\nR  plain.txt -> "my renamed.txt"' \
  "$(_gaf_run "$renamed" 'RM plain.txt -> "my renamed.txt"'; git -C "$renamed" status --porcelain)"

expect "gaf leaves no globals behind" '' "$(TESTCWD="$names_repo" _leak_diff '
  _fzf_git_files() { print -rl -- "\"my notes.txt\"" plain.txt }
  gaf')"
