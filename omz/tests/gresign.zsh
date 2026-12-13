# gresign: sign the commits after the Branch base for real, with a throwaway
# SSH key, so no key of the user's is ever touched. The fixture is a feature
# branch of two unsigned commits on a pushed main, with one of them pushed too.
(
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
  set -e
  ssh-keygen -q -t ed25519 -N '' -C t@t -f "$sandbox/key"
  print -r -- "t@t $(<"$sandbox/key.pub")" > "$sandbox/allowed_signers"
  git init -q --bare -b main "$sandbox/up.git"
  git clone -q "$sandbox/up.git" "$sandbox/w"
  cd "$sandbox/w" || exit 1
  git config user.email t@t; git config user.name t; git config commit.gpgsign false
  git config gpg.format ssh
  git config user.signingkey "$sandbox/key"
  git config gpg.ssh.allowedSignersFile "$sandbox/allowed_signers"
  git checkout -q -b main
  print 1 > f; git add -A; git commit -qm C1
  git push -q -u origin main
  git remote set-head origin main
  git checkout -qb feat
  print 2 >> f; git add -A; git commit -qm "C2" -m "body of C2"
  git push -q -u origin feat
  print 3 >> f; git add -A; git commit -qm C3
) >"$setup_log" 2>&1 || {
  fail "gresign fixture setup failed"
  sed 's/^/       /' "$setup_log"
}
_gresign_view() {  # signature, tree and message of each commit, oldest first
  git -C "$sandbox/w" log --reverse --format='%G? %T %s|%b' "$@" | tr '\n' ' '
}
_gresign_subjects() {  # subjects after the Branch base, oldest first
  git -C "$sandbox/w" log --reverse --format=%s "$resign_base..HEAD" | tr '\n' '|'
}
_gresign_sigs() {  # $@ = git log arguments; each commit's %G?, oldest first
  git -C "$sandbox/w" log --reverse --format=%G? "$@" | tr '\n' ' ' | sed 's/ $//'
}
local before resign_out resign_rc head_before
resign_out="$(TESTCWD="$sandbox/w" _isolated 'gresign' 2>&1)"
resign_rc=$?
expect "gresign succeeds on a feature branch" 0 "$resign_rc"
expect "gresign signs every commit after the Branch base" 'G G' \
  "$(_gresign_sigs origin/main..HEAD)"
expect "gresign leaves the Branch base unsigned and in place" \
  "$(git -C "$sandbox/w" rev-parse origin/main)" "$(git -C "$sandbox/w" rev-parse HEAD~2)"
expect "gresign reports how many commits it signed" 1 \
  "$(print -r -- "$resign_out" | grep -c 'Signed 2 commits after origin/main$')"
expect "gresign says a pushed branch needs a force-push" 1 \
  "$(print -r -- "$resign_out" | grep -c 'force-push')"
expect "gresign does not mention gpushstack when only the current branch needs a force-push" 0 \
  "$(print -r -- "$resign_out" | grep -c 'gpushstack')"

# gresign <ref>: only the commits after ref are rewritten. Strip the
# signatures from the whole branch first, so both sides of ref start unsigned.
_fixture_git -C "$sandbox/w" -c commit.gpgsign=false commit -q --allow-empty -m C4
_fixture_git -C "$sandbox/w" rebase -q --force-rebase --no-gpg-sign origin/main
resign_out="$(TESTCWD="$sandbox/w" _isolated 'gresign HEAD~1' 2>&1)"
expect "gresign <ref> signs only the commits after ref" 'N N G' \
  "$(_gresign_sigs origin/main..HEAD)"
expect "gresign <ref> reports a count of one" 1 \
  "$(print -r -- "$resign_out" | grep -c 'Signed 1 commit after HEAD~1$')"

# a merge commit in the range: refuse, and leave the branch alone
_fixture_git -C "$sandbox/w" checkout -q -b side HEAD~1
_fixture_git -C "$sandbox/w" -c commit.gpgsign=false commit -q --allow-empty -m S1
_fixture_git -C "$sandbox/w" checkout -q feat
_fixture_git -C "$sandbox/w" -c commit.gpgsign=false merge -q --no-ff --no-edit side
head_before="$(git -C "$sandbox/w" rev-parse HEAD)"
resign_out="$(TESTCWD="$sandbox/w" _isolated 'gresign' 2>&1)"
resign_rc=$?
expect "gresign refuses a range with a merge commit" 1 "$resign_rc"
expect "gresign leaves a branch with a merge commit unchanged" \
  "$head_before" "$(git -C "$sandbox/w" rev-parse HEAD)"
