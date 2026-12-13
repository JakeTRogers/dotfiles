expect "decode_jwt --raw leaves no globals behind" '' "$(_leak_diff '
  h=$(printf %s "{\"alg\":\"none\"}" | base64 -w0 | tr "+/" "-_" | tr -d "=")
  p=$(printf %s "{\"sub\":\"x\"}" | base64 -w0 | tr "+/" "-_" | tr -d "=")
  decode_jwt --raw "$h.$p.AAAA"')"

# `--` ends the options, and the argument after it is the token or its file,
# even when the file's name starts with `-`. The stub yq only gets decode_jwt
# past _require: --raw never calls it.
local jwt_bin="$sandbox/bin" jwt_dir="$sandbox/tokens" jwt jwt_json='{"header":{"alg":"none"},"payload":{"sub":"x"}}'
mkdir -p "$jwt_bin" "$jwt_dir"
print -r -- '#!/bin/sh' > "$jwt_bin/yq"
chmod +x "$jwt_bin/yq"
jwt="$(printf %s '{"alg":"none"}' | base64 -w0 | tr '+/' '-_' | tr -d '=')"
jwt+=".$(printf %s '{"sub":"x"}' | base64 -w0 | tr '+/' '-_' | tr -d '=').AAAA"
print -r -- "$jwt" > "$jwt_dir/-token.txt"
_jwt_raw() {  # _jwt_raw <args>: decode_jwt --raw with them, its output on one line
  PATH="$jwt_bin:$PATH" TESTCWD="$jwt_dir" _isolated "decode_jwt --raw $*" 2>&1 | jq -c . 2>&1
}
expect "decode_jwt decodes a token" "$jwt_json" "$(_jwt_raw "$jwt")"
expect "decode_jwt decodes the token after --" "$jwt_json" "$(_jwt_raw -- "$jwt")"
expect "decode_jwt reads a file named -token.txt after --" "$jwt_json" "$(_jwt_raw -- -token.txt)"
