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
expect "gresign --dry-run refuses a range with a merge commit as a real run does" "$resign_out|1" \
  "$(TESTCWD="$sandbox/w" _isolated 'gresign --dry-run' 2>&1)|$?"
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

_resign_go_back() {  # <commands>: run gresign's commands that go back, as printed, in the work tree, stopping at the first that fails
  ( cd -- "$sandbox/w" && GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
      zsh -f -e -c "${1:-false}" ) >>"$setup_log" 2>&1
}

# A fixup that does what a commit after its target does leaves that commit
# empty: the rebase drops it and goes on, where an interactive one would stop.
# Here the fold also changes the files: the fixup adds h again after feat: c
# removed it, so it folds in before that removal, and the branch ends without
# h. The commits are signed, but gresign fails, and says how to go back. The
# branch is on origin, where a fold that kept the files would need a force-push.
local resign_old_tip resign_back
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
_fixture_git -C "$sandbox/w" push -q origin emptied
resign_old_tip="$(git -C "$sandbox/w" rev-parse HEAD)"
resign_out="$(_gresign_bare 'gresign')"
expect "gresign fails when folding changes the files at the end of the branch" 1 "$?"
expect "gresign drops a commit that folding leaves empty" 'feat: a|feat: c|' "$(_gresign_subjects)"
expect "gresign signs the commits also when folding changes the files" 'G G' \
  "$(_gresign_sigs "$resign_base..HEAD")"
expect "gresign names the files that folding changed, after the fixups folded and the commits dropped as empty" 1 \
  "$(print -r -- "$resign_out" | grep -c '^🔴 gresign: signed 2 commits after origin/main (1 fixup folded, 1 commit dropped as empty), but the fold changed these files, which are not as they were on the branch: h$')"
expect "gresign prints no success line when folding changes the files" 0 \
  "$(print -r -- "$resign_out" | grep -c '✅')"
expect "gresign gives no force-push when folding changes the files" 0 \
  "$(print -r -- "$resign_out" | grep -c 'force-push')"
resign_back="$(print -r -- "$resign_out" | sed -n 's/^ *\(git reset --keep [0-9a-f]*\)$/\1/p')"
expect "gresign gives the command that goes back to the commits as they were" \
  "git reset --keep $resign_old_tip" "$resign_back"
_resign_go_back "$resign_back"
expect "gresign's command, run as printed, brings back the old tip and the file" "$resign_old_tip h" \
  "$(git -C "$sandbox/w" rev-parse HEAD) $(cat -- "$sandbox/w/h" 2>&1)"
# In progress only when the checks above failed: keep it from the checks below
_fixture_git -C "$sandbox/w" rebase --abort

# feat: d removes h once more, so the files end as they were: the fold drops it
# too, and gresign succeeds, with both dropped commits on its success line
_fixture_git -C "$sandbox/w" checkout -q -b emptied-kept "$resign_old_tip"
_fixture_git -C "$sandbox/w" rm -q h
_fixture_git -C "$sandbox/w" commit -q -m 'feat: d'
resign_out="$(_gresign_bare 'gresign')"
expect "gresign succeeds when folding drops commits as empty and the files stay the same" 0 "$?"
expect "gresign counts the commits dropped as empty on its success line" 1 \
  "$(print -r -- "$resign_out" | grep -c '^✅ Signed 2 commits after origin/main (1 fixup folded, 2 commits dropped as empty)$')"
_fixture_git -C "$sandbox/w" rebase --abort

# A comparison that git cannot make is not taken for files that stay the same:
# this stand-in git fails at it, so gresign fails, and says how to go back
local resign_no_diff="$sandbox/no-diff-tree"
mkdir "$resign_no_diff"
print -r -- '#!/bin/sh
case " $* " in
  *" diff-tree "*) echo "stub: no diff-tree" >&2; exit 1 ;;
