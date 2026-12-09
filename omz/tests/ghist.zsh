# covers: omz/completions/_ghist omz/completions/_git_tag_semver
#
# The completion checks run the real completion function, with _arguments and
# _describe stubbed so no ZLE session is needed.
local completion_probe='
  fpath=("${fdir:h}/completions" $fpath)
  autoload -Uz _ghist _git_tag_semver
  _arguments() { __git_tag_semver_commits }
  _describe() {
    [[ "$1" == -V ]] || { print -r -- "sorted completion"; return 1; }
    print -rl -- "${(@P)argv[-1]}"
  }'
local completion_out

# ghist with no argument: fetches the base, lists only the commits that have
# not landed, and once nothing is pending falls back to recent history with a
# notice saying why. The fixture is a bare upstream, a working repo, and a
# second repo playing GitHub, which lands merges the working repo has not
# fetched. Every fetch goes to a local path.
local ghw="$sandbox/w" ghub="$sandbox/gh"
(
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
  set -e
  git init -q --bare -b main "$sandbox/up.git"
  git init -q -b main "$ghub"
  cd "$ghub" || exit 1
  git config user.email t@t; git config user.name t; git config commit.gpgsign false
  git remote add origin "$sandbox/up.git"
  print 1 > f; git add -A; git commit -qm C1
  git push -q -u origin main
  git clone -q "$sandbox/up.git" "$ghw"
  cd "$ghw" || exit 1
  git config user.email t@t; git config user.name t; git config commit.gpgsign false
) >"$setup_log" 2>&1 || {
  fail "ghist fixture setup failed"
  sed 's/^/       /' "$setup_log"
}
_ghub() { _fixture_git -C "$ghub" "$@" }
_ghw() { _fixture_git -C "$ghw" "$@" }
_ghw_commit() {  # _ghw_commit <subject>: a commit adding a file of its own
  print -r -- "$1" > "$ghw/$1"
  _ghw add -- "$1"
  _ghw commit -qm "$1"
}
_ghist_out() {  # plain ghist output, each commit reduced to graph, subject and refs
  TESTCWD="$ghw" _isolated "ghist $*" 2>&1 |
    sed -E 's/[0-9a-f]{7,} [A-Z] t [0-9]+ [a-z]+ ago //; s/[[:space:]]+$//'
}
local ghist_c1
ghist_c1="$(git -C "$ghw" rev-parse --short HEAD)"

# a feature branch with commits ahead: the ahead view, ending with the base
# commit on its own line
_ghw checkout -q -b feat
_ghw_commit F1
_ghw_commit F2
expect "ghist lists a feature branch's commits ahead of the base" \
  "F2  (HEAD -> feat)"$'\n'"F1"$'\n'"$ghist_c1 C1"$'\n\n'"✅ 2 commits ahead of origin/main" \
  "$(_ghist_out)"

# up to date on main: the recent history, exactly as ghist -10 shows it
_ghw checkout -q main
expect "ghist on an up-to-date main shows the last commits and says nothing is ahead" \
  "* C1  (HEAD -> main, origin/main, origin/HEAD)"$'\n\n'"🔵 No commits ahead of origin/main" \
  "$(_ghist_out)"
expect "ghist on an up-to-date main draws the same history as ghist -10" \
  "$(_ghist_out -10)" "$(_ghist_out | sed '$d' | sed '$d')"

# behind: GitHub moved on, and only ghist's own fetch can count it
_ghub commit -q --allow-empty -m C2
_ghub push -q origin main
expect "ghist fetches the base and says how far behind main is" \
  "🔵 No commits ahead of origin/main (1 behind — pull?)" "$(_ghist_out | tail -n 1)"
_ghw merge -q --ff-only origin/main

# merged with a merge commit on GitHub, which only the fetch reveals
_ghw checkout -q feat
_ghw rebase -q origin/main
_ghw push -q origin feat
_ghub fetch -q origin
_ghub merge -q --no-ff --no-edit origin/feat
_ghub push -q origin main
local ghist_out
ghist_out="$(_ghist_out)"
expect "ghist says a feature branch merged on the base is merged" \
  "🔵 feat is merged into origin/main" "${ghist_out##*$'\n'}"
_ghw checkout -q --detach
expect "ghist names HEAD for a merged detached HEAD" \
  "🔵 HEAD is merged into origin/main" "$(_ghist_out | tail -n 1)"

# squash-merged on GitHub: the notice names the commit the branch became
_ghw checkout -q -b sq origin/main
_ghw_commit S1
_ghw_commit S2
_ghw push -q origin sq
_ghub fetch -q origin
_ghub merge -q --squash origin/sq
_ghub commit -qm "Squashed sq"
_ghub commit -q --allow-empty -m "after the squash"
_ghub push -q origin main
ghist_out="$(_ghist_out)"
expect "ghist says a squash-merged branch was squash-merged, naming the commit" \
  "🔵 sq was squash-merged into origin/main as $(git -C "$ghw" rev-parse --short origin/main~1)" \
  "${ghist_out##*$'\n'}"

