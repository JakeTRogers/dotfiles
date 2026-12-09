# covers: omz/functions/gdus omz/completions/_gdu omz/completions/_gdus omz/completions/_gcfuh
#
# gdu and gdus complete through gcfuh's _gcfuh_changed_files, and say so when
# there is nothing to complete. The stub prints only raw (-r) messages: without
# a message format style, those are the only ones zsh shows.
local changes_probe='
  fpath=("${fdir:h}/completions" $fpath)
  autoload -Uz _gdu _gdus _gcfuh
  _arguments() { _gcfuh_changed_files }
  _message() { [[ "$1" == -r ]] && print -r -- "message: $2" }'
_fixture_git init -q -b main "$sandbox/w"
_fixture_identity "$sandbox/w"
_fixture_git -C "$sandbox/w" commit -q --allow-empty -m C1
local changes_completion changes_message
for changes_completion changes_message in \
    _gdu 'no unstaged changes' \
    _gdus 'no staged changes'; do
  expect "${changes_completion#_} says so when there are no changes" \
    "message: $changes_message" \
    "$(TESTCWD="$sandbox/w" _isolated "$changes_probe; $changes_completion")"
done