_fixture_git -C "$sandbox/w" reset -q --hard HEAD~1

# A branch on origin with no upstream set still needs a force-push, and the
# hint names the remote and branch, which a plain push would lack
_fixture_git -C "$sandbox/w" push -q --force origin feat
_fixture_git -C "$sandbox/w" branch -q --unset-upstream
resign_out="$(TESTCWD="$sandbox/w" _isolated 'gresign' 2>&1)"
expect "gresign says a branch on origin with no upstream needs a force-push" 1 \
  "$(print -r -- "$resign_out" | grep -c 'origin/feat has the old commits: force-push with git push --force-with-lease origin feat')"

# A branch that is on no remote needs no force-push
_fixture_git -C "$sandbox/w" checkout -q -b local-only
_fixture_git -C "$sandbox/w" rebase -q --force-rebase --no-gpg-sign origin/main
resign_out="$(TESTCWD="$sandbox/w" _isolated 'gresign' 2>&1)"
expect "gresign signs a branch that is on no remote" 0 "$?"
expect "gresign says nothing of a force-push for a branch on no remote" 0 \
  "$(print -r -- "$resign_out" | grep -c 'force-push')"
_fixture_git -C "$sandbox/w" checkout -q feat

# main moves on after the feature branched: the commits are re-signed in place
# on the branch's own base, not replayed onto the new tip of main
local resign_base
resign_base="$(git -C "$sandbox/w" merge-base HEAD origin/main)"
_fixture_git -C "$sandbox/w" rebase -q --force-rebase --no-gpg-sign "$resign_base"
_fixture_git -C "$sandbox/w" checkout -q main
print main > "$sandbox/w/g"
_fixture_git -C "$sandbox/w" add g
_fixture_git -C "$sandbox/w" -c commit.gpgsign=false commit -qm C5
_fixture_git -C "$sandbox/w" push -q origin main
_fixture_git -C "$sandbox/w" checkout -q feat
before="$(_gresign_view --format='%T %s|%b' "$resign_base..HEAD")"
resign_out="$(TESTCWD="$sandbox/w" _isolated 'gresign' 2>&1)"
expect "gresign signs a branch whose base branch has moved on" 'G G G' \
  "$(_gresign_sigs "$resign_base..HEAD")"
expect "gresign keeps the branch on its base when the base branch has moved on" \
  "$resign_base" "$(git -C "$sandbox/w" merge-base HEAD origin/main)"
expect "gresign keeps each tree when the base branch has moved on" "$before" \
  "$(_gresign_view --format='%T %s|%b' "$resign_base..HEAD")"

# Fixups fold into their targets as they are re-signed. These runs drop the
# ambient git config too, and GIT_EDITOR=false turns an editor that should not
# open into a failure rather than a hang. The branch is C2 C3 C4 here.
_gresign_bare() {  # $1 = snippet; gresign's combined output
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_EDITOR=false \
    TESTCWD="$sandbox/w" _isolated "$1" 2>&1
}
_resign_fixup_branch() {  # <branch> <fixup|squash>: F1 and a fixup! or squash! of it, both unsigned
  _fixture_git -C "$sandbox/w" checkout -q -b "$1" "$resign_base"
  _fixture_git -C "$sandbox/w" commit -q --allow-empty -m F1
  print fix > "$sandbox/w/h"
  _fixture_git -C "$sandbox/w" add h
  _fixture_git -C "$sandbox/w" commit -q --no-edit "--$2" HEAD
}
local resign_c2 resign_c3
resign_c2="$(git -C "$sandbox/w" rev-parse HEAD~2)"
resign_c3="$(git -C "$sandbox/w" rev-parse HEAD~1)"

# fixup!: folds into its target
print fix > "$sandbox/w/h"
_fixture_git -C "$sandbox/w" add h
_fixture_git -C "$sandbox/w" -c commit.gpgsign=false commit -q --fixup "$resign_c3"
resign_out="$(_gresign_bare 'gresign')"
expect "gresign folds a fixup! commit" 0 "$?"
expect "gresign leaves the target in place of a folded fixup!" 'C2|C3|C4|' "$(_gresign_subjects)"
expect "gresign signs the commits it folds into" 'G G G' \
  "$(_gresign_sigs "$resign_base..HEAD")"
expect "gresign counts the commits after folding, and the fixups folded" 1 \
  "$(print -r -- "$resign_out" | grep -c 'Signed 2 of the 3 commits after origin/main (1 fixup folded)')"