esac
exec "'"${commands[git]}"'" "$@"' > "$resign_no_diff/git"
chmod +x "$resign_no_diff/git"
_resign_fixup_branch no-compare fixup
head_before="$(git -C "$sandbox/w" rev-parse HEAD)"
resign_out="$(PATH="$resign_no_diff:$PATH" _gresign_bare 'gresign')"
expect "gresign fails when git cannot compare the files before and after the fold" 1 "$?"
expect "gresign passes on why git could not compare the files, says so, and prints no success line" '1 1 0' \
  "$(print -r -- "$resign_out" | grep -c '^stub: no diff-tree$') $(print -r -- "$resign_out" | grep -c '^🔴 gresign: signed 1 commit after origin/main (1 fixup folded), but git could not compare the files ') $(print -r -- "$resign_out" | grep -c '✅')"
expect "gresign gives the command that goes back when git cannot compare the files" \
  "git reset --keep $head_before" "$(print -r -- "$resign_out" | sed -n 's/^ *\(git reset --keep [0-9a-f]*\)$/\1/p')"

# Two fixups that leave three commits empty: each count has its own plural
local resign_file
_fixture_git -C "$sandbox/w" checkout -q -b emptied-more "$resign_base"
for resign_file in g h k m; do
  print "$resign_file" > "$sandbox/w/$resign_file"
  _fixture_git -C "$sandbox/w" add "$resign_file"
  _fixture_git -C "$sandbox/w" commit -q -m "feat: $resign_file"
done
_fixture_git -C "$sandbox/w" rm -q h k m
_fixture_git -C "$sandbox/w" commit -q -m 'feat: none'
print h > "$sandbox/w/h"
_fixture_git -C "$sandbox/w" add h
_fixture_git -C "$sandbox/w" commit -q --fixup HEAD~4
print k > "$sandbox/w/k"
print m > "$sandbox/w/m"
_fixture_git -C "$sandbox/w" add k m
_fixture_git -C "$sandbox/w" commit -q --fixup HEAD~5
resign_out="$(_gresign_bare 'gresign')"
expect "gresign drops every commit that folding leaves empty" 'feat: g|feat: none|' "$(_gresign_subjects)"
expect "gresign counts several fixups folded and several commits dropped as empty, and names every file that changed" 1 \
  "$(print -r -- "$resign_out" | grep -c '^🔴 gresign: signed 2 commits after origin/main (2 fixups folded, 3 commits dropped as empty), but the fold changed these files, .*: h, k, m$')"
_fixture_git -C "$sandbox/w" rebase --abort

# The files change also when no commit is dropped, so the count of those is not
# the sign: h is there before the commits to sign, feat: b removes it, and the
# fixup of feat: a, which restores it, folds in before that removal
_fixture_git -C "$sandbox/w" checkout -q -b undone "$resign_base"
print h > "$sandbox/w/h"
_fixture_git -C "$sandbox/w" add h
_fixture_git -C "$sandbox/w" commit -q -m 'feat: h'
print g > "$sandbox/w/g"
_fixture_git -C "$sandbox/w" add g
_fixture_git -C "$sandbox/w" commit -q -m 'feat: a'
print b > "$sandbox/w/b"
_fixture_git -C "$sandbox/w" rm -q h
_fixture_git -C "$sandbox/w" add b
_fixture_git -C "$sandbox/w" commit -q -m 'feat: b'
print h > "$sandbox/w/h"
print more >> "$sandbox/w/g"
_fixture_git -C "$sandbox/w" add g h
_fixture_git -C "$sandbox/w" commit -q --fixup HEAD~1
resign_out="$(_gresign_bare 'gresign HEAD~3')"
expect "gresign fails when folding changes the files with no commit dropped" 1 "$?"
expect "gresign names the file that folding changed when no commit is dropped" 1 \
  "$(print -r -- "$resign_out" | grep -c '^🔴 gresign: signed 2 commits after HEAD~3 (1 fixup folded), but the fold changed these files, .*: h$')"
_fixture_git -C "$sandbox/w" rebase --abort

