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

# The status of every subcommand, with the real jq and column behind a stand-in
# kubectl. It prints an empty list, and fails for the resource named in
# $K8_DOWN, or for anything when that is "all".
local k8_stub="$sandbox/stub"
mkdir -p "$k8_stub"
_failing_stub "$k8_stub/down"
cat > "$k8_stub/kubectl" <<'SH'
#!/bin/sh
case " all $* " in
  *" ${K8_DOWN:-none} "*) exec "${0%/*}/down" ;;
esac
echo '{"items":[]}'
SH
chmod +x "$k8_stub/kubectl"
_k8_rc() {  # _k8_rc <resource that fails> <subcommand>: the status alone
  K8_DOWN="$1" PATH="$k8_stub:$PATH" _isolated_rc "k8 $2"
}
local k8_query
for k8_query in bad events exposed flapping ingress nodes finalizers 'top cpu' 'top mem'; do
  expect "k8 $k8_query returns 0 when kubectl succeeds" rc=0 "$(_k8_rc '' "$k8_query")"
  expect "k8 $k8_query fails when kubectl does" rc=1 "$(_k8_rc all "$k8_query")"
done
expect "k8 ingress returns 0 without the IngressRoute CRD" rc=0 "$(_k8_rc ingressroute ingress)"
expect "k8 ingress fails when only the Ingress query does" rc=1 "$(_k8_rc ingress ingress)"