expect "gresign keeps the signed commit before a fixup's target" "$resign_c2" \
  "$(git -C "$sandbox/w" rev-parse HEAD~2)"

# amend!: replaces its target's message with its own body
_fixture_git -C "$sandbox/w" -c commit.gpgsign=false commit -q --allow-empty \
  -m 'amend! C2' -m 'C2 reworded'
resign_out="$(_gresign_bare 'gresign')"
expect "gresign folds an amend! commit" 0 "$?"
expect "gresign rewords the target of an amend!" 'C2 reworded|C3|C4|' "$(_gresign_subjects)"

# git before 2.44 ignores --autosquash unless the rebase is interactive, so
# gresign signed the fixups there and left them in place. This stand-in does the
# same on a newer git.
local resign_old_git="$sandbox/old-git"
mkdir "$resign_old_git"
print -r -- '#!/bin/sh
case " $* " in
  *" --interactive "*) ;;
  " rebase "*)
    for arg; do
      shift
      [ "$arg" = --autosquash ] || set -- "$@" "$arg"
    done
    ;;
esac
exec "'"${commands[git]}"'" "$@"' > "$resign_old_git/git"
chmod +x "$resign_old_git/git"
_resign_fixup_branch old-git fixup
resign_out="$(PATH="$resign_old_git:$PATH" _gresign_bare 'gresign')"
expect "gresign succeeds on a git that folds only in an interactive rebase" 0 "$?"
expect "gresign folds a fixup! commit on a git that folds only in an interactive rebase" 'F1|' \
  "$(_gresign_subjects)"
_fixture_git -C "$sandbox/w" checkout -q feat

# squash!: the editor opens for the combined message, and not for the todo list
_resign_fixup_branch squash squash
resign_out="$(_gresign_bare "GIT_EDITOR='basename >>\"$sandbox/edited\"' gresign")"
expect "gresign folds a squash! commit" 'F1|' "$(_gresign_subjects)"
expect "gresign opens an editor for a squash! message only" COMMIT_EDITMSG \
  "$(cat -- "$sandbox/edited")"
_fixture_git -C "$sandbox/w" checkout -q feat

# A fixup that does what a commit after its target does leaves that commit
# empty: the rebase drops it and goes on, where an interactive one would stop
_fixture_git -C "$sandbox/w" checkout -q -b emptied "$resign_base"
print g > "$sandbox/w/g"
_fixture_git -C "$sandbox/w" add g
_fixture_git -C "$sandbox/w" commit -q -m 'feat: a'
print h > "$sandbox/w/h"
_fixture_git -C "$sandbox/w" add h
_fixture_git -C "$sandbox/w" commit -q -m 'feat: b'
_fixture_git -C "$sandbox/w" rm -q h
_fixture_git -C "$sandbox/w" commit -q -m 'feat: c'
print h > "$sandbox/w/h"
_fixture_git -C "$sandbox/w" add h
_fixture_git -C "$sandbox/w" commit -q --fixup HEAD~2
resign_out="$(_gresign_bare 'gresign')"
expect "gresign succeeds when folding leaves a commit empty" 0 "$?"
expect "gresign drops a commit that folding leaves empty" 'feat: a|feat: c|' "$(_gresign_subjects)"
# In progress only when the checks above failed: keep it from the checks below
_fixture_git -C "$sandbox/w" rebase --abort
_fixture_git -C "$sandbox/w" checkout -q feat

# --no-squash: the fixup stays a commit of its own, signed, and the start
# comes from the signatures alone, so the signed target is not rewritten
print more >> "$sandbox/w/h"
_fixture_git -C "$sandbox/w" add h
_fixture_git -C "$sandbox/w" -c commit.gpgsign=false commit -q --fixup HEAD~1
head_before="$(git -C "$sandbox/w" rev-parse HEAD~1)"
resign_out="$(_gresign_bare 'gresign --no-squash HEAD~2')"
expect "gresign --no-squash <ref> succeeds" 0 "$?"
expect "gresign --no-squash keeps the fixup! commit" 'C2 reworded|C3|C4|fixup! C3|' \
  "$(_gresign_subjects)"
expect "gresign --no-squash keeps the signed commit before the fixup!" "$head_before" \
  "$(git -C "$sandbox/w" rev-parse HEAD~1)"
expect "gresign --no-squash signs the fixup! commit" G \
  "$(_gresign_sigs -1)"
_fixture_git -C "$sandbox/w" reset -q --hard HEAD~1

