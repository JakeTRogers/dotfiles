# gpushstack: push every branch in the stack, for real, to a bare upstream.
# _gps_fixture builds main with a stack of three branches (stack-a, stack-b and
# stack-c, one commit each) and an unrelated branch off main, all pushed. Main
# then moves on and the stack is rebased with --update-refs, so every branch in
# it has been rewritten since its copy on origin: stack-a has the new main
# commit and its own rewritten one (2 ahead) where origin has the old one (1
# behind), stack-b is 3 ahead and 2 behind, and stack-c 4 ahead and 3 behind.
local pushw pushup
_gps_fixture() {  # _gps_fixture <name>: a fresh copy of that stack in $sandbox/<name>
  pushw="$sandbox/$1/w" pushup="$sandbox/$1/up.git"
  (
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
    set -e
    git init -q --bare -b main "$pushup"
    git clone -q "$pushup" "$pushw"
    cd "$pushw" || exit 1
    _fixture_identity "$pushw"
    git checkout -q -b main
    print 1 > f; git add -A; git commit -qm C1
    git push -q -u origin main
    git remote set-head origin main
    git checkout -qb other
    print other > o; git add -A; git commit -qm O1
    git push -q -u origin other
    git checkout -q main
    git checkout -qb clash
    print clash >> f; git add -A; git commit -qm X1
    git checkout -q main
    git checkout -qb stack-a
    print a > a; git add -A; git commit -qm A1
    git push -q -u origin stack-a
    git checkout -qb stack-b
    print b > b; git add -A; git commit -qm B1
    git push -q -u origin stack-b
    git checkout -qb stack-c
    print c > c; git add -A; git commit -qm D1
    git push -q -u origin stack-c
    git checkout -q main
    print main2 >> f; git add -A; git commit -qm M2
    git push -q origin main
    git checkout -q stack-c
    git rebase -q --update-refs origin/main
  ) >"$setup_log" 2>&1 || {
    fail "gpushstack fixture setup failed"
    sed 's/^/       /' "$setup_log"
  }
}
_gps() {  # $1 = snippet; its combined output, run inside the fixture. Git's own
  # config is replaced by nothing, so that no hook or signing key of the user's
  # is involved, or by the one setting a maintainer's config has that changes a
  # push when push_use_includes is 1
  (
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
    (( push_use_includes )) &&
      export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=push.useForceIfIncludes GIT_CONFIG_VALUE_0=true
    TESTCWD="$pushw" _isolated "$1" 2>&1
  )
}
_pushed() {  # the tip of each named branch on origin, or "missing", space separated
  local b
  for b in "$@"; do
    print -r -- "$(git -C "$pushup" rev-parse --verify --quiet "refs/heads/$b" || print missing)"
  done | paste -sd ' '
}
_local_tips() {  # the local tip of each named branch, space separated
  git -C "$pushw" rev-parse "$@" | paste -sd ' '
}
local push_out push_rc push_before push_other
integer push_use_includes=0
_gps_fixture main

# Refusals leave origin alone
push_before="$(_pushed stack-a stack-b stack-c)"
_fixture_git -C "$pushw" checkout -q main
push_out="$(_gps 'gpushstack --yes')"; push_rc=$?
expect "gpushstack refuses on the default branch" 1 "$push_rc"
expect "gpushstack says why it refuses on the default branch" 1 \
  "$(print -r -- "$push_out" | grep -c "gpushstack: main is the default branch")"
_fixture_git -C "$pushw" checkout -q -b production stack-c
push_out="$(_gps 'gpushstack --yes')"; push_rc=$?
expect "gpushstack refuses on a trunk branch that is not the default" 1 "$push_rc"
expect "gpushstack says why it refuses on a trunk branch" 1 \
  "$(print -r -- "$push_out" | grep -c "gpushstack: production is a trunk branch")"
expect "gpushstack does not push a trunk branch it is run on" missing "$(_pushed production)"
_fixture_git -C "$pushw" checkout -q --detach stack-c
_fixture_git -C "$pushw" branch -q -D production
push_out="$(_gps 'gpushstack --yes')"; push_rc=$?
expect "gpushstack refuses with a detached HEAD" 1 "$push_rc"
expect "gpushstack says why it refuses with a detached HEAD" 1 \
  "$(print -r -- "$push_out" | grep -c "gpushstack: HEAD is detached")"
