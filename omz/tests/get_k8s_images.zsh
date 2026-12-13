# get_k8s_images, driven through a stub kubectl that prints a fixed pod list
local stub_bin="$scratch/stub-bin"
mkdir -p "$stub_bin"
{
  print -r -- '#!/bin/sh'
  print -r -- "cat $sandbox/pods.json"
} > "$stub_bin/kubectl"
chmod +x "$stub_bin/kubectl"
cat > "$sandbox/pods.json" <<'JSON'
{"items":[{"metadata":{"namespace":"ns"},"spec":{"containers":[
  {"image":"registry.io:5000/team/app"},
  {"image":"registry.io:5000/team/app:v3"},
  {"image":"nginx:1.2"},
  {"image":"nginx"}
]}}]}
JSON

# a registry port must not be mistaken for a tag separator
local images
images="$(PATH="$stub_bin:$PATH" _isolated 'get_k8s_images --kind app ns ctx' | tail -n +2 | awk '{print $2"|"$3}' | sort | tr '\n' ' ')"
expect "get_k8s_images splits image and tag" \
  'nginx|(none) nginx|1.2 registry.io:5000/team/app|(none) registry.io:5000/team/app|v3 ' \
  "$images"
expect "get_k8s_images with an unknown container kind gives a usage error" \
  $'🔴 get_k8s_images: unknown container kind: side\nRun \'get_k8s_images --help\' for usage.\nrc=1' \
  "$(PATH="$stub_bin:$PATH" _isolated 'get_k8s_images --kind app,side ns ctx; print -r -- "rc=$?"' 2>&1)"
# The table goes through several pipes, whose last program succeeds whatever
# the ones before it did
local down_bin="$sandbox/down-bin"
mkdir -p "$down_bin"
_failing_stub "$down_bin/kubectl"
_images_rc() {  # _images_rc <kubectl stub's directory> <args>: the status alone
  PATH="$1:$PATH" _isolated_rc 'get_k8s_images "$@"' "${@:2}"
}
expect "get_k8s_images returns 0 for one namespace" rc=0 "$(_images_rc "$stub_bin" ns ctx)"
expect "get_k8s_images returns 0 for every namespace" rc=0 "$(_images_rc "$stub_bin" - ctx)"
expect "get_k8s_images fails for one namespace when kubectl does" rc=1 "$(_images_rc "$down_bin" ns ctx)"
expect "get_k8s_images fails for every namespace when kubectl does" rc=1 "$(_images_rc "$down_bin")"
expect "get_k8s_images leaves no globals behind" '' \
  "$(PATH="$stub_bin:$PATH" _leak_diff 'get_k8s_images --kind app,init a-namespace a-context')"

# The table goes through `column`, which a small Debian or Ubuntu image lacks.
# $nocol_bin is a whole PATH without it: zsh and ls, which the harness needs,
# and stubs of kubectl and jq that record being called.
local nocol_bin="$sandbox/nocol-bin" nocol_log="$sandbox/called"
mkdir -p "$nocol_bin"
ln -s "${commands[zsh]}" "${commands[ls]}" "$nocol_bin/"
print -r -- "#!/bin/sh
echo \"\${0##*/}\" >> $nocol_log" > "$nocol_bin/kubectl"
cp "$nocol_bin/kubectl" "$nocol_bin/jq"
chmod +x "$nocol_bin/kubectl" "$nocol_bin/jq"
expect "get_k8s_images says column is required, and fails before it calls kubectl" \
  $'🔴 get_k8s_images: column is required, but not found.\nrc=1\ncalled: ' \
  "$(PATH="$nocol_bin" _isolated 'get_k8s_images --kind app ns ctx; print -r -- "rc=$?"' 2>&1
     print -r -- "called: $(cat "$nocol_log" 2>/dev/null)")"