# rebase.autoSquash folds in an interactive rebase, so --no-squash must not run
# one: the target is inside the range here, where it would fold
_resign_fixup_branch no-squash fixup
_fixture_git -C "$sandbox/w" config rebase.autoSquash true
resign_out="$(_gresign_bare 'gresign --no-squash')"
expect "gresign --no-squash succeeds with rebase.autoSquash on" 0 "$?"
expect "gresign --no-squash keeps the fixup! commit with rebase.autoSquash on" 'F1|fixup! F1|' \
  "$(_gresign_subjects)"
_fixture_git -C "$sandbox/w" config --unset rebase.autoSquash
_fixture_git -C "$sandbox/w" checkout -q feat

# A fixup that conflicts with its target stops the rebase and says how to go on
print 1 2 three | tr ' ' '\n' > "$sandbox/w/f"
_fixture_git -C "$sandbox/w" -c commit.gpgsign=false commit -q -a --fixup "$resign_c2"
resign_out="$(_gresign_bare 'gresign')"
expect "gresign fails on a conflicting fixup" 1 "$?"
expect "gresign explains a stopped rebase" 1 \
  "$(print -r -- "$resign_out" | grep -c 'gresign: the rebase stopped.*git rebase --continue.*git rebase --abort')"
_fixture_git -C "$sandbox/w" rebase --abort
_fixture_git -C "$sandbox/w" reset -q --hard HEAD~1

# The rebase starts at the oldest commit that must change: commits signed
# before it keep their SHAs. The branch is the signed C2 reworded, C3 and C4
# here, and two unsigned commits that are not fixups follow them.
local resign_signed
resign_signed="$(git -C "$sandbox/w" rev-parse HEAD~2 HEAD~1 HEAD)"
_fixture_git -C "$sandbox/w" -c commit.gpgsign=false commit -q --allow-empty -m C5
_fixture_git -C "$sandbox/w" -c commit.gpgsign=false commit -q --allow-empty -m C6
resign_out="$(_gresign_bare 'gresign')"
expect "gresign signs unsigned commits after signed ones" 0 "$?"
expect "gresign keeps the SHAs of the signed commits before the first unsigned one" \
  "$resign_signed" "$(git -C "$sandbox/w" rev-parse HEAD~4 HEAD~3 HEAD~2)"
expect "gresign signs the commits from the first unsigned one on" 'G G G G G' \
  "$(_gresign_sigs "$resign_base..HEAD")"
expect "gresign counts only the commits it rewrote" 1 \
  "$(print -r -- "$resign_out" | grep -c 'Signed 2 of the 5 commits after origin/main$')"

# A fully signed branch with no fixups: nothing to do, and no rebase runs
local resign_reflog
head_before="$(git -C "$sandbox/w" rev-parse HEAD)"
resign_reflog="$(git -C "$sandbox/w" reflog | wc -l)"
resign_out="$(_gresign_bare 'gresign')"
expect "gresign succeeds on a fully signed branch" 0 "$?"
expect "gresign says a fully signed branch has nothing to sign" 1 \
  "$(print -r -- "$resign_out" | grep -c 'gresign: nothing to sign after origin/main')"
expect "gresign leaves a fully signed branch unchanged" "$head_before" \
  "$(git -C "$sandbox/w" rev-parse HEAD)"
expect "gresign runs no rebase on a fully signed branch" "$resign_reflog" \
  "$(git -C "$sandbox/w" reflog | wc -l)"

# A fixup whose target is older than the first unsigned commit: the rebase
# starts at the target, and a dirty tree survives both the probe and the
# rebase. The branch is the signed C2 reworded, C3, C4, C5 and C6 here.
resign_c2="$(git -C "$sandbox/w" rev-parse HEAD~4)"
_fixture_git -C "$sandbox/w" -c commit.gpgsign=false commit -q --allow-empty -m C7
print late >> "$sandbox/w/h"
_fixture_git -C "$sandbox/w" add h
_fixture_git -C "$sandbox/w" -c commit.gpgsign=false commit -q --fixup HEAD~4
print dirty >> "$sandbox/w/f"
resign_out="$(_gresign_bare 'gresign')"
expect "gresign folds a fixup into a target older than the first unsigned commit" 0 "$?"
expect "gresign keeps the signed commit before an older fixup target" "$resign_c2" \
  "$(git -C "$sandbox/w" rev-parse HEAD~5)"
expect "gresign folds the fixup into its older target" 'C2 reworded|C3|C4|C5|C6|C7|' \
  "$(_gresign_subjects)"
