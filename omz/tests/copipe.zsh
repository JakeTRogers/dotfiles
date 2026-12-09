expect "copipe leaves no globals behind" '' \
  "$(_leak_diff 'print x | copipe --preset explain --allow-tool shell --show-prompt')"
