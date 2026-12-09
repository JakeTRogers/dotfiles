# _decode_base64_url: the base64url alphabet, with its padding stripped
local encoded
encoded="$(printf '%s' '{"a":"?~>"}' | base64 -w0 | tr '+/' '-_' | tr -d '=')"
expect "_decode_base64_url round-trips base64url" '{"a":"?~>"}' \
  "$(_isolated "_decode_base64_url ${(q)encoded}")"
