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
expect "get_k8s_images leaves no globals behind" '' \
  "$(PATH="$stub_bin:$PATH" _leak_diff 'get_k8s_images --kind app,init a-namespace a-context')"
