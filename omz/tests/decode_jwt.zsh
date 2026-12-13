expect "decode_jwt --raw leaves no globals behind" '' "$(_leak_diff '
  h=$(printf %s "{\"alg\":\"none\"}" | base64 -w0 | tr "+/" "-_" | tr -d "=")
  p=$(printf %s "{\"sub\":\"x\"}" | base64 -w0 | tr "+/" "-_" | tr -d "=")
  decode_jwt --raw "$h.$p.AAAA"')"

# `--` ends the options, and the argument after it is the token or its file,
# even when the file's name starts with `-`. The stub yq prints what it is given,
# so --yaml shows the JSON that yq would read.
local jwt_bin="$sandbox/bin" jwt_dir="$sandbox/tokens" jwt jwt_json='{"header":{"alg":"none"},"payload":{"sub":"x"}}'
mkdir -p "$jwt_bin" "$jwt_dir"
print -r -- $'#!/bin/sh\nexec cat' > "$jwt_bin/yq"
chmod +x "$jwt_bin/yq"
_jwt_token() {  # _jwt_token <payload> [header]: an unsigned token that holds them
  local part unsigned='{"alg":"none"}'
  for part in "${2:-$unsigned}" "$1"; do
    printf %s "$part" | base64 -w0 | tr '+/' '-_' | tr -d '='
    printf .
  done
  printf AAAA
}
jwt="$(_jwt_token '{"sub":"x"}')"
print -r -- "$jwt" > "$jwt_dir/-token.txt"
_jwt_raw() {  # _jwt_raw <args>: decode_jwt --raw with them, its output on one line
  PATH="$jwt_bin:$PATH" TESTCWD="$jwt_dir" _isolated "decode_jwt --raw $*" 2>&1 | jq -c . 2>&1
}
expect "decode_jwt decodes a token" "$jwt_json" "$(_jwt_raw "$jwt")"
expect "decode_jwt decodes the token after --" "$jwt_json" "$(_jwt_raw -- "$jwt")"
expect "decode_jwt reads a file named -token.txt after --" "$jwt_json" "$(_jwt_raw -- -token.txt)"

# Output that names what is wrong, and the status to match
_jwt_status() {  # _jwt_status <args>: decode_jwt with them, its output and then its status
  PATH="$jwt_bin:$PATH" TESTCWD="$jwt_dir" _isolated "decode_jwt $*" 2>&1
  print -r -- "status $?"
}
local arg
for arg in stray abcd.efgh; do
  expect "decode_jwt refuses $arg, which does not have three parts" \
    $'🔴 decode_jwt: invalid JWT format.\nstatus 1' "$(_jwt_status "$arg")"
done
for arg in --raw --json --yaml; do
  expect "decode_jwt $arg refuses a token whose parts are not JSON" \
    $'🔴 decode_jwt: failed to decode JWT parts.\nstatus 1' "$(_jwt_status "$arg" abcd.abcd.abcd)"
done

# A stray A at the end of a part, for each length that base64url text can have.
# It makes the first a length that none can have, and there GNU base64 prints the
# whole JSON before it fails. In the other two it decodes to a NUL, with status 0.
local claims intact
for claims in '{"sub":"ab"}' '{"sub":"abc"}' '{"sub":"abcd"}'; do
  intact="$(_jwt_token "$claims" "$claims")"
  expect "decode_jwt decodes a token that holds $claims" \
    "{\"header\":$claims,\"payload\":$claims}" "$(_jwt_raw "$intact")"
  for arg in --raw --json --yaml; do
    expect "decode_jwt $arg refuses a stray A after the payload $claims" \
      $'🔴 decode_jwt: failed to decode JWT parts.\nstatus 1' \
      "$(_jwt_status "$arg" "${intact%.*}A.${intact##*.}")"
    expect "decode_jwt $arg refuses a stray A after the header $claims" \
      $'🔴 decode_jwt: failed to decode JWT parts.\nstatus 1' \
      "$(_jwt_status "$arg" "${intact%%.*}A.${intact#*.}")"
  done
done

# JSON escapes in a claim are the token's own: sub holds a newline, q a backslash
claims='{"sub":"a\nb","q":"c\\d"}'
local escaped="$(_jwt_token "$claims")"
for arg in --raw --json --yaml; do
  expect "decode_jwt $arg keeps the escapes in a claim" "$claims"$'\nstatus 0' \
    "$(PATH="$jwt_bin:$PATH" _isolated "decode_jwt $arg $escaped" 2>&1 | jq -c .payload 2>&1
       print -r -- "status ${pipestatus[1]}")"
done

# A yq that fails, and a jq that combines the parts, which is the jq -n call, and
# then fails to print them, leaving yq to succeed on no input
local failing_yq="$sandbox/failing-yq" failing_jq="$sandbox/failing-jq"
mkdir -p "$failing_yq" "$failing_jq"
print -r -- $'#!/bin/sh\ncat > /dev/null\nexit 1' > "$failing_yq/yq"
print -r -- $'#!/bin/sh\n[ "$1" = -n ] && exec '"${(q)commands[jq]}"$' "$@"\ncat > /dev/null\nexit 1' > "$failing_jq/jq"
chmod +x "$failing_yq/yq" "$failing_jq/jq"
expect "decode_jwt --yaml fails when yq does" 'status 1' \
  "$(jwt_bin="$failing_yq" _jwt_status --yaml "$jwt")"
for arg in --json --yaml; do
  expect "decode_jwt $arg fails when jq does" 'status 1' \
    "$(jwt_bin="$failing_jq:$jwt_bin" _jwt_status "$arg" "$jwt")"
done
