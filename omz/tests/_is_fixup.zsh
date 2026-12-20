# _is_fixup: the one rule for which commit subjects are Fixups, as git's
# autosquash reads them
local subject
for subject in 'fixup! feat: add a' 'amend! feat: add a' 'squash! feat: add a' 'fixup! fixup! feat: add a'; do
  _isolated '_is_fixup "$1"' "$subject"
  expect "_is_fixup accepts \"$subject\"" 0 "$?"
done
for subject in 'feat: add a' 'fixup!feat: add a' 'Fixup! feat: add a' 'feat: fixup! a' ''; do
  _isolated '_is_fixup "$1"' "$subject"
  expect "_is_fixup rejects \"$subject\"" 1 "$?"
done