# With rebase.updateRefs the rebase also moves the branches stacked inside the
# rewritten range, which git reset does not put back: each has a command of its
# own, quoted when its name holds shell syntax. The branch is emptied again,
# with its four commits back, a branch at feat: a and one at feat: b.
local resign_old_stacked
_fixture_git -C "$sandbox/w" config rebase.updateRefs true
_fixture_git -C "$sandbox/w" checkout -q -B emptied "$resign_old_tip"
_fixture_git -C "$sandbox/w" branch 'lost/a&b' HEAD~3
_fixture_git -C "$sandbox/w" branch lost-mid HEAD~2
resign_old_stacked="$(git -C "$sandbox/w" rev-parse 'lost/a&b' lost-mid | paste -sd ' ')"
resign_out="$(_gresign_bare 'gresign')"
expect "gresign fails when folding changes the files of a stack of branches" 1 "$?"
expect "gresign gives the command that puts back each stacked branch the rebase moved" \
  "git branch -f lost-mid ${resign_old_stacked#* }|git branch -f 'lost/a&b' ${resign_old_stacked% *}|" \
  "$(print -r -- "$resign_out" | sed -n 's/^ *\(git branch -f .*\)$/\1/p' | tr '\n' '|')"
resign_back="$(print -r -- "$resign_out" | sed -n 's/^ *\(git \(reset --keep\|branch -f\) .*\)$/\1/p')"
_resign_go_back "$resign_back"
expect "gresign's commands, run as printed, put the stack back where it was" "$resign_old_tip $resign_old_stacked" \
  "$(git -C "$sandbox/w" rev-parse emptied 'lost/a&b' lost-mid | paste -sd ' ')"
expect "gresign leaves no globals behind when folding changes the files" '' \
  "$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$sandbox/w" _leak_diff 'gresign')"
_fixture_git -C "$sandbox/w" rebase --abort
_fixture_git -C "$sandbox/w" config --unset rebase.updateRefs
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
expect "gresign --no-squash reports no fixups folded and no commits dropped" 1 \
  "$(print -r -- "$resign_out" | grep -c 'Signed 2 commits after origin/main$')"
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

# --dry-run folds in a clone and reports. Each branch here starts at the Branch
# base and is unsigned.
_resign_commit() {  # <file> <text> <git commit argument>...: commit that file with that text
  print -r -- "$2" > "$sandbox/w/$1"
  _fixture_git -C "$sandbox/w" add -- "$1"
  _fixture_git -C "$sandbox/w" commit -q "${@:3}"
}
_resign_says() {  # <text>: how many lines of $resign_out contain it
  print -r -- "$resign_out" | grep -cF -- "$1"
}

# A clean fold
_fixture_git -C "$sandbox/w" checkout -q -b dry-clean "$resign_base"
_resign_commit own.txt $'1\n2\n3' -m 'feat: own'
_resign_commit other.txt 1 -m 'feat: other'
_resign_commit own.txt $'1\ntwo\n3' --fixup HEAD~1
head_before="$(git -C "$sandbox/w" rev-parse HEAD)"
resign_out="$(_gresign_bare 'gresign --dry-run')"
expect "gresign --dry-run returns 0 when the fixup folds" 0 "$?"
expect "gresign --dry-run leaves the branch as it is" "$head_before" \
  "$(git -C "$sandbox/w" rev-parse HEAD)"
expect "gresign --dry-run says how many commits a real run rewrites and signs" 1 \
  "$(_resign_says 'would rewrite 3 commits after origin/main, fold 1 fixup and sign the 2 commits left')"
expect "gresign --dry-run names each fixup and its target" 1 \
  "$(print -r -- "$resign_out" | grep -cE '^  fixup! feat: own \([0-9a-f]+\) into feat: own \([0-9a-f]+\)$')"
expect "gresign --dry-run says that the files stay the same" 1 \
  "$(_resign_says '✅ Every fixup folds, and the files stay the same')"

# A fixup that conflicts with its target, because of a commit between them
_fixture_git -C "$sandbox/w" checkout -q -b dry-conflict "$resign_base"
_resign_commit own.txt $'1\n2\n3' -m 'feat: own'
_resign_commit own.txt $'1\ntwo\n3' -m 'feat: reword'
_resign_commit own.txt $'1\nTWO\n3' --fixup HEAD~1
resign_out="$(_gresign_bare 'gresign --dry-run')"
expect "gresign --dry-run returns 1 when a fixup conflicts with its target" 1 "$?"
expect "gresign --dry-run names the fixup that conflicts, its target and the files" 1 \
  "$(print -r -- "$resign_out" | grep -cE '^🔴 gresign: fixup! feat: own \([0-9a-f]+\) does not fold into feat: own \([0-9a-f]+\): it conflicts in own\.txt$')"

