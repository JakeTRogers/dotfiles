expect "k8 flapping leaves no globals behind" '' "$(_leak_diff 'k8 flapping -n somewhere')"

# Five subcommands print their table through `column`, which a small Debian or
# Ubuntu image lacks. $k8_bin is a whole PATH without it: zsh and ls, which the
# harness needs, and stubs of kubectl and jq that record being called.
local k8_bin="$sandbox/bin" k8_log="$sandbox/called"
mkdir -p "$k8_bin"
ln -s "${commands[zsh]}" "${commands[ls]}" "$k8_bin/"
print -r -- "#!/bin/sh
echo \"\${0##*/}\" >> $k8_log" > "$k8_bin/kubectl"
cp "$k8_bin/kubectl" "$k8_bin/jq"
chmod +x "$k8_bin/kubectl" "$k8_bin/jq"
expect "k8 says column is required, and fails before it calls kubectl" \
  $'🔴 k8: column is required, but not found.\nrc=1\ncalled: ' \
  "$(PATH="$k8_bin" _isolated 'k8 flapping; print -r -- "rc=$?"' 2>&1
     print -r -- "called: $(cat "$k8_log" 2>/dev/null)")"
# The other three print what kubectl prints, so they run without it
expect "k8 bad, events and top run without column" \
  $'rc=0\nrc=0\nrc=0\ncalled: kubectl kubectl kubectl' \
  "$(PATH="$k8_bin" _isolated 'for query in bad events "top cpu"; do k8 ${=query}; print -r -- "rc=$?"; done' 2>&1
     print -r -- "called: ${(f)"$(cat "$k8_log" 2>/dev/null)"}")"
