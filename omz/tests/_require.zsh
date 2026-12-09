# Minimal mode leaves out programs such as gh and cz, so a function that needs
# one says so through _require rather than fail with a bare command-not-found.
expect "_require names the first missing command and fails" \
  $'🔴 no-such-cmd is required, but not found.\nrc=1' \
  "$(_isolated '_require zsh no-such-cmd other-missing; print -r -- "rc=$?"' 2>&1)"
