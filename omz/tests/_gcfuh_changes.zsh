# _gcfuh_changes: each changed file's name and old name, as git commands in the
# current directory take them. The fixture has a rename across directories to a
# name with a space, a change to a name outside ASCII, and an untracked
# directory, which is one entry unless --untracked-files=all is given.
local gch="$sandbox/changes"
_fixture_git init -q -b main "$gch"
_fixture_identity "$gch"
mkdir -p "$gch/sub" "$gch/new"
print 1 > "$gch/old.txt"
print 1 > "$gch/é.txt"
print 1 > "$gch/sub/in.txt"
_fixture_git -C "$gch" add -A
_fixture_git -C "$gch" commit -qm C1
_fixture_git -C "$gch" mv old.txt 'sub/my notes.txt'
print 2 >> "$gch/é.txt"
print 2 >> "$gch/sub/in.txt"
print 1 > "$gch/new/a.txt"
_gch_run() {  # _gch_run <directory> [options]: one "name<old name" per changed file
  TESTCWD="$1" _isolated '
    local file old_name
    for file old_name in "${(@0)$(_gcfuh_changes "$@")}"; do
      [[ -n $file ]] && print -r -- "$file<$old_name"
    done' "${@:2}"
}

expect "_gcfuh_changes names each file once, with the old name of a rename" \
  $'sub/in.txt<\nsub/my notes.txt<old.txt\né.txt<\nnew/<' "$(_gch_run "$gch")"
expect "_gcfuh_changes names the same files from a subdirectory" \
  $'in.txt<\nmy notes.txt<../old.txt\n../é.txt<\n../new/<' "$(_gch_run "$gch/sub")"
expect "_gcfuh_changes passes its options on to git status" \
  $'sub/in.txt<\nsub/my notes.txt<old.txt\né.txt<\nnew/a.txt<' "$(_gch_run "$gch" --untracked-files=all)"
_fixture_git -C "$gch" add -A
_fixture_git -C "$gch" commit -qm C2
expect "_gcfuh_changes prints nothing when there are no changes" '' "$(_gch_run "$gch")"