# An ordinary commit that conflicts after the fixups before it have folded
_fixture_git -C "$sandbox/w" checkout -q -b dry-ordinary "$resign_base"
_resign_commit other.txt 1 -m 'feat: other'
_resign_commit own.txt $'1\n2\n3' -m 'feat: own'
_resign_commit own.txt $'1\n2\n3\nx' -m 'feat: addx'
_resign_commit own.txt $'1\n2\n3' -m 'feat: rmx'
_resign_commit other.txt 2 --fixup HEAD~3
_resign_commit own.txt $'1\n2\n3\ny' --fixup HEAD~3
resign_out="$(_gresign_bare 'gresign --dry-run')"
expect "gresign --dry-run returns 1 when an ordinary commit no longer applies" 1 "$?"
expect "gresign --dry-run names the ordinary commit that conflicts, and the files" 1 \
  "$(print -r -- "$resign_out" | grep -cE '^🔴 gresign: feat: addx \([0-9a-f]+\), an ordinary commit and not a fixup, does not apply .*: it conflicts in own\.txt$')"
expect "gresign --dry-run names the fixup folded before it that touches those files, and no other" \
  'fixup! feat: own' \
  "$(print -r -- "$resign_out" | sed -n 's/^  Folded before it and touching those files: \(.*\) ([0-9a-f]*)$/\1/p')"

# The same when the fixup touches the file under a name it got later
_fixture_git -C "$sandbox/w" checkout -q -b dry-renamed dry-ordinary~3
_fixture_git -C "$sandbox/w" mv own.txt new.txt
_resign_commit new.txt $'1\n2\n3' -m 'feat: rmx and rename'
_resign_commit new.txt $'1\n2\n3\ny' --fixup HEAD~2
resign_out="$(_gresign_bare 'gresign --dry-run')"
expect "gresign --dry-run names every fixup folded before an ordinary commit when none has the file's name" \
  'fixup! feat: own' \
  "$(print -r -- "$resign_out" | sed -n 's/^  Folded before it, none of them touching a file of that name: \(.*\) ([0-9a-f]*)$/\1/p')"

# A fixup whose target is not after the Branch base stays a commit of its own,
# while the other folds
_fixture_git -C "$sandbox/w" checkout -q -b dry-no-target dry-clean
_resign_commit other.txt 2 -m 'fixup! feat: gone'
resign_out="$(_gresign_bare 'gresign --dry-run')"
expect "gresign --dry-run returns 1 when a fixup has no target among the commits" 1 "$?"
expect "gresign --dry-run names the fixup that has no target" 1 \
  "$(print -r -- "$resign_out" | grep -cE '^🔴 gresign: fixup! feat: gone \([0-9a-f]+\) has no target .*origin/main')"
expect "gresign --dry-run does not say that every fixup folds when one has no target" 0 \
  "$(_resign_says 'Every fixup folds')"
expect "gresign --dry-run says how the other fixups fold when one has no target" 1 \
  "$(_resign_says '🔵 Every other fixup folds, and the files stay the same')"

# No fixups, and --no-squash with fixups: nothing to rehearse. The options are
# read in any order.
_fixture_git -C "$sandbox/w" checkout -q -b dry-no-fixups dry-clean~1
resign_out="$(_gresign_bare 'gresign -n')"
expect "gresign --dry-run returns 0 on a branch with no fixups" 0 "$?"
expect "gresign --dry-run says that there is nothing to fold" 1 \
  "$(_resign_says 'It would sign 2 commits after origin/main. There are no fixups to fold.')"
_fixture_git -C "$sandbox/w" checkout -q dry-conflict
resign_out="$(_gresign_bare 'gresign --no-squash --dry-run')"
expect "gresign --no-squash --dry-run returns 0, whatever a fold would do" 0 "$?"
expect "gresign --no-squash --dry-run says how many commits it would sign" 1 \
  "$(_resign_says 'It would sign 3 commits after origin/main.')"
expect "gresign --dry-run --no-squash does the same" "$resign_out" \
  "$(_gresign_bare 'gresign --dry-run --no-squash')"
