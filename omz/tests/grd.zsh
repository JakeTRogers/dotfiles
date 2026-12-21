# grd: git range-diff between what was pushed and HEAD, after gresign has
# rewritten the branch for real, with a throwaway SSH key, so no key of the
# user's is ever touched. The fixture is feat: "feat: add a", "feat: add b" and
# "feat: add c", unsigned, each a file of six lines, so that git still pairs a
# commit a Fold changed with its old version. It is on a pushed main and pushed
# to origin/feat, which it tracks; the tag reviewed marks it as pushed.
local grdw="$sandbox/w"
(
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
  set -e
  ssh-keygen -q -t ed25519 -N '' -C t@t -f "$sandbox/key"
  print -r -- "t@t $(<"$sandbox/key.pub")" > "$sandbox/allowed_signers"
  git init -q --bare -b main "$sandbox/up.git"
  git clone -q "$sandbox/up.git" "$grdw"
  cd "$grdw" || exit 1
  git config user.email t@t; git config user.name t; git config commit.gpgsign false
  git config gpg.format ssh
  git config user.signingkey "$sandbox/key"
  git config gpg.ssh.allowedSignersFile "$sandbox/allowed_signers"
  git checkout -q -b main
  print 1 > f; git add -A; git commit -qm C1
  git push -q -u origin main
  git remote set-head origin main
  git checkout -qb feat
  for x in a b c; do
    printf "$x%s\n" 1 2 3 4 5 6 > "$x.txt"; git add -A; git commit -qm "feat: add $x"
  done
  git push -q -u origin feat
  git tag reviewed
) >"$setup_log" 2>&1 || _fixture_failed grd

_grd() {  # $1 = snippet; run in the fixture as _isolated_streams does, with no config of the user's
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_EDITOR=false \
    TESTCWD="$grdw" _isolated_streams "$1"
}
_grd_rc() {  # $1 = snippet; its status alone, as rc=N
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_EDITOR=false \
    TESTCWD="$grdw" _isolated_rc "$1"
}
_grd_commits() {  # $1 = snippet; the line of each commit in what it prints, each hash as <sha>
  _grd "$1" | grep -E '^ *([0-9]+|-):' | sed -E 's/[0-9a-f]{7,40}/<sha>/g'
}

# A branch that was never pushed has no remote-tracking ref to compare with
_fixture_git -C "$grdw" checkout -q -b local-only
_fixture_git -C "$grdw" commit -q --allow-empty -m L1
expect "grd says that a branch was never pushed, and fails" \
  "stderr: 🔴 grd: local-only was never pushed: there is no origin/local-only, as of the last fetch
rc=1" \
  "$(_grd grd)"
_fixture_git -C "$grdw" checkout -q feat

# Only re-signed: gresign signs every commit and changes nothing else in them
_grd gresign >/dev/null
expect "grd lists every commit of a branch that was only re-signed as unchanged" \
  "1:  <sha> = 1:  <sha> feat: add a
2:  <sha> = 2:  <sha> feat: add b
3:  <sha> = 3:  <sha> feat: add c" \
  "$(_grd_commits grd)"
expect "grd succeeds when it has compared" rc=0 "$(_grd_rc grd)"

# Folded: with the signed branch pushed, a Fixup of "feat: add b" folds into
# it. gresign keeps "feat: add a", signed already, as it was, and git range-diff
# from where the two diverge would leave it out. grd lists it all the same.
_fixture_git -C "$grdw" push -q --force origin feat
sed -i 's/^b6$/b6 fixed/' "$grdw/b.txt"
_fixture_git -C "$grdw" commit -q -a -m 'fixup! feat: add b'
_grd gresign >>"$setup_log" 2>&1
# A guard on the fixture, not a check of grd: unless gresign kept "feat: add a"
# as it was pushed, the next check passes even with grd comparing from where
# the two diverge
[[ "$(git -C "$grdw" rev-parse origin/feat~2)" == "$(git -C "$grdw" rev-parse HEAD~2)" ]] ||
  _fixture_failed "grd folded branch"
expect "grd lists every commit of a branch whose Fixup gresign folded, and marks the one it changed" \
  "1:  <sha> = 1:  <sha> feat: add a
2:  <sha> ! 2:  <sha> feat: add b
3:  <sha> = 3:  <sha> feat: add c" \
  "$(_grd_commits grd)"
expect "grd shows the change the Fold made" \
  "    -+b6
    ++b6 fixed" \
  "$(_grd grd | grep -E '^    [-+]\+b6')"

