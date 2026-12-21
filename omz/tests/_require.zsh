# Minimal mode leaves out programs such as gh and cz, so a function that needs
# one says so through _require rather than fail with a bare command-not-found.
# The line names the function that needs the command, past any helper between.
expect "_require names the function and the first missing command, and fails" \
  $'🔴 needs_it: no-such-cmd is required, but not found.\nrc=1' \
  "$(_isolated 'needs_it() { _require zsh no-such-cmd other-missing }
    needs_it; print -r -- "rc=$?"' 2>&1)"
expect "_require called through a helper names the function above the helpers" \
  $'🔴 needs_it: no-such-cmd is required, but not found.\nrc=1' \
  "$(_isolated '_helper() { _require no-such-cmd }; needs_it() { _helper }
    needs_it; print -r -- "rc=$?"' 2>&1)"
expect "_require called with no function above it names itself" \
  $'🔴 _require: no-such-cmd is required, but not found.\nrc=1' \
  "$(_isolated '_require no-such-cmd; print -r -- "rc=$?"' 2>&1)"
# A key's widget has no function above it, so it gives the name of its key
expect "_require --for names what it is given when no function is above it" \
  $'🔴 CTRL-G P: no-such-cmd is required, but not found.\nrc=1' \
  "$(_isolated '_widget() { _require --for "CTRL-G P" zsh no-such-cmd }
    _widget; print -r -- "rc=$?"' 2>&1)"
expect "_require --for still names a function above the helpers" \
  $'🔴 needs_it: no-such-cmd is required, but not found.\nrc=1' \
  "$(_isolated '_helper() { _require --for "CTRL-G P" no-such-cmd }; needs_it() { _helper }
    needs_it; print -r -- "rc=$?"' 2>&1)"
expect "_require --for succeeds when every command is found" 'rc=0' \
  "$(_isolated '_require --for "CTRL-G P" zsh; print -r -- "rc=$?"' 2>&1)"