resign_out="$(_gresign_bare 'gresign HEAD~1 --no-squash -n')"
expect "gresign --dry-run covers only the commits after a ref, given before the options too" 1 \
  "$(_resign_says 'It would sign 1 commit after HEAD~1.')"
expect "gresign --dry-run changes nothing with --no-squash" '' \
  "$(_gresign_sigs origin/main..HEAD | tr -d 'N ')"

# With no Rewrite boundary, as on a default branch with no tag yet, the root
# commit is rewritten too, so no commit comes before the ones it names
_root_repo "$sandbox/no-boundary" 2
resign_out="$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
  TESTCWD="$sandbox/no-boundary" _isolated 'gresign --dry-run' 2>&1)"
expect "gresign --dry-run speaks of the whole history when there is no Rewrite boundary" 1 \
  "$(_resign_says 'It would sign 2 commits in the whole history. There are no fixups to fold.')"

# Options and arguments it does not know are refused, not taken for a ref
resign_out="$(_gresign_bare 'gresign --dry-runs')"
expect "gresign refuses an unknown option" 1 "$?"
expect "gresign names the unknown option and points to its help" \
  $'🔴 gresign: unknown option: --dry-runs\nRun \'gresign --help\' for usage.' "$resign_out"
resign_out="$(_gresign_bare 'gresign HEAD~1 HEAD~2')"
expect "gresign refuses a second ref" 1 "$?"
expect "gresign names the second ref and points to its help" \
  $'🔴 gresign: unexpected argument: HEAD~2\nRun \'gresign --help\' for usage.' "$resign_out"

# Every commit signed: nothing to fold, or only a fixup that cannot
_fixture_git -C "$sandbox/w" checkout -q -b dry-signed "$resign_base"
_resign_commit own.txt 1 -S -m 'feat: own'
resign_out="$(_gresign_bare 'gresign --dry-run')"
expect "gresign --dry-run returns 0 on a fully signed branch" 0 "$?"
expect "gresign --dry-run says that a fully signed branch has nothing to sign or fold" 1 \
  "$(_resign_says 'gresign: nothing to sign after origin/main: every commit is signed, and there are no fixups to fold')"
_resign_commit own.txt 2 -S -m 'fixup! feat: gone'
resign_out="$(_gresign_bare 'gresign --dry-run')"
expect "gresign --dry-run returns 1 on a signed fixup with no target" 1 "$?"
expect "gresign --dry-run names a signed fixup with no target, and has nothing to sign" \
  $'🔵 gresign: nothing to sign after origin/main: every commit is signed\n🔴 gresign: fixup! feat: gone has no target among the commits before it after origin/main, so a real run would leave it unfolded' \
  "$(print -r -- "$resign_out" | sed -E 's/ \([0-9a-f]+\)//')"

# A clean fold can still change the files: the fixup adds h, which feat: b adds
# too and feat: c removes, so the branch ends with h and the folded one without
_fixture_git -C "$sandbox/w" checkout -q -b dry-differs "$resign_base"
_resign_commit own.txt 1 -m 'feat: a'
_resign_commit h 1 -m 'feat: b'
_fixture_git -C "$sandbox/w" rm -q h
_fixture_git -C "$sandbox/w" commit -q -m 'feat: c'
_resign_commit h 1 --fixup HEAD~2
resign_out="$(_gresign_bare 'gresign --dry-run')"
expect "gresign --dry-run returns 1 when the files come out different" 1 "$?"
expect "gresign --dry-run names the files that come out different" 1 \
  "$(_resign_says '🔴 gresign: the fold goes through, but these files would not be as they are on the branch: h')"
expect "gresign --dry-run counts the commits left without one that folding empties" 1 \
  "$(_resign_says 'fold 1 fixup and sign the 2 commits left')"

# git stops without a conflict on a fixup that undoes all of its target
_fixture_git -C "$sandbox/w" checkout -q -b dry-undone "$resign_base"
_resign_commit own.txt 1 -m 'feat: own\n'
_fixture_git -C "$sandbox/w" rm -q own.txt
_fixture_git -C "$sandbox/w" commit -q --fixup HEAD
resign_out="$(_gresign_bare 'gresign --dry-run')"
expect "gresign --dry-run returns 1 when a fixup undoes all of its target" 1 "$?"
expect "gresign --dry-run says that a fixup undoes its target, with each subject as it is" 1 \
  "$(print -r -- "$resign_out" | grep -cE '^🔴 gresign: fixup! feat: own\\n \([0-9a-f]+\) does not fold into feat: own\\n \([0-9a-f]+\): it undoes all of it, which leaves an empty commit$')"

