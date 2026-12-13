expect "decode_cert leaves no globals behind" '' "$(_leak_diff 'decode_cert /nonexistent.pem')"

# `--` ends the options, and the argument after it is the certificate file, URL
# or domain, even when a file's name starts with `-`. The stub certigo prints
# its arguments, which is all --raw shows; the stub yq prints what it reads.
local cert_bin="$sandbox/bin" cert_dir="$sandbox/certs"
mkdir -p "$cert_bin" "$cert_dir"
print -r -- '#!/bin/sh
printf "certigo %s\n" "$*"' > "$cert_bin/certigo"
print -r -- '#!/bin/sh
exec cat' > "$cert_bin/yq"
chmod +x "$cert_bin/certigo" "$cert_bin/yq"
: > "$cert_dir/cert.pem"
: > "$cert_dir/-cert.pem"
_cert_raw() {  # _cert_raw <args>: decode_cert --raw with them, in the directory of certificates
  PATH="$cert_bin:$PATH" TESTCWD="$cert_dir" _isolated "decode_cert --raw $*; print -r -- \"rc=\$?\"" 2>&1
}
expect "decode_cert dumps a certificate file" $'certigo dump --json cert.pem\nrc=0' "$(_cert_raw cert.pem)"
expect "decode_cert dumps the certificate file after --" $'certigo dump --json cert.pem\nrc=0' "$(_cert_raw -- cert.pem)"
expect "decode_cert dumps a file named -cert.pem after --, as a path certigo takes for no option" \
  $'certigo dump --json ./-cert.pem\nrc=0' "$(_cert_raw -- -cert.pem)"
expect "decode_cert still refuses a call with nothing after --" \
  $'🔴 decode_cert: a url, domain, or certificate file must be provided.\nrc=1' "$(_cert_raw --)"

# jq and yq succeed on the empty input a failed certigo leaves them, so each
# format has to pass the failure on itself
local cert_down="$sandbox/down"
mkdir -p "$cert_down"
_failing_stub "$cert_down/certigo"
cp "$cert_bin/yq" "$cert_down/yq"
_cert_rc() {  # _cert_rc <stubs' directory> <args>: the status alone
  PATH="$1:$PATH" TESTCWD="$cert_dir" _isolated_rc 'decode_cert "$@"' "${@:2}"
}
local cert_format
for cert_format in --raw --json --yaml; do
  expect "decode_cert $cert_format fails when certigo does" rc=1 "$(_cert_rc "$cert_down" $cert_format cert.pem)"
done
local cert_bad_jq="$sandbox/bad-jq"
mkdir -p "$cert_bad_jq"
_failing_stub "$cert_bad_jq/jq"
for cert_format in --json --yaml; do
  expect "decode_cert $cert_format fails when jq does" rc=1 \
    "$(_cert_rc "$cert_bad_jq:$cert_bin" $cert_format cert.pem)"
done
local cert_up="$sandbox/up"
mkdir -p "$cert_up"
print -r -- '#!/bin/sh
echo "{\"certificates\":[]}"' > "$cert_up/certigo"
cp "$cert_bin/yq" "$cert_up/yq"
chmod +x "$cert_up/certigo"
for cert_format in --raw --json --yaml; do
  expect "decode_cert $cert_format returns 0 when every program succeeds" rc=0 "$(_cert_rc "$cert_up" $cert_format cert.pem)"
done
