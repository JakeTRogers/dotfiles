# _is_bump: the one rule for which commit subjects gship takes for a bump commit's
local subject
for subject in 'bump: version 1.0.0 → 1.1.0' 'bump: requests to 2.32'; do
  _isolated '_is_bump "$1"' "$subject"
  expect "_is_bump accepts \"$subject\"" 0 "$?"
done
for subject in 'fixup! bump: version 1.0.0 → 1.1.0' 'build: bump: a' 'bumped: a' 'bump a' ''; do
  _isolated '_is_bump "$1"' "$subject"
  expect "_is_bump rejects \"$subject\"" 1 "$?"
done