# A squash! combines the messages with no editor: the one set here fails
_resign_fixup_branch dry-squash squash
resign_out="$(_gresign_bare 'gresign --dry-run')"
expect "gresign --dry-run folds a squash! commit without opening an editor" 0 "$?"
expect "gresign --dry-run names a squash! commit and its target" 1 \
  "$(print -r -- "$resign_out" | grep -cE '^  squash! F1 \([0-9a-f]+\) into F1 \([0-9a-f]+\)$')"

# git refusing the rebase is a failure, not a clean fold. Only the rebase that
# folds drops empty commits; the probe that lists the fixups does not.
print -r -- '#!/bin/sh
case " $* " in
  *" --empty=drop "*) echo "stub: no rebase" >&2; exit 1 ;;
esac
exec "'"${commands[git]}"'" "$@"' > "$resign_old_git/git"
resign_out="$(PATH="$resign_old_git:$PATH" _gresign_bare 'gresign --dry-run')"
expect "gresign --dry-run returns 1 when git refuses the rebase" 1 "$?"
expect "gresign --dry-run shows why git refused the rebase" \
  $'🔴 gresign: could not rehearse the fold, which says nothing about the commits; git says:\nstub: no rebase' \
  "$resign_out"

# Nor is git failing partway a commit that does not apply: the older files of a
# partial clone are on its remote, where a real run would fetch them
_fixture_git -C "$sandbox/w" config uploadpack.allowFilter true
_fixture_git clone --filter=blob:none --branch dry-clean "file://$sandbox/w" "$sandbox/partial"
_fixture_identity "$sandbox/partial"
resign_out="$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
  TESTCWD="$sandbox/partial" _isolated 'gresign --dry-run HEAD~3' 2>&1)"
expect "gresign --dry-run returns 1 in a partial clone without the files it needs" 1 "$?"
expect "gresign --dry-run blames no commit when git fails partway" \
  $'🔴 gresign: could not rehearse the fold, which says nothing about the commits; git says:\nerror: unable to read sha1 file of own.txt' \
  "$(print -r -- "$resign_out" | sed -n '1,2s/ ([0-9a-f]*)$//; 1,2p')"

# Nor does the dry run take a comparison that git cannot make for files that
# stay the same: the stand-in git fails at it once the fold has gone through
_fixture_git -C "$sandbox/w" checkout -q dry-clean
resign_out="$(PATH="$resign_no_diff:$PATH" _gresign_bare 'gresign --dry-run')"
expect "gresign --dry-run returns 1 when git cannot compare the files before and after the fold" 1 "$?"
expect "gresign --dry-run passes on why git could not compare the files, says so, and prints no success line" '1 1 0' \
  "$(_resign_says 'stub: no diff-tree') $(print -r -- "$resign_out" | grep -c '^🔴 gresign: the fold goes through, but git could not compare the files ') $(_resign_says 'the files stay the same')"