_fixture_git -C "$pushw" checkout -q clash
_fixture_git -C "$pushw" rebase origin/main      # conflicts on f and stops
push_out="$(_gps 'gpushstack --yes')"; push_rc=$?
expect "gpushstack refuses in the middle of a rebase" 1 "$push_rc"
expect "gpushstack says why it refuses in the middle of a rebase" 1 \
  "$(print -r -- "$push_out" | grep -c "gpushstack: a rebase is in progress")"
_fixture_git -C "$pushw" rebase --abort
_fixture_git -C "$pushw" checkout -q stack-c
expect "gpushstack's refusals push nothing" "$push_before" "$(_pushed stack-a stack-b stack-c)"

# --dry-run: the stack is the branches between the Branch base and HEAD, listed
# bottom first with what each push would do, and nothing is pushed
push_out="$(_gps 'gpushstack --dry-run')"; push_rc=$?
expect "gpushstack --dry-run succeeds" 0 "$push_rc"
expect "gpushstack lists the branches in the stack, bottom first, and no others" \
  'stack-a stack-b stack-c' "$(print -r -- "$push_out" | awk '$2 == "->" { printf "%s%s", sep, $1; sep = " " }')"
expect "gpushstack says what pushing the current branch would do" 1 \
  "$(print -r -- "$push_out" | grep -c '^  stack-c  *-> origin/stack-c  *force-push (4 ahead, 3 behind)$')"
expect "gpushstack --dry-run pushes nothing" "$push_before" "$(_pushed stack-a stack-b stack-c)"

# It lists the stack and asks before pushing; anything but yes stops
push_out="$(_gps 'print n | gpushstack')"; push_rc=$?
expect "gpushstack stops when the answer is no" 1 "$push_rc"
expect "gpushstack pushes nothing when the answer is no" "$push_before" \
  "$(_pushed stack-a stack-b stack-c)"
push_out="$(_gps 'gpushstack')"; push_rc=$?
expect "gpushstack does not push when it cannot ask" 1 "$push_rc"

# Yes pushes every branch in the stack, each to its own branch, and no other
push_other="$(_pushed other main)"
push_out="$(_gps 'print y | gpushstack')"; push_rc=$?
expect "gpushstack succeeds when the answer is yes" 0 "$push_rc"
expect "gpushstack pushes each branch in the stack to its own branch on origin" \
  "$(_local_tips stack-a stack-b stack-c)" "$(_pushed stack-a stack-b stack-c)"
expect "gpushstack leaves the branches outside the stack on origin alone" \
  "$push_other" "$(_pushed other main)"

# Nothing left to push: it says so and does not ask
push_out="$(_gps 'gpushstack')"; push_rc=$?
expect "gpushstack succeeds when every branch is up to date" 0 "$push_rc"
expect "gpushstack says every branch is up to date" 1 \
  "$(print -r -- "$push_out" | grep -c 'Every branch in the stack is already up to date')"
rm -rf "$sandbox/main"

# --yes skips the prompt. A push the lease refuses stops the run: someone else
# pushed to stack-a on origin, so the branches above it are not pushed either,
# and the lease keeps holding after a fetch, because --force-if-includes sees
# that the fetched commit was never integrated.
_gps_fixture lease
_fixture_git -C "$pushw" branch -q --set-upstream-to=origin/main stack-a
push_before="$(_pushed stack-a stack-b stack-c)"
_fixture_git clone -q "$pushup" "$sandbox/lease/colleague"
_fixture_identity "$sandbox/lease/colleague"
_fixture_git -C "$sandbox/lease/colleague" checkout -q stack-a
_fixture_git -C "$sandbox/lease/colleague" commit -q --allow-empty -m "colleague's commit"
_fixture_git -C "$sandbox/lease/colleague" push -q origin stack-a
push_other="$(_pushed stack-a)"
push_out="$(_gps 'gpushstack --yes')"; push_rc=$?
expect "gpushstack fails when the lease is refused" 1 "$push_rc"
expect "gpushstack does not overwrite what someone else pushed" "$push_other" "$(_pushed stack-a)"
expect "gpushstack does not push the branches above a failed one" \
  "${${(z)push_before}[2,3]}" "$(_pushed stack-b stack-c)"
expect "gpushstack names the branch that failed" 1 \
  "$(print -r -- "$push_out" | grep -c 'Failed on stack-a; the branches after it were not pushed')"
expect "gpushstack leaves the upstream as it was when the push is refused" \
  refs/remotes/origin/main "$(_upstreams "$pushw" stack-a)"