# rebase-merged on GitHub: every commit is upstream under a new hash
_ghw checkout -q -b rb origin/main
_ghw_commit R1
_ghw_commit R2
_ghw push -q origin rb
_ghub fetch -q origin
_ghub commit -q --allow-empty -m "before the rebase"
_ghub cherry-pick origin/rb~1 origin/rb
_ghub push -q origin main
expect "ghist says a rebase-merged branch was rebase-merged" \
  "🔵 rb was rebase-merged into origin/main" "$(_ghist_out | tail -n 1)"

# part of a branch rebase-merged, then more work: only the rest is listed
_ghw checkout -q -b part origin/main
_ghw_commit P1
_ghw_commit P2
_ghw push -q origin part
_ghub fetch -q origin
_ghub commit -q --allow-empty -m "before the partial merge"
_ghub cherry-pick origin/part~1
_ghub push -q origin main
_ghw_commit P3
ghist_out="$(_ghist_out)"
expect "ghist lists only the commits not yet upstream, and counts the rest" \
  "P3  (HEAD -> part)"$'\n'"P2  (origin/part)"$'\n'"$(git -C "$ghw" rev-parse --short origin/main) P1"$'\n\n'"✅ 2 commits ahead of origin/main (1 already upstream)" \
  "$ghist_out"
expect "ghist leaves no globals behind" '' "$(TESTCWD="$ghw" _leak_diff 'ghist')"

# Tab completion with nothing pending offers the history ghist just showed,
# from the cached refs: a commit GitHub pushes since is not fetched
_ghw checkout -q main
_ghw merge -q --ff-only origin/main
local ghist_n
for ghist_n in {1..10}; do _ghub commit -q --allow-empty -m "M$ghist_n"; done
_ghub push -q origin main
_ghw fetch -q origin
_ghw merge -q --ff-only origin/main
_ghub commit -q --allow-empty -m "not fetched"
_ghub push -q origin main
local ghist_cached
ghist_cached="$(git -C "$ghw" rev-parse origin/main)"
completion_out="$(TESTCWD="$ghw" _isolated "$completion_probe; _ghist" | grep '^HEAD' | cut -d: -f1)"
expect "ghist completes HEAD through HEAD~9 when nothing is ahead" \
  $'HEAD\nHEAD~1\nHEAD~2\nHEAD~3\nHEAD~4\nHEAD~5\nHEAD~6\nHEAD~7\nHEAD~8\nHEAD~9' "$completion_out"
expect "ghist completion does not fetch" "$ghist_cached" "$(git -C "$ghw" rev-parse origin/main)"

# origin unreachable: the cached refs are used, and the notice says how old
_ghw fetch -q origin
_ghw merge -q --ff-only origin/main
_ghw remote set-url origin "$sandbox/nowhere.git"
touch -d '2 hours ago' "$(git -C "$ghw" rev-parse --absolute-git-dir)/FETCH_HEAD"
local ghist_rc
ghist_out="$(TESTCWD="$ghw" _isolated 'ghist' 2>&1)"
ghist_rc=$?
expect "ghist succeeds when origin cannot be reached" 0 "$ghist_rc"
expect "ghist says the counts are as of the last fetch when origin cannot be reached" \
  "🔵 No commits ahead of origin/main (couldn't reach origin; as of fetch 2 hours ago)" \
  "${ghist_out##*$'\n'}"

# ghist COMMIT on a repository's root commit, which has no parent for
# `COMMIT^` to name
_root_ghist() {  # ghist output in a repo, each commit reduced to graph, subject and refs
  TESTCWD="$1" _isolated "ghist ${(@q)argv[2,-1]}" 2>&1 |
    sed -E 's/[0-9a-f]{7,} [A-Z] t [0-9]+ [a-z]+ ago //; s/[[:space:]]+$//'
}
_root_repo "$sandbox/three" 3
local root_c1 root_c2 root_out
root_c1="$(git -C "$sandbox/three" rev-parse HEAD~2)"
root_c2="$(git -C "$sandbox/three" rev-parse HEAD~1)"
expect "ghist from the root commit shows the whole history, root included" \
  "* R3  (HEAD -> main)"$'\n'"* R2"$'\n'"* R1" "$(_root_ghist "$sandbox/three" "$root_c1")"
expect "ghist from a ref naming the root commit shows the whole history" \
  "* R3  (HEAD -> main)"$'\n'"* R2"$'\n'"* R1" "$(_root_ghist "$sandbox/three" HEAD~2)"
expect "ghist from a commit with a parent still starts at that commit" \
  "* R3  (HEAD -> main)"$'\n'"* R2" "$(_root_ghist "$sandbox/three" "$root_c2")"
root_out="$(_root_ghist "$sandbox/three" no-such-ref)"
expect "ghist does not take an unknown ref for a root commit" 0 \
  "$(print -r -- "$root_out" | grep -c R1)"

# The completion offers the commits ahead of the branch base in history order:
# here topic is two commits ahead of main
_fixture_default_branch "$sandbox/topic"
_fixture_git -C "$sandbox/topic/w" branch -m topic
_fixture_git -C "$sandbox/topic/w" branch main HEAD~2
expect "ghist completes revisions in history order" $'HEAD\nHEAD~1' \
  "$(TESTCWD="$sandbox/topic/w" _isolated "$completion_probe; _ghist" | grep '^HEAD' | cut -d: -f1)"