# Two refs: what someone's force-push changed since a review. reviewed is feat
# as first pushed, origin/feat as pushed once re-signed. Run on the branch that
# was never pushed, which has no push target to compare with.
_fixture_git -C "$grdw" checkout -q local-only
expect "grd compares the two refs it is given, not the push target" \
  "1:  <sha> = 1:  <sha> feat: add a
2:  <sha> = 2:  <sha> feat: add b
3:  <sha> = 3:  <sha> feat: add c" \
  "$(_grd_commits 'grd reviewed origin/feat')"
expect "grd succeeds when it has compared two refs" rc=0 "$(_grd_rc 'grd reviewed origin/feat')"
expect "grd names a ref that is not a commit, and fails" \
  "stderr: 🔴 grd: not a commit: nosuch
rc=1" \
  "$(_grd 'grd reviewed nosuch')"
_fixture_git -C "$grdw" checkout -q feat

# It takes two refs or none, and no option but --help
local grd_call
for grd_call in 'grd reviewed' 'grd reviewed origin/feat HEAD'; do
  expect "grd refuses any number of refs but two or none: $grd_call" \
    "stderr: 🔴 grd: give two refs or none, not $(( ${#${(z)grd_call}} - 1 ))
Run 'grd --help' for usage.
rc=1" \
    "$(_grd "$grd_call")"
done
expect "grd refuses an option it does not know" \
  "stderr: 🔴 grd: unknown option: --stat
Run 'grd --help' for usage.
rc=1" \
  "$(_grd 'grd --stat reviewed origin/feat')"

# Once the push target has HEAD, as after the force-push, or when HEAD is
# behind it, no rewrite is left to compare
_fixture_git -C "$grdw" push -q --force origin feat
expect "grd says there is nothing to compare when the push target is at HEAD" \
  "🔵 origin/feat already has HEAD: nothing to compare
stderr: rc=0" \
  "$(_grd grd)"
_fixture_git -C "$grdw" reset -q --keep HEAD~1
expect "grd says there is nothing to compare when HEAD is behind the push target" \
  "🔵 origin/feat already has HEAD: nothing to compare
stderr: rc=0" \
  "$(_grd grd)"
_fixture_git -C "$grdw" reset -q --keep origin/feat

# Without two refs, a detached HEAD, a branch with no push target and a
# directory outside a repository have no push target to compare with
_fixture_git -C "$grdw" checkout -q --detach
expect "grd says that a detached HEAD has no push target, and fails" \
  "stderr: 🔴 grd: HEAD is detached, so it has no push target; name the two refs to compare
rc=1" \
  "$(_grd grd)"
_fixture_git -C "$grdw" checkout -q local-only
_fixture_git -C "$grdw" remote rename origin up
expect "grd says that a branch has no push target, and fails" \
  "stderr: 🔴 grd: local-only has no push target: no upstream to use, and no remote named origin
rc=1" \
  "$(_grd grd)"
_fixture_git -C "$grdw" remote rename up origin
_fixture_git -C "$grdw" checkout -q feat
expect "grd says that it is not in a repository, and fails" \
  "stderr: 🔴 grd: not a git repository
rc=1" \
  "$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null _isolated_streams grd)"

# With no Rewrite boundary, as on the default branch before its first tag,
# gresign rewrites the whole history, root commit included, and grd compares
# all of it
_fixture_git -C "$grdw" checkout -q main
_grd gresign >/dev/null
expect "grd compares the whole history when there is no Rewrite boundary" \
  "1:  <sha> = 1:  <sha> C1" \
  "$(_grd_commits grd)"
_fixture_git -C "$grdw" checkout -q feat

# --help, in any place, answers before anything else, outside a repository too
for grd_call in 'grd --help' 'grd -h' 'grd reviewed --help'; do
  expect "grd prints its help, usage line first: $grd_call" "Usage: grd [<old> <new>]|rc=0" \
    "$(_isolated "$grd_call" | head -n 1)|$(_isolated_rc "$grd_call")"
done

# It leaves no globals behind, whichever way it compares. A commit on feat
# that origin/feat lacks makes the push target a comparison again.
_fixture_git -C "$grdw" commit -q --allow-empty -m 'feat: more'
for grd_call in 'grd' 'grd reviewed origin/feat' 'git checkout -q local-only; grd'; do
  expect "grd leaves no globals behind: $grd_call" '' \
    "$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$grdw" _leak_diff "$grd_call")"
done
