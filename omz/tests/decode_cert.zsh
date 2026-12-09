expect "decode_cert leaves no globals behind" '' "$(_leak_diff 'decode_cert /nonexistent.pem')"
