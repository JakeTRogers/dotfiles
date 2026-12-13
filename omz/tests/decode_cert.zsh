expect "decode_cert leaves no globals behind" '' "$(_leak_diff 'decode_cert /nonexistent.pem')"

# `--` ends the options, and the argument after it is the certificate file, URL
# or domain, even when a file's name starts with `-`. The stub certigo prints
# its arguments, which is all --raw shows; the stub yq only gets decode_cert
# past _require.
local cert_bin="$sandbox/bin" cert_dir="$sandbox/certs"
mkdir -p "$cert_bin" "$cert_dir"
print -r -- '#!/bin/sh
printf "certigo %s\n" "$*"' > "$cert_bin/certigo"
print -r -- '#!/bin/sh' > "$cert_bin/yq"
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