expect "gpushstack leaves no globals behind" '' \
  "$(TESTCWD="$pushw" _leak_diff 'print n | gpushstack')"
rm -rf "$sandbox/lease"

# Each branch goes to its upstream, or to the same-named branch on origin when
# it has none. stack-a's upstream is a local branch, which a push would
# overwrite, so it counts as none. stack-b tracks stack-b-pr, a differently
# named copy of its old tip. stack-c has no upstream and is not on origin.
_gps_fixture targets
_fixture_git -C "$pushw" branch -q --set-upstream-to=main stack-a
_fixture_git -C "$pushw" push -q origin origin/stack-b:refs/heads/stack-b-pr
_fixture_git -C "$pushw" fetch -q origin
_fixture_git -C "$pushw" branch -q --set-upstream-to=origin/stack-b-pr stack-b
_fixture_git -C "$pushw" push -q origin --delete stack-c
_fixture_git -C "$pushw" branch -q --unset-upstream stack-c
_fixture_git -C "$pushw" update-ref -d refs/remotes/origin/stack-c
push_before="$(_pushed main stack-b)"
push_use_includes=1      # as push.useForceIfIncludes would have it: the pushes below must still work
push_out="$(_gps 'gpushstack --dry-run')"
expect "gpushstack plans a branch with a local upstream as the same-named branch on origin" 1 \
  "$(print -r -- "$push_out" | grep -c '^  stack-a  *-> origin/stack-a  *force-push (2 ahead, 1 behind)$')"
expect "gpushstack plans a branch for its upstream when that is named differently" 1 \
  "$(print -r -- "$push_out" | grep -c '^  stack-b  *-> origin/stack-b-pr  *force-push (3 ahead, 2 behind)$')"
expect "gpushstack plans a branch that is not on origin as a new branch" 1 \
  "$(print -r -- "$push_out" | grep -c '^  stack-c  *-> origin/stack-c  *new branch$')"
expect "gpushstack --dry-run leaves every upstream as it was" \
  'refs/heads/main refs/remotes/origin/stack-b-pr none' "$(_upstreams "$pushw" stack-a stack-b stack-c)"
push_out="$(_gps 'gpushstack --yes')"; push_rc=$?
expect "gpushstack --yes pushes without asking" 0 "$push_rc"
expect "gpushstack pushes a branch with a local upstream to the same-named branch on origin" \
  "$(_local_tips stack-a)" "$(_pushed stack-a)"
expect "gpushstack pushes a branch to its differently named upstream" \
  "$(_local_tips stack-b)" "$(_pushed stack-b-pr)"
expect "gpushstack creates a branch that is not on origin" \
  "$(_local_tips stack-c)" "$(_pushed stack-c)"
expect "gpushstack never pushes over the local branch that was a branch's upstream" \
  "${push_before%% *}" "$(_pushed main)"
expect "gpushstack has a branch without an upstream track the branch it was pushed to" \
  refs/remotes/origin/stack-c "$(_upstreams "$pushw" stack-c)"
expect "gpushstack leaves a local upstream as it was" refs/heads/main "$(_upstreams "$pushw" stack-a)"
expect "gpushstack leaves an upstream on origin that is not a trunk branch as it was" \
  refs/remotes/origin/stack-b-pr "$(_upstreams "$pushw" stack-b)"
expect "gpushstack reports a new upstream only for the branch that got one" stack-c \
  "$(print -r -- "$push_out" | sed -n "s/^branch '\(.*\)' set up to track .*/\1/p")"
push_use_includes=0

# _push_target, the rule gpushstack and gresign share, prints the remote, the
# branch on it, its remote-tracking ref, which part of the rule applied and
# whether a push is to set the upstream. The ref is the one the fetch refspec
# maps the upstream to, and the standard one when that upstream is gone
expect "_push_target has a push leave a local upstream" \
  'origin stack-a refs/remotes/origin/stack-a origin keep' "$(_gps '_push_target stack-a')"
expect "_push_target has a push set the upstream of a branch without one" \
  'origin clash refs/remotes/origin/clash origin set' "$(_gps '_push_target clash')"
_fixture_git -C "$pushw" config remote.origin.fetch '+refs/heads/*:refs/remotes/mirror/*'
_fixture_git -C "$pushw" fetch -q origin
expect "_push_target names the remote-tracking ref a fetch refspec maps the upstream to" \
  'origin stack-b-pr refs/remotes/mirror/stack-b-pr upstream keep' "$(_gps '_push_target stack-b')"
