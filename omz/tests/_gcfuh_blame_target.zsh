# _gcfuh_blame_target: blame only the lines the diff actually removes, and
# return the newest on-branch commit among them
local w="$sandbox/feat/w" blame_out expected_blame
_fixture_feature_branch "$sandbox/feat"
printf 'a\nb\nc\n' > "$w/blame.txt"
_fixture_git -C "$w" add -A
_fixture_git -C "$w" commit -qm "add blame.txt"
printf 'a\nB\nc\n' > "$w/blame.txt"          # modify line 2, committed by the above
expected_blame="$(git -C "$w" log -1 --format='%h %s' -- blame.txt)"
blame_out="$(TESTCWD="$w" _isolated 'boundary=$(git_find_branch_base); _gcfuh_blame_target blame.txt "$boundary"')"
expect "_gcfuh_blame_target picks the commit that owns the changed line" \
  "$expected_blame" "$blame_out"

# A line of the message body that starts as a Fixup's subject does leaves the
# commit a fixup target: git's autosquash reads only the subject
printf 'a\nb\n' > "$w/body.txt"
_fixture_git -C "$w" add body.txt
_fixture_git -C "$w" commit -qm "add body.txt" -m "fixup! C3"
printf 'a\nB\n' > "$w/body.txt"
blame_out="$(TESTCWD="$w" _isolated 'boundary=$(git_find_branch_base); _gcfuh_blame_target body.txt "$boundary"')"
expect "_gcfuh_blame_target keeps a commit whose message body has a line like a Fixup's subject" \
  "$(git -C "$w" log -1 --format='%h %s' -- body.txt)" "$blame_out"
_fixture_git -C "$w" checkout -q -- body.txt

# pure additions have no committed lines to blame, so nothing is suggested
printf 'a\nb\nc\nd\n' > "$w/blame.txt"        # append only
blame_out="$(TESTCWD="$w" _isolated 'boundary=$(git_find_branch_base); _gcfuh_blame_target blame.txt "$boundary"')"
expect "_gcfuh_blame_target suggests nothing for a pure addition" '' "$blame_out"

# on the default branch with no boundary, every blamed commit is listed
w="$sandbox/default/w"
_fixture_default_branch "$sandbox/default"
blame_out="$(TESTCWD="$w" _isolated '_gcfuh_blame_target a.txt ""' | cut -d' ' -f1 | tr '\n' ' ')"
expect "_gcfuh_blame_target lists every blamed commit newest first, root included" \
  "$(git -C "$w" rev-parse --short HEAD) $(git -C "$w" rev-parse --short HEAD~2) " "$blame_out"
