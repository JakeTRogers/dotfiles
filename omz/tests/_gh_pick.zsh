# _gh_pick is the picker of ghprf, ghif and the CTRL-G P and CTRL-G I keys,
# whose own tests check what it lists and why it cannot. Here is what it is
# asked to list. Nothing asks GitHub: gh is a stand-in that logs its calls
# (_gh_stub).
local pick_bin="$sandbox/bin" pick_log="$sandbox/log" pick_repo="$sandbox/repo"
mkdir -p "$pick_bin"
_gh_stub "$pick_bin/gh"
_fzf_stub "$pick_bin/fzf"
_fixture_git init -q -b main "$pick_repo"

expect "_gh_pick refuses to list what is neither pr nor issue, and asks nothing" \
  $'🔴 _gh_pick: unknown kind: branch\nrc=1\nnothing' \
  "$(PATH="$pick_bin:$PATH" GH_LOG="$pick_log" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$pick_repo" \
       _isolated '_gh_pick branch show 2>&1; print -r -- "rc=$?"'
     _logged "$pick_log")"