_fixture_git -C "$pushw" update-ref -d refs/remotes/mirror/stack-b-pr
expect "_push_target names the standard remote-tracking ref of an upstream that is gone" \
  'origin stack-b-pr refs/remotes/origin/stack-b-pr upstream keep' "$(_gps '_push_target stack-b')"

# A trunk branch as upstream does not count either, as for a branch created
# from origin/main: that branch goes to its same-named branch on origin, and
# main is left alone. So is the default branch the remote's HEAD names, even
# when that is not a trunk name.
_fixture_git -C "$pushw" config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
_fixture_git -C "$pushw" fetch -q origin
_fixture_git -C "$pushw" remote set-head origin other
_fixture_git -C "$pushw" branch -q --set-upstream-to=origin/other stack-c
expect "_push_target sends a branch whose upstream is the remote's default branch to the same-named branch on origin" \
  'origin stack-c refs/remotes/origin/stack-c origin set' "$(_gps '_push_target stack-c')"
_fixture_git -C "$pushw" remote set-head origin main
_fixture_git -C "$pushw" branch -q --set-upstream-to=origin/main stack-c
_fixture_git -C "$pushw" commit -q --allow-empty -m D2
push_before="$(_pushed main)"
push_use_includes=1
push_out="$(_gps 'gpushstack --yes')"; push_rc=$?
push_use_includes=0
expect "gpushstack pushes a branch whose upstream is a trunk branch" 0 "$push_rc"
expect "gpushstack pushes a branch whose upstream is a trunk branch to its same-named branch" \
  "$(_local_tips stack-c)" "$(_pushed stack-c)"
expect "gpushstack never pushes over a trunk branch that was a branch's upstream" \
  "$push_before" "$(_pushed main)"
expect "gpushstack has a branch whose upstream is a trunk branch track the branch it was pushed to" \
  refs/remotes/origin/stack-c "$(_upstreams "$pushw" stack-c)"

# With no origin either, a branch has nowhere to go
_fixture_git -C "$pushw" remote remove origin
push_out="$(_gps 'gpushstack --yes')"; push_rc=$?
expect "gpushstack fails when a branch has no upstream and there is no origin" 1 "$push_rc"
expect "gpushstack says a branch has nowhere to go" 1 \
  "$(print -r -- "$push_out" | grep -c 'gpushstack: stack-a has no upstream and there is no remote named origin')"
rm -rf "$sandbox/targets"

# Only the branches that differ are pushed: with the top of the stack already
# on origin, the ones below it still go
_gps_fixture partial
_fixture_git -C "$pushw" push -q --force origin stack-c
_fixture_git -C "$pushw" branch -q --unset-upstream stack-c
push_before="$(_pushed stack-c)"
push_out="$(_gps 'gpushstack --dry-run')"
expect "gpushstack lists a branch that is already on origin as up to date" 1 \
  "$(print -r -- "$push_out" | grep -c '^  stack-c  *-> origin/stack-c  *up to date$')"
push_out="$(_gps 'gpushstack --yes')"; push_rc=$?
expect "gpushstack pushes the branches that differ" \
  "$(_local_tips stack-a stack-b stack-c)" "$(_pushed stack-a stack-b stack-c)"
expect "gpushstack does not push a branch that is up to date" 0 \
  "$(print -r -- "$push_out" | grep -c 'Pushing stack-c')"
expect "gpushstack sets no upstream for a branch that is up to date" none "$(_upstreams "$pushw" stack-c)"
rm -rf "$sandbox/partial"

# A trunk branch is never in the stack, even when it sits between the branch
# base and HEAD: main here has a commit origin does not, and the stack is
# rebased onto it
_gps_fixture trunk
_fixture_git -C "$pushw" checkout -q main
_fixture_git -C "$pushw" commit -q --allow-empty -m M3
_fixture_git -C "$pushw" checkout -q stack-c
_fixture_git -C "$pushw" rebase -q --update-refs main
push_out="$(_gps 'gpushstack --dry-run')"
expect "gpushstack leaves a trunk branch out of the stack" \
  'stack-a stack-b stack-c' "$(print -r -- "$push_out" | awk '$2 == "->" { printf "%s%s", sep, $1; sep = " " }')"
rm -rf "$sandbox/trunk"

