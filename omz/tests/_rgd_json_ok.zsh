# _rgd_json_ok decides whether rgd can use `rg --json` without changing what rg
# was asked to print. One case per way an argument is read: bundled short flags,
# a value attached, in the next argument or after =, and the end of options.
local rg_args
_json_ok() { _isolated "_rgd_json_ok $1; print -r -- \$?"; }
for rg_args in '-inC2 pat' '-e -o file' '--glob="*.md" --hidden pat' \
  '--regexp --replace file' '-- -o'; do
  expect "rgd uses delta for: $rg_args" 0 "$(_json_ok "$rg_args")"
done
for rg_args in '-io pat' '--replace=new pat' 'pat --only-matching'; do
  expect "rgd runs plain rg for: $rg_args" 1 "$(_json_ok "$rg_args")"
done