expect "gresign signs from the older fixup target on" 'G G G G G G' \
  "$(_gresign_sigs "$resign_base..HEAD")"
expect "gresign keeps uncommitted changes through the fixup probe" $'1\n2\n3\ndirty' \
  "$(cat -- "$sandbox/w/f")"
expect "gresign's fixup probe leaves no stash behind" '' \
  "$(git -C "$sandbox/w" stash list)"
_fixture_git -C "$sandbox/w" checkout -q -- f

# A rewritten commit that was pushed signed still needs a force-push: signed
# C7 is on origin, and the fixup of it rewrites it along with the signed C8
_fixture_git -C "$sandbox/w" push -q --force origin feat
_fixture_git -C "$sandbox/w" commit -q -S --allow-empty -m C8
print pushed >> "$sandbox/w/h"
_fixture_git -C "$sandbox/w" add h
_fixture_git -C "$sandbox/w" -c commit.gpgsign=false commit -q --fixup HEAD~1
resign_out="$(_gresign_bare 'gresign')"
expect "gresign folds a fixup into a pushed, signed commit" 0 "$?"
expect "gresign says the remote has the old commits when they were signed" 1 \
  "$(print -r -- "$resign_out" | grep -c 'origin/feat has the old commits: force-push with git push --force-with-lease origin feat')"

# With rebase.updateRefs, the rebase moves every local branch stacked inside
# the rewritten range along with the current one, so each of them can need a
# force-push, not only the branch gresign ran on. The stack is four unsigned
# commits on origin/main, one branch per commit, and stack-b, the top, is the
# current branch with an upstream:
#   stack-a      upstream origin/stack-a-remote, named differently from itself
#   stack-track  upstream is the local stack-a, which is no remote, but
#                origin/stack-track holds its commit
#   stack-local  origin/stack-local exists but holds none of its commits
_fixture_git -C "$sandbox/w" config rebase.updateRefs true
_fixture_git -C "$sandbox/w" checkout -q -b stack-a origin/main
_fixture_git -C "$sandbox/w" -c commit.gpgsign=false commit -q --allow-empty -m A1
_fixture_git -C "$sandbox/w" push -q origin stack-a:stack-a-remote
_fixture_git -C "$sandbox/w" branch -q --set-upstream-to origin/stack-a-remote stack-a
_fixture_git -C "$sandbox/w" checkout -q -b stack-track
_fixture_git -C "$sandbox/w" branch -q --set-upstream-to stack-a stack-track
_fixture_git -C "$sandbox/w" -c commit.gpgsign=false commit -q --allow-empty -m N1
_fixture_git -C "$sandbox/w" push -q origin stack-track
_fixture_git -C "$sandbox/w" checkout -q -b stack-local
_fixture_git -C "$sandbox/w" -c commit.gpgsign=false commit -q --allow-empty -m L1
_fixture_git -C "$sandbox/w" push -q origin origin/main:refs/heads/stack-local
_fixture_git -C "$sandbox/w" checkout -q -b stack-b
_fixture_git -C "$sandbox/w" -c commit.gpgsign=false commit -q --allow-empty -m B1
_fixture_git -C "$sandbox/w" push -q -u origin stack-b
resign_out="$(_gresign_bare 'gresign')"
expect "gresign succeeds on a stack of branches" 0 "$?"
expect "gresign signs the whole stack" 'G G G G' \
  "$(_gresign_sigs origin/main..stack-b)"
expect "gresign names every other branch the rebase moved" 1 \
  "$(print -r -- "$resign_out" | grep -c '^🔵 rebase.updateRefs also moved 3 stacked branches: stack-a, stack-local, stack-track$')"
expect "gresign gives the force-push for the current branch's upstream" 1 \
  "$(print -r -- "$resign_out" | grep -c 'origin/stack-b has the old commits: force-push with git push --force-with-lease$')"
expect "gresign names a stacked branch's differently named upstream in its force-push" 1 \
  "$(print -r -- "$resign_out" | grep -c 'origin/stack-a-remote has the old commits: force-push with git push --force-with-lease --no-force-if-includes origin stack-a:stack-a-remote$')"
expect "gresign gives the force-push for a stacked branch that tracks a local branch" 1 \
  "$(print -r -- "$resign_out" | grep -c 'origin/stack-track has the old commits: force-push with git push --force-with-lease origin stack-track$')"
expect "gresign gives no force-push for a branch whose remote has none of its commits" 0 \
  "$(print -r -- "$resign_out" | grep 'has the old commits' | grep -c 'stack-local')"
