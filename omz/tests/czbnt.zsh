# czbnt passes its arguments to cz bump, then deletes the semver tags on HEAD.
# cz is a stand-in that logs each call and succeeds, as cz bump --help does, so
# an argument that only asks for help reaches the tag removal unless czbnt
# answers it first. Each repo is a fresh chain of commits R1..Rn tagged v1.2.3
# on HEAD, which origin does not have.
local czbnt_bin="$sandbox/czbnt-bin" czbnt_log="$sandbox/cz.log" czbnt_out czbnt_rc czbnt_before czbnt_flag czbnt_repo
integer czbnt_n=0
mkdir -p "$czbnt_bin"
cat > "$czbnt_bin/cz" <<SH
#!/bin/sh
echo "cz \$*" >> "$czbnt_log"
exit 0
SH
chmod +x "$czbnt_bin/cz"

_czbnt_repo() {  # _czbnt_repo <dir>: two commits, with v1.2.3 on HEAD
  _root_repo "$1" 2
  _fixture_git -C "$1" tag v1.2.3
}
_czbnt_state() {  # _czbnt_state <dir>: HEAD, the branch and every branch and tag
  git -C "$1" rev-parse HEAD 2>&1
  git -C "$1" symbolic-ref HEAD
  git -C "$1" for-each-ref --format='%(refname) %(objectname)' refs/heads refs/tags
}

# --help and -h, in any position: cz bump would answer either with its own help
# and status 0, and the tag removal would then run. Without TERM, as under cron,
# the help is folded to 80 columns rather than lost.
for czbnt_flag in --help -h '--increment PATCH --help'; do
  czbnt_repo="$sandbox/help$(( ++czbnt_n ))"
  _czbnt_repo "$czbnt_repo"
  czbnt_before="$(_czbnt_state "$czbnt_repo")"
  : > "$czbnt_log"
  czbnt_out="$(unset TERM; PATH="$czbnt_bin:$PATH" TESTCWD="$czbnt_repo" _isolated "czbnt $czbnt_flag" 2>&1)"
  czbnt_rc=$?
  expect "czbnt $czbnt_flag leaves HEAD, the branch and the tags as they were" \
    "$czbnt_before" "$(_czbnt_state "$czbnt_repo")"
  expect "czbnt $czbnt_flag runs no cz" '' "$(cat -- "$czbnt_log")"
  expect "czbnt $czbnt_flag shows its usage and succeeds" \
    'Usage: czbnt [<cz bump argument>...] status 0' "${${(@f)czbnt_out}[1]} status $czbnt_rc"
done

# Anything else goes to cz bump, and the tag it left on HEAD is deleted
_czbnt_repo "$sandbox/bump"
: > "$czbnt_log"
PATH="$czbnt_bin:$PATH" TESTCWD="$sandbox/bump" _isolated 'czbnt --increment PATCH' >/dev/null 2>&1
expect "czbnt passes its arguments to cz bump" 'cz bump --increment PATCH' "$(cat -- "$czbnt_log")"
expect "czbnt deletes the semver tag on HEAD after cz bump" '' "$(git -C "$sandbox/bump" tag)"

_czbnt_repo "$sandbox/leak"
expect "czbnt leaves no globals behind" '' \
  "$(PATH="$czbnt_bin:$PATH" TESTCWD="$sandbox/leak" _leak_diff 'czbnt --increment PATCH')"