# Git allows characters in a branch name that the shell reads as syntax, and a
# name must stay one word however _push_target's line is split: split the way
# the shell would, feat/a&b becomes feat/a, and the push goes over that branch.
# The stack is feat/a&b, wip;notes and it's-broken, one commit each, none of
# them on origin, which has someone else's feat/a and wip, both fetched.
pushw="$sandbox/names/w" pushup="$sandbox/names/up.git"
_fixture_git init -q --bare -b main "$pushup"
_fixture_git clone -q "$pushup" "$pushw"
_fixture_identity "$pushw"
_fixture_git -C "$pushw" checkout -q -b main
_fixture_git -C "$pushw" commit -q --allow-empty -m C1
_fixture_git -C "$pushw" push -q -u origin main
_fixture_git -C "$pushw" remote set-head origin main
_fixture_git -C "$pushw" checkout -q -b theirs
_fixture_git -C "$pushw" commit -q --allow-empty -m "someone else's work"
_fixture_git -C "$pushw" push -q origin theirs:feat/a theirs:wip
_fixture_git -C "$pushw" checkout -q --no-track -b 'feat/a&b' main
_fixture_git -C "$pushw" branch -q -D theirs
_fixture_git -C "$pushw" commit -q --allow-empty -m AB1
_fixture_git -C "$pushw" checkout -q -b 'wip;notes'
_fixture_git -C "$pushw" commit -q --allow-empty -m W1
_fixture_git -C "$pushw" checkout -q -b "it's-broken"
_fixture_git -C "$pushw" commit -q --allow-empty -m I1
push_before="$(_pushed feat/a wip)"
push_out="$(_gps 'gpushstack --dry-run')"
expect "gpushstack plans a branch named feat/a&b for the branch of that name on origin" 1 \
  "$(print -r -- "$push_out" | grep -c '^  feat/a&b  *-> origin/feat/a&b  *new branch$')"
expect "gpushstack plans a branch named wip;notes for the branch of that name on origin" 1 \
  "$(print -r -- "$push_out" | grep -c '^  wip;notes  *-> origin/wip;notes  *new branch$')"
expect "gpushstack plans a branch named it's-broken for the branch of that name on origin" 1 \
  "$(print -r -- "$push_out" | grep -c "^  it's-broken  *-> origin/it's-broken  *new branch\$")"
expect "gpushstack sees no differently named branch among them" 0 \
  "$(print -r -- "$push_out" | grep -c 'differently named branch')"
push_out="$(_gps 'gpushstack --yes')"; push_rc=$?
expect "gpushstack pushes a stack of branches named with shell syntax" 0 "$push_rc"
expect "gpushstack pushes each of them to the branch of its own name" \
  "$(_local_tips 'feat/a&b' 'wip;notes' "it's-broken")" "$(_pushed 'feat/a&b' 'wip;notes' "it's-broken")"
expect "gpushstack has each of them track the branch of its own name" \
  "refs/remotes/origin/feat/a&b refs/remotes/origin/wip;notes refs/remotes/origin/it's-broken" \
  "$(_upstreams "$pushw" 'feat/a&b' 'wip;notes' "it's-broken")"
expect "gpushstack leaves the branches named like the start of theirs alone" \
  "$push_before" "$(_pushed feat/a wip)"
rm -rf "$sandbox/names"

# Usage
push_out="$(TESTCWD="$scratch" _isolated 'gpushstack --help' 2>&1)"; push_rc=$?
expect "gpushstack --help succeeds, even outside a repository" 0 "$push_rc"
expect "gpushstack --help shows its usage" 1 "$(print -r -- "$push_out" | grep -c '^Usage: gpushstack ')"
push_out="$(TESTCWD="$scratch" _isolated 'gpushstack --dry-run --help' 2>&1)"; push_rc=$?
expect "gpushstack shows help whichever argument asks for it" 1 \
  "$(print -r -- "$push_out" | grep -c '^Usage: gpushstack ')"
push_out="$(TESTCWD="$scratch" _isolated 'gpushstack --yes' 2>&1)"; push_rc=$?
expect "gpushstack refuses outside a repository" 1 "$push_rc"
push_out="$(TESTCWD="$scratch" _isolated 'gpushstack --bogus' 2>&1)"; push_rc=$?
expect "gpushstack refuses an unknown argument" 1 "$push_rc"
expect "gpushstack names the unknown argument" 1 \
  "$(print -r -- "$push_out" | grep -c 'gpushstack: unknown argument: --bogus')"