expect "gresign points to gpushstack when the force-pushes cover stacked branches" 1 \
  "$(print -r -- "$resign_out" | grep -c '^🔵 .*gpushstack')"

# Only the top commit is unsigned now, so only stack-b moves: the output is
# the plain current-branch one, with no list of other branches
_fixture_git -C "$sandbox/w" -c commit.gpgsign=false commit -q --allow-empty -m B2
resign_out="$(_gresign_bare 'gresign')"
expect "gresign signs only the stack's unsigned top commit" 1 \
  "$(print -r -- "$resign_out" | grep -c 'Signed 1 of the 5 commits after origin/main$')"
expect "gresign lists no other branches when none moved" 0 \
  "$(print -r -- "$resign_out" | grep -c 'rebase.updateRefs')"
expect "gresign gives no force-push when the commits it rewrote were never pushed" 0 \
  "$(print -r -- "$resign_out" | grep -c 'has the old commits')"

# The current branch's upstream named differently: push.default=simple refuses
# a bare push there, so the force-push names it, and it works as given with the push
# settings of git/gitconfig
local resign_push
_fixture_git -C "$sandbox/w" -c commit.gpgsign=false commit -q --allow-empty -m B2b
_fixture_git -C "$sandbox/w" push -q origin stack-b:stack-b-remote
_fixture_git -C "$sandbox/w" branch -q --set-upstream-to origin/stack-b-remote stack-b
resign_out="$(_gresign_bare 'gresign')"
expect "gresign names the current branch's differently named upstream in its force-push" 1 \
  "$(print -r -- "$resign_out" | grep -c 'origin/stack-b-remote has the old commits: force-push with git push --force-with-lease --no-force-if-includes origin stack-b:stack-b-remote$')"
resign_push="$(print -r -- "$resign_out" | sed -n 's/.*force-push with git //p')"
_fixture_git -C "$sandbox/w" -c push.default=simple -c push.useForceIfIncludes=true ${=resign_push}
expect "gresign's force-push to a differently named upstream works with git/gitconfig's push settings" \
  "$(git -C "$sandbox/w" rev-parse stack-b)" "$(git -C "$sandbox/w" ls-remote origin refs/heads/stack-b-remote | cut -f1)"
_fixture_git -C "$sandbox/w" branch -q --set-upstream-to origin/stack-b stack-b

# stack-mid sits inside the next rewrite, so the stacked-branch path runs
_fixture_git -C "$sandbox/w" branch stack-mid
_fixture_git -C "$sandbox/w" -c commit.gpgsign=false commit -q --allow-empty -m B3
expect "gresign leaves no globals behind when it moves a stacked branch" '' \
  "$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$sandbox/w" _leak_diff 'gresign')"

# Git allows characters in a branch name that the shell reads as syntax. The
# name must stay one word however _push_target's line is split, and the
# force-push that gresign prints must still be one a shell reads as given:
# topic/a&b is on origin under its own name, with no upstream set, next to
# someone else's topic/a.
_resign_origin() {  # the tip of each named branch on origin, or "missing", space separated
  local b
  for b in "$@"; do
    print -r -- "$(git -C "$sandbox/up.git" rev-parse --verify --quiet "refs/heads/$b" || print missing)"
  done | paste -sd ' '
}
_fixture_git -C "$sandbox/w" checkout -q --no-track -b 'topic/a&b' origin/main
_fixture_git -C "$sandbox/w" -c commit.gpgsign=false commit -q --allow-empty -m AB1
_fixture_git -C "$sandbox/w" push -q origin 'topic/a&b' origin/main:refs/heads/topic/a
resign_out="$(_gresign_bare 'gresign')"
expect "gresign gives the force-push for a branch named topic/a&b, quoted for the shell" 1 \
  "$(print -r -- "$resign_out" | grep -c "origin/topic/a&b has the old commits: force-push with git push --force-with-lease origin 'topic/a&b'\$")"
resign_push="$(print -r -- "$resign_out" | sed -n 's/.*force-push with git //p')"
( cd -- "$sandbox/w" && GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
    zsh -f -c "git ${resign_push:-status}" ) >>"$setup_log" 2>&1
expect "gresign's force-push for topic/a&b, run as printed, pushes that branch and leaves topic/a alone" \
  "$(git -C "$sandbox/w" rev-parse 'topic/a&b' origin/main | paste -sd ' ')" "$(_resign_origin 'topic/a&b' topic/a)"
