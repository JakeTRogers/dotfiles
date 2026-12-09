expect "decode_jwt --raw leaves no globals behind" '' "$(_leak_diff '
  h=$(printf %s "{\"alg\":\"none\"}" | base64 -w0 | tr "+/" "-_" | tr -d "=")
  p=$(printf %s "{\"sub\":\"x\"}" | base64 -w0 | tr "+/" "-_" | tr -d "=")
  decode_jwt --raw "$h.$p.AAAA"')"
