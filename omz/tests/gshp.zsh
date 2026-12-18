# gshp shows the patch of the ref it is given. tests/_git_history.zsh checks its
# completion.
_fixture_git init -q -b main "$sandbox/g"
_fixture_identity "$sandbox/g"
print 1 > "$sandbox/g/f"
_fixture_git -C "$sandbox/g" add -A
_fixture_git -C "$sandbox/g" commit -q -m C1
_fixture_git -C "$sandbox/g" branch feature
print 2 >> "$sandbox/g/f"
_fixture_git -C "$sandbox/g" commit -q -am 'fix: C2'

expect "gshp prints the patch of HEAD when given no ref" \
  "1" \
  "$(TESTCWD="$sandbox/g" _isolated 'gshp | grep -c "^+2$"')"
expect "gshp prints the patch of the ref it is given" \
  "1" \
  "$(TESTCWD="$sandbox/g" _isolated 'gshp feature | grep -c "^+1$"')"
expect "gshp --help prints its usage and returns 0" \
  "rc=0" \
  "$(TESTCWD="$sandbox/g" _isolated 'gshp --help >/dev/null; print -r -- "rc=$?"')"
