# delta_toggle exports DELTA_FEATURES in the calling shell
_toggled() { _isolated "unset DELTA_FEATURES; { $1; } >/dev/null 2>&1; print -r -- \$? \${DELTA_FEATURES-unset}"; }
expect "delta_toggle turns a view on from its first letter" '0 +line-numbers' "$(_toggled 'delta_toggle l')"
expect "delta_toggle keeps the views already on" '0 +line-numbers side-by-side' \
  "$(_toggled 'delta_toggle l; delta_toggle s')"
expect "delta_toggle turns a view off again" '0 unset' "$(_toggled 'delta_toggle l; delta_toggle line')"
expect "delta_toggle reset clears every view" '0 unset' "$(_toggled 'delta_toggle k; delta_toggle r')"
expect "delta_toggle exports for the commands it is meant to affect" '+side-by-side' \
  "$(_isolated 'unset DELTA_FEATURES; delta_toggle s >/dev/null; printenv DELTA_FEATURES')"
expect "delta_toggle rejects an unknown view" '1 unset' "$(_toggled 'delta_toggle x')"
expect "delta_toggle with two views gives a usage error and turns neither on" \
  $'🔴 delta_toggle: unexpected argument: s\nRun \'delta_toggle --help\' for usage.\n1 unset' \
  "$(_isolated 'unset DELTA_FEATURES; delta_toggle l s 2>&1; print -r -- $? ${DELTA_FEATURES-unset}')"
expect "delta_toggle leaves a replacing DELTA_FEATURES alone" '1 mine' \
  "$(_toggled 'export DELTA_FEATURES=mine; delta_toggle l')"