# A clean and a conflicting fold in a linked worktree with a stash and with
# staged, unstaged and untracked changes: no file of either worktree or of the
# repo changes, and the clone goes away. Each runs a second time with the
# variables that git sets for a hook, which must not send the rebase to the
# user's repo.
local resign_tmp="$sandbox/tmp" resign_branch resign_state
mkdir "$resign_tmp"
_resign_state() {  # every file of both worktrees and of the repo, by checksum
  find "$sandbox/w" "$sandbox/linked" -type f -exec cksum {} + | sort | cksum
}
_fixture_git -C "$sandbox/w" checkout -q feat
for resign_branch in dry-clean dry-conflict; do
  _fixture_git -C "$sandbox/w" worktree add "$sandbox/linked" "$resign_branch"
  print stashed >> "$sandbox/linked/own.txt"
  _fixture_git -C "$sandbox/linked" stash
  print staged >> "$sandbox/linked/own.txt"
  _fixture_git -C "$sandbox/linked" add own.txt
  print unstaged >> "$sandbox/linked/own.txt"
  print untracked > "$sandbox/linked/new.txt"
  resign_state="$(_resign_state)"
  resign_out="$(TMPDIR="$resign_tmp" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
    TESTCWD="$sandbox/linked" _isolated 'gresign --dry-run
      export GIT_DIR="$(git rev-parse --absolute-git-dir)" GIT_WORK_TREE="$PWD"
      export GIT_INDEX_FILE="$GIT_DIR/index"
      gresign --dry-run' 2>&1)"
  expect "gresign --dry-run folds $resign_branch in a linked worktree, also with GIT_DIR set" 2 \
    "$(_resign_says 'dry run, nothing changed')"
  expect "gresign --dry-run of $resign_branch leaves refs, stash, index and files as they are" \
    "$resign_state" "$(_resign_state)"
  expect "gresign --dry-run of $resign_branch leaves no clone behind" '' "$(ls -A -- "$resign_tmp")"
  _fixture_git -C "$sandbox/w" worktree remove --force "$sandbox/linked"
done

# No hook runs and nothing is signed, whatever the user's own Git config says:
# git 2.54 can also take a hook's command from there
local resign_hook
mkdir "$sandbox/hooks"
for resign_hook in pre-rebase post-checkout prepare-commit-msg commit-msg post-commit post-rewrite; do
  print -r -- '#!/bin/sh
echo "${0##*/}" >> "'"$sandbox/ran"'"' > "$sandbox/hooks/$resign_hook"
  chmod +x "$sandbox/hooks/$resign_hook"
done
_failing_stub "$sandbox/no-gpg"
cat > "$sandbox/user.gitconfig" <<CONFIG
[core]
  hooksPath = $sandbox/hooks
[commit]
  gpgSign = true
[gpg]
  program = $sandbox/no-gpg
[hook "from config"]
  event = pre-rebase
  event = post-checkout
  event = post-rewrite
  command = echo config >> "$sandbox/ran"
CONFIG
_fixture_git -C "$sandbox/w" checkout -q dry-clean
GIT_CONFIG_GLOBAL="$sandbox/user.gitconfig" GIT_CONFIG_SYSTEM=/dev/null \
  TESTCWD="$sandbox/w" _isolated 'gresign --dry-run' >>"$setup_log" 2>&1
expect "gresign --dry-run folds when the user's config signs every commit" 0 "$?"
expect "gresign --dry-run runs no hooks" '' "$(cat -- "$sandbox/ran" 2>/dev/null)"

# Interrupted while it looks for the fixups or while it folds them, it still
# cleans up. The stand-in git signals its whole process group, as a terminal or
# a timeout does, and setsid keeps that group to this run.
local resign_step resign_try
for resign_step in 'rebase --interactive' 'rebase --no-gpg-sign'; do
  print -r -- '#!/bin/sh
case "$* " in
  "'"$resign_step"' "*) ls -A -- "'"$resign_tmp"'" > "'"$sandbox/during"'"; kill -s TERM 0; sleep 5 ;;
esac
exec "'"${commands[git]}"'" "$@"' > "$resign_old_git/git"
  rm -f -- "$sandbox/during"
  (
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TMPDIR="$resign_tmp"
    cd -- "$sandbox/w" && PATH="$resign_old_git:$PATH" setsid --wait zsh -f -c '
      fpath=($1 $fpath); autoload -Uz -- "$1"/*(:t); gresign --dry-run' zsh "$functions_dir"
  ) >>"$setup_log" 2>&1
  # The shell may be gone before its subshell has removed the clone
  for resign_try in {1..50}; do
    [[ -z "$(ls -A -- "$resign_tmp")" ]] && break
    sleep 0.1
  done
  expect "gresign --dry-run has a temporary directory of its own during git $resign_step" 1 \
    "$(wc -l < "$sandbox/during")"
  expect "gresign --dry-run leaves nothing behind when git $resign_step is interrupted" '' \
    "$(ls -A -- "$resign_tmp")"
done

expect "gresign --dry-run leaves no globals behind" '' \
  "$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$sandbox/w" _leak_diff 'gresign --dry-run')"
