# covers: omz/completions/_gwtland omz/scripts/gwtland
# gwtland: land a linked worktree's branch for real. _gwl_fixture builds a
# main checkout m on main (C1) and a worktree m/.worktrees/wt on branch wt,
# created with --track main as the worktree hooks do, holding W1 and a fixup!
# of it, which gwtland folds. The repo config turns on the settings gwtland must
# override: updateRefs would move other branches, and verifySignatures would
# refuse the unsigned commits.
local gwl gwl_wt gwl_out gwl_rc gwl_main gwl_tip
integer gwl_n=0
_gwl_commit() {  # _gwl_commit <dir> <file> <subject>: append subject to file and commit it
  print -r -- "$3" >> "$1/$2"
  _fixture_git -C "$1" add -- "$2"
  _fixture_git -C "$1" commit -qm "$3"
}
_gwl_fixture() {  # a fresh fixture: the main checkout in $gwl, the worktree in $gwl_wt
  gwl="$sandbox/$(( ++gwl_n ))/m"
  _fixture_git init -q -b main "$gwl"
  gwl=${gwl:A}
  gwl_wt="$gwl/.worktrees/wt"
  _fixture_identity "$gwl"
  _fixture_git -C "$gwl" config rebase.updateRefs true
  _fixture_git -C "$gwl" config merge.verifySignatures true
  _gwl_commit "$gwl" f C1
  _fixture_git -C "$gwl" worktree add -q -b wt --track "$gwl_wt" main
  _gwl_commit "$gwl_wt" w W1
  _gwl_commit "$gwl_wt" w "fixup! W1"
}
# GIT_EDITOR=false turns an editor that should not open into a failure
_gwl_run() {  # _gwl_run <snippet> [dir]: run in the worktree with no ambient git config; combined output
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_EDITOR=false \
    TESTCWD="${2:-$gwl_wt}" _isolated "$1" 2>&1
}
_gwl_log() {  # _gwl_log <rev>: its subjects, newest first
  git -C "$gwl" log --format=%s "$1" | paste -sd '|'
}
_gwl_kept() {  # whether the worktree and its branch are still there
  print -r -- "$([[ -d $gwl_wt ]] && print dir) $(git -C "$gwl" rev-parse --verify --quiet refs/heads/wt >/dev/null && print branch)"
}
_gwl_paused() {  # whether a rebase is in progress in the worktree
  [[ -d $(git -C "$gwl_wt" rev-parse --path-format=absolute --git-path rebase-merge) ]] && print yes
}

# The start branch is checked out in the main worktree and has moved on: the
# branch is rebased onto it, its own fixup! is folded and main is fast-forwarded
# there. A signature would fail here, and the branch side has W1 in its history.
_gwl_fixture
_gwl_commit "$gwl" f C2
_fixture_git -C "$gwl" branch side wt~1
_fixture_git -C "$gwl" config commit.gpgsign true
_fixture_git -C "$gwl" config gpg.program false
gwl_out="$(_gwl_run 'gwtland; print -r -- "rc=$? pwd=$PWD"')"
expect "gwtland succeeds and leaves the shell in the start branch's worktree" "rc=0 pwd=$gwl" \
  "$(print -r -- "$gwl_out" | tail -n 1)"
expect "gwtland rebases onto the start branch and fast-forwards it, folding the branch's own fixup!" \
  'W1|C2|C1' "$(_gwl_log main)"
expect "gwtland moves no other branch when it rebases" 'W1|C1' "$(_gwl_log side)"
expect "gwtland updates the files of the worktree the start branch is checked out in" \
  $'W1\nfixup! W1' "$(cat -- "$gwl/w")"
expect "gwtland removes the worktree and deletes its branch" ' ' "$(_gwl_kept)"
expect "gwtland says the landed commits need gresign" 1 \
  "$(print -r -- "$gwl_out" | grep -c '^⚠️ main has 1 new unsigned commit: the maintainer must run gresign before pushing it')"
expect "gwtland says how many commits it landed and how many fixups it folded" 1 \
  "$(print -r -- "$gwl_out" | grep -c '^✅ Landed 1 commit (1 fixup folded) from wt on main, ')"

# The branch's own fixup! is folded also when the start branch has not moved on
_gwl_fixture
_fixture_git -C "$gwl" branch side wt~1
gwl_tip="$(git -C "$gwl" rev-parse side)"
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland lands a branch already on the start branch's tip" 0 "$gwl_rc"
expect "gwtland folds the branch's own fixup! on the start branch's tip" 'W1|C1' "$(_gwl_log main)"
expect "gwtland moves no other branch when it folds" "$gwl_tip" "$(git -C "$gwl" rev-parse side)"

# A fixup of a landed commit has no target in the branch, so there is nothing to
# fold and the branch is landed as it is
_gwl_fixture
_fixture_git -C "$gwl_wt" reset -q --hard HEAD~1
_gwl_commit "$gwl_wt" a "fixup! C1"
gwl_tip="$(git -C "$gwl_wt" rev-parse HEAD)"
gwl_out="$(_gwl_run 'gwtland')"
expect "gwtland does not rewrite a branch on the start branch's tip with nothing to fold" \
  "$gwl_tip" "$(git -C "$gwl" rev-parse main)"
expect "gwtland says nothing of folded fixups when it folds none" 1 \
  "$(print -r -- "$gwl_out" | grep -c '^✅ Landed 2 commits from wt on main, ')"

# Fixups of a landed commit stay commits of their own, in order, next to a
# fixup! that folds
_gwl_fixture
_gwl_commit "$gwl_wt" a "fixup! C1"
_gwl_commit "$gwl_wt" b "fixup! C1"
_gwl_commit "$gwl_wt" w "fixup! W1"
_gwl_commit "$gwl" f C2
gwl_out="$(_gwl_run 'gwtland')"
expect "gwtland keeps the fixups of a landed commit, in order, and folds the branch's own" \
  'fixup! C1|b|fixup! C1|a|W1|w|C2|f|C1|f' \
  "$(git -C "$gwl" log --format=%s --name-only main | sed '/^$/d' | paste -sd '|')"
expect "gwtland counts only the folded fixups" 1 \
  "$(print -r -- "$gwl_out" | grep -c '^✅ Landed 3 commits (2 fixups folded) from wt on main, ')"

# gresign may fold a landed commit and its fixup on the start branch while the
# worktree is open. Once the start branch's reflog no longer says where the
# branch left it, the rebase replays the branch's copies of the two, which are
# then empty and dropped, so a later fixup of that commit must not fold into
# what it now comes after.
_gwl_fixture
_gwl_commit "$gwl" a C2
_gwl_commit "$gwl" b "fixup! C2"
_fixture_git -C "$gwl_wt" reset -q --hard main
_gwl_commit "$gwl_wt" w W1
_gwl_commit "$gwl_wt" c "fixup! C2"
_fixture_git -C "$gwl" reset -q --soft HEAD~1
_fixture_git -C "$gwl" commit -q --amend --no-edit
_fixture_git -C "$gwl" reflog expire --expire=all refs/heads/main
# --dry-run does not rebase, so it still counts both fixups as ones that fold
gwl_out="$(_gwl_run 'gwtland --dry-run')"
expect "gwtland --dry-run says its count is an estimate when the rebase can drop a target" 1 \
  "$(print -r -- "$gwl_out" | grep -c '^  fold 2 fixups into .* and keep 0 for gresign to fold (an estimate: .* already on main, ')"
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland keeps the fixup of a commit that was folded on the start branch meanwhile" \
  '0 fixup! C2|W1|C2|C1' "$gwl_rc $(_gwl_log main)"

# The worktree may also start from a fixup and its target, both on the start
# branch, before gresign folds the two there. The branch still has the old
# target, which conflicts with the folded one, but the start branch's reflog
# says where the branch left it, so only the worktree's own commit is replayed.
_gwl_fixture
_gwl_commit "$gwl" b B2
print -r -- "B2 fixed" > "$gwl/b"
_fixture_git -C "$gwl" commit -qam "fixup! B2"
_fixture_git -C "$gwl_wt" reset -q --hard main
_gwl_commit "$gwl_wt" e E
GIT_SEQUENCE_EDITOR=: _fixture_git -C "$gwl" rebase --interactive --autosquash main~2
gwl_main="$(git -C "$gwl" rev-parse main)"
gwl_out="$(_gwl_run 'gwtland --dry-run')"
expect "gwtland --dry-run plans to rebase only the worktree's own commit, and to fold nothing, on a start branch that gresign rewrote" \
  '  rebase wt (1 commit) onto main, which is 1 commit ahead, unsigned|0' \
  "$(print -r -- "$gwl_out" | grep '^  rebase ')|$(print -r -- "$gwl_out" | grep -c '^  fold ')"
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland lands with no conflict the worktree's own commit on a start branch that gresign rewrote" \
  "0 E|B2|C1 $gwl_main B2 fixed" \
  "$gwl_rc $(_gwl_log main) $(git -C "$gwl" rev-parse main~1) $(git -C "$gwl" show main:b)"

# Folding can leave a later commit empty: here fixup! W1 adds h again after W3
# removes it, so it folds in ahead of W2, which then adds nothing. That commit is
# dropped, and not counted as a folded fixup. W4 removes h once more, so the
# files end as they were, and it is dropped too. The start branch has moved on:
# what the rebase onto it changes is not taken for a change the fold made.
_gwl_lost_fixture() {  # a fresh fixture whose fixup! W1 restores h, which W3 removed after W2 added it
  _gwl_fixture
  _fixture_git -C "$gwl_wt" reset -q --hard HEAD~1
  _gwl_commit "$gwl_wt" h W2
  _fixture_git -C "$gwl_wt" rm -q h
  _fixture_git -C "$gwl_wt" commit -qm W3
  print -r -- W2 > "$gwl_wt/h"
  _fixture_git -C "$gwl_wt" add h
  _fixture_git -C "$gwl_wt" commit -qm "fixup! W1"
}
_gwl_lost_fixture
_fixture_git -C "$gwl_wt" rm -q h
_fixture_git -C "$gwl_wt" commit -qm W4
_gwl_commit "$gwl" f C2
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland drops a commit that folding leaves empty" '0 W3|W1|C2|C1' "$gwl_rc $(_gwl_log main)"
expect "gwtland does not count a dropped commit as a folded fixup" 1 \
  "$(print -r -- "$gwl_out" | grep -c '^✅ Landed 2 commits (1 fixup folded) from wt on main, ')"

# Without W4, the fold changes the files: the branch would land without h, which
# it ends with. gwtland undoes the fold and stops before the fast-forward, so
# nothing has moved, and a second run stops at the same place.
_gwl_lost_fixture
gwl_main="$(git -C "$gwl" rev-parse main)" gwl_tip="$(git -C "$gwl_wt" rev-parse HEAD)"
local gwl_try
for gwl_try in first second; do
  gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
  expect "gwtland fails when folding changes the files, on the $gwl_try run" 1 "$gwl_rc"
  expect "gwtland names the files that folding changed, on the $gwl_try run" 1 \
    "$(print -r -- "$gwl_out" | grep -c "^🔴 gwtland: folding wt's fixups changed these files, .*: h\$")"
  expect "gwtland says to make the fixup an ordinary commit and run it again, on the $gwl_try run" 1 \
    "$(print -r -- "$gwl_out" | grep -c '^  .*Make that fixup an ordinary commit.*then run gwtland again')"
  expect "gwtland keeps the start branch, the worktree and the branch as they were, on the $gwl_try run" \
    "$gwl_main $gwl_tip dir branch" "$(git -C "$gwl" rev-parse main wt | paste -sd ' ') $(_gwl_kept)"
  expect "gwtland leaves the worktree's files as they were and no rebase in progress, on the $gwl_try run" \
    'W2  ' "$(cat -- "$gwl_wt/h") $(git -C "$gwl_wt" status --porcelain) $(_gwl_paused)"
done
expect "gwtland leaves no globals behind when folding changes the files" '' \
  "$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$gwl_wt" _leak_diff 'gwtland')"
# With the fixup as an ordinary commit, the branch lands with the file
_fixture_git -C "$gwl_wt" commit -q --amend -m W4
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland lands the branch with the file once the fixup is an ordinary commit" \
  '0 W4|W3|W2|W1|C1 W2' "$gwl_rc $(_gwl_log main) $(git -C "$gwl" show main:h)"

# A comparison that git cannot make is not taken for files that stay the same:
# this stand-in git fails at it, so gwtland undoes the fold and lands nothing
local gwl_no_diff="$sandbox/no-diff-tree"
mkdir "$gwl_no_diff"
print -r -- '#!/bin/sh
case " $* " in
  *" diff-tree "*) echo "stub: no diff-tree" >&2; exit 1 ;;
esac
exec "'"${commands[git]}"'" "$@"' > "$gwl_no_diff/git"
chmod +x "$gwl_no_diff/git"
_gwl_fixture
gwl_main="$(git -C "$gwl" rev-parse main)" gwl_tip="$(git -C "$gwl_wt" rev-parse HEAD)"
gwl_out="$(PATH="$gwl_no_diff:$PATH" _gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland fails when git cannot compare the files before and after the fold" 1 "$gwl_rc"
expect "gwtland passes on why git could not compare the files, and says the fold is undone" '1 1' \
  "$(print -r -- "$gwl_out" | grep -c '^stub: no diff-tree$') $(print -r -- "$gwl_out" | grep -c "^🔴 gwtland: git could not compare the files before and after folding wt's fixups .*, so the fold is undone and main is untouched\$")"
expect "gwtland keeps the start branch, the worktree and the branch as they were when git cannot compare the files" \
  "$gwl_main $gwl_tip dir branch" "$(git -C "$gwl" rev-parse main wt | paste -sd ' ') $(_gwl_kept)"

# The branch's own amend! and squash!: the one replaces its target's message, the
# other adds to it. Without a terminal no editor opens for the squash!
_gwl_message() {  # the whole message of main's newest commit, on one line
  git -C "$gwl" log -1 --format=%B main | sed '/^$/d' | paste -sd '|'
}
_gwl_fixture
print -r -- $'amend! W1\n\nW1 reworded\n\nnew body' > "$sandbox/amend"
_fixture_git -C "$gwl_wt" commit -q --allow-empty -F "$sandbox/amend"
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland replaces a commit's message with that of the branch's own amend!" \
  '0 W1 reworded|new body' "$gwl_rc $(_gwl_message)"
_gwl_squash_fixture() {  # a fresh fixture whose fixup! is a squash! with a body instead
  _gwl_fixture
  _fixture_git -C "$gwl_wt" commit -q --amend -m "squash! W1" -m "more on W1"
}
_gwl_squash_fixture
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland keeps both messages of a squash! without a terminal" \
  '0 W1|more on W1 W1|C1' "$gwl_rc $(_gwl_message) $(_gwl_log main)"

# With a terminal, the user's editor opens on the squash!'s message
_gwl_squash_fixture
printf '#!/bin/sh\necho "edited by hand" > "$1"\n' > "$sandbox/editor"
chmod +x "$sandbox/editor"
gwl_out="$(_gwl_run "export GIT_EDITOR=${(qq)sandbox}/editor"'
  zmodload zsh/zpty
  zpty land gwtland
  while zpty -r land; do :; done')"
expect "gwtland opens the editor for a squash! in a terminal" 'edited by hand' "$(_gwl_message)"

# The start branch is checked out nowhere: it is fast-forwarded with fetch,
# and the main worktree stays on its own branch
_gwl_fixture
_gwl_commit "$gwl" f C2
_fixture_git -C "$gwl" switch -q -c other main~1
gwl_out="$(_gwl_run 'gwtland; print -r -- "rc=$? pwd=$PWD"')"
expect "gwtland lands on a start branch no worktree has, from the main worktree" "rc=0 pwd=$gwl" \
  "$(print -r -- "$gwl_out" | tail -n 1)"
expect "gwtland fast-forwards a start branch no worktree has" \
  'W1|C2|C1' "$(_gwl_log main)"
expect "gwtland leaves the main worktree on its own branch" 'other C1' \
  "$(git -C "$gwl" symbolic-ref --short HEAD) $(_gwl_log other)"

# --dry-run checks and plans, and changes nothing
_gwl_fixture
_gwl_commit "$gwl_wt" a "fixup! C1"
_gwl_commit "$gwl_wt" b "fixup! C1"
gwl_main="$(git -C "$gwl" rev-parse main)" gwl_tip="$(git -C "$gwl_wt" rev-parse HEAD)"
gwl_out="$(_gwl_run 'gwtland --dry-run')"; gwl_rc=$?
expect "gwtland --dry-run counts the fixups it would fold and those it would keep" '0 1' \
  "$gwl_rc $(print -r -- "$gwl_out" | grep -c "^  fold 1 fixup into wt's own commits, unsigned, and keep 2 for gresign to fold\$")"
expect "gwtland --dry-run does not say it keeps a branch as it is when it would fold" 0 \
  "$(print -r -- "$gwl_out" | grep -c 'as it is')"
expect "gwtland --dry-run changes nothing when there are fixups to fold" "$gwl_main $gwl_tip dir branch" \
  "$(git -C "$gwl" rev-parse main wt | paste -sd ' ') $(_gwl_kept)"
# With no target of its own, the branch has none that the rebase can drop
_gwl_fixture
_fixture_git -C "$gwl_wt" reset -q --hard HEAD~1
_gwl_commit "$gwl_wt" a "fixup! C1"
_gwl_commit "$gwl" f C2
gwl_out="$(_gwl_run 'gwtland --dry-run')"
expect "gwtland --dry-run does not call its count an estimate when it would fold nothing" 1 \
  "$(print -r -- "$gwl_out" | grep -c "^  fold 0 fixups into wt's own commits, unsigned, and keep 1 for gresign to fold\$")"
_gwl_fixture
_gwl_commit "$gwl" f C2
gwl_main="$(git -C "$gwl" rev-parse main)" gwl_tip="$(git -C "$gwl_wt" rev-parse HEAD)"
gwl_out="$(_gwl_run 'gwtland --dry-run')"
expect "gwtland --dry-run plans the rebase, the fold and the merge" 3 \
  "$(print -r -- "$gwl_out" | grep -cE '^  (rebase wt \(2 commits\) onto main|fold 1 fixup into .* and keep 0 for|fast-forward main in .* with git merge --ff-only wt)')"
expect "gwtland --dry-run changes nothing" "$gwl_main $gwl_tip dir branch" \
  "$(git -C "$gwl" rev-parse main wt | paste -sd ' ') $(_gwl_kept)"

# Refusals leave everything as it was
print -r -- untracked > "$gwl_wt/new"
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland refuses a worktree with untracked files" 1 "$gwl_rc"
expect "gwtland says the worktree has uncommitted or untracked files, and lists them" 2 \
  "$(print -r -- "$gwl_out" | grep -cE 'has uncommitted or untracked files|^\?\? new$')"
_fixture_git -C "$gwl" config status.showUntrackedFiles no
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland refuses untracked files that status.showUntrackedFiles=no hides" 1 "$gwl_rc"
expect "gwtland lists untracked files that status.showUntrackedFiles=no hides" 1 \
  "$(print -r -- "$gwl_out" | grep -c '^?? new$')"
_fixture_git -C "$gwl" config --unset status.showUntrackedFiles
rm -f -- "$gwl_wt/new"

_fixture_git -C "$gwl_wt" branch -q --unset-upstream
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland refuses a branch with no upstream and no start branch given" 1 "$gwl_rc"
expect "gwtland says how to name the start branch" 1 \
  "$(print -r -- "$gwl_out" | grep -c 'wt has no upstream.*gwtland <start branch>.*git branch --set-upstream-to=<start branch>')"
gwl_out="$(_gwl_run 'gwtland nope')"; gwl_rc=$?
expect "gwtland refuses a start branch that does not exist" 1 "$gwl_rc"
gwl_out="$(_gwl_run 'gwtland wt')"; gwl_rc=$?
expect "gwtland refuses the worktree's own branch as the start branch" 1 "$gwl_rc"
gwl_out="$(_gwl_run 'gwtland main' "$gwl")"; gwl_rc=$?
expect "gwtland refuses to run in the main worktree" 1 "$gwl_rc"
expect "gwtland says it needs a linked worktree" 1 \
  "$(print -r -- "$gwl_out" | grep -c 'is the main worktree; run gwtland from inside a linked worktree')"
_fixture_git -C "$gwl" worktree lock "$gwl_wt"
gwl_out="$(_gwl_run 'gwtland main')"; gwl_rc=$?
expect "gwtland refuses a locked worktree" 1 "$gwl_rc"
_fixture_git -C "$gwl" worktree unlock "$gwl_wt"
# A newline in the worktree's path must not hide its lock
_fixture_git -C "$gwl" worktree move "$gwl_wt" "$gwl_wt"$'\nx'
_fixture_git -C "$gwl" worktree lock "$gwl_wt"$'\nx'
gwl_out="$(_gwl_run 'gwtland main' "$gwl_wt"$'\nx')"; gwl_rc=$?
expect "gwtland refuses a locked worktree with a newline in its path" 1 "$gwl_rc"
expect "gwtland says a worktree with a newline in its path is locked" 1 \
  "$(print -r -- "$gwl_out" | grep -c 'is locked, so it cannot be removed')"
_fixture_git -C "$gwl" worktree unlock "$gwl_wt"$'\nx'
_fixture_git -C "$gwl" worktree move "$gwl_wt"$'\nx' "$gwl_wt"
expect "gwtland's refusals change nothing" "$gwl_main $gwl_tip dir branch" \
  "$(git -C "$gwl" rev-parse main wt | paste -sd ' ') $(_gwl_kept)"

# The start branch given as an argument lands a branch with no upstream
gwl_out="$(_gwl_run 'gwtland main')"; gwl_rc=$?
expect "gwtland <start branch> lands a branch with no upstream" 0 "$gwl_rc"
expect "gwtland <start branch> fast-forwards that branch" 'W1|C2|C1' "$(_gwl_log main)"

# gwtland lands on the default branch, as origin/HEAD names it, only when that is
# given as the argument: when only the upstream names it, gwtland refuses and
# changes nothing. The checks above, in a repository without origin/HEAD, land on
# main with no argument.
_gwl_origin_head() {  # have origin/HEAD in $gwl name main, as in a clone
  _fixture_git -C "$gwl" update-ref refs/remotes/origin/main main
  _fixture_git -C "$gwl" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
}
_gwl_default_fixture() {  # a fresh fixture whose origin/HEAD names main
  _gwl_fixture
  _fixture_git clone -q --single-branch "$gwl" "$gwl/origin"
  _fixture_identity "$gwl/origin"
  _fixture_git -C "$gwl" remote add origin "$gwl/origin"
  _gwl_origin_head
}
_gwl_default_fixture
_gwl_commit "$gwl/origin" f C2
_fixture_git -C "$gwl" config commit.gpgsign true
_fixture_git -C "$gwl" config gpg.program false
gwl_out="$(_gwl_run 'gwtland -b; print -r -- "rc=$? pwd=$PWD"')"
expect "gwtland -b folds on freshly fetched main and switches without advancing local main or tracking it" \
  "rc=0 pwd=$gwl W1|C2|C1 C1 wt  branch" \
  "${gwl_out##*$'\n'} $(_gwl_log wt) $(_gwl_log main) $(git -C "$gwl" branch --show-current) $(git -C "$gwl" for-each-ref --format='%(upstream)' refs/heads/wt)$(_gwl_kept)"
expect "gwtland -b reminds the maintainer to sign" 1 "$(print -r -- "$gwl_out" | grep -c 'unsigned.*gresign')"

_gwl_commands() {  # the commands that the refusal in $gwl_out gives, one per line
  print -r -- "$gwl_out" | sed -n 's/^    //p'
}
_gwl_default_fixture
_fixture_git -C "$gwl/origin" branch wt
gwl_out="$(_gwl_run 'gwtland')"
gwl_out="$(PATH="$repo/omz/scripts:$PATH" _gwl_run "command $(_gwl_commands | head -n 1)")"; gwl_rc=$?
expect "the first suggestion works on PATH even when origin has wt and names where to continue" \
  "0 wt $gwl" "$gwl_rc $(git -C "$gwl" branch --show-current) ${gwl_out##*continue from }"

_gwl_complete() {
  GWL_COMPLETION="$repo/omz/completions/_gwtland" GWL_FLAG="$1" _gwl_run '
    source "$GWL_COMPLETION"
    words=(gwtland $GWL_FLAG "")
    _arguments() { print -rl -- "$@" }
    _gwtland'
}
_gwl_default_fixture
gwl_out="$(_gwl_complete)"
expect "completion offers both forms of -b and normally a start branch" 3 \
  "$(print -r -- "$gwl_out" | grep -cE '[)](-b|--branch)\[|:start branch:')"
expect "completion offers no start branch after either flag" 0 \
  "$({ _gwl_complete -b; _gwl_complete --branch; } | grep -c ':start branch:')"

_gwl_default_fixture
_gwl_commit "$gwl" f C2
gwl_main="$(git -C "$gwl" rev-parse main)" gwl_tip="$(git -C "$gwl_wt" rev-parse HEAD)"
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland refuses the default branch when only the upstream names it" 1 "$gwl_rc"
expect "gwtland names the default branch it refuses, and says that nothing changed" 1 \
  "$(print -r -- "$gwl_out" | grep -c '^🔴 gwtland: main, .* is the default branch, .*; nothing changed$')"
expect "gwtland gives a new branch first, and the default branch last" \
  'gwtland -b|gwtland -b <new branch>|gwtland main' "$(_gwl_commands | paste -sd '|')"
expect "gwtland gives the default branch only with its condition" 1 \
  "$(print -r -- "$gwl_out" | tail -n 2 | head -n 1 | grep -c '^  Only when the commits are meant to go straight onto main')"
expect "gwtland refuses the default branch on stderr" '' "$(_gwl_run 'gwtland 2>/dev/null')"
expect "gwtland --dry-run refuses the default branch with the same message" "$gwl_out"$'\nrc=1' \
  "$(_gwl_run 'gwtland --dry-run; print -r -- "rc=$?"')"
expect "gwtland changes nothing when it refuses the default branch" "$gwl_main $gwl_tip dir branch " \
  "$(git -C "$gwl" rev-parse main wt | paste -sd ' ') $(_gwl_kept) $(_gwl_paused)"
gwl_out="$(_gwl_run 'gwtland main')"; gwl_rc=$?
expect "gwtland <start branch> lands on the default branch when that is the one given" '0 W1|C2|C1  ' "$gwl_rc $(_gwl_log main) $(_gwl_kept)"

# Any other start branch is taken from the upstream, also one with a trunk name
_gwl_default_fixture
_fixture_git -C "$gwl" branch develop main
_fixture_git -C "$gwl_wt" branch -q --set-upstream-to=develop
gwl_main="$(git -C "$gwl" rev-parse main)"
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland lands on an upstream with a trunk name that is not the default branch" \
  "0 W1|C1 $gwl_main  " "$gwl_rc $(_gwl_log develop) $(git -C "$gwl" rev-parse main) $(_gwl_kept)"

# The commands the refusal gives are there to be run as printed, so these checks
# run them, with only the placeholder filled in.
_gwl_first_way() {
  gwl_out="$(_gwl_run 'gwtland')"
  _gwl_run "${"$(_gwl_commands | sed -n '2p')"//<new branch>/feat/x}"'; print -r -- "rc=$? pwd=$PWD"' | tail -n 1
}
local gwl_checked_out
for gwl_checked_out in main other; do
  _gwl_default_fixture
  if [[ $gwl_checked_out == other ]]; then
    _fixture_git -C "$gwl" switch -q -c other
    _gwl_commit "$gwl" o O1
  fi
  gwl_main="$(git -C "$gwl" rev-parse main)"
  gwl_out="$(_gwl_first_way)"
  expect "gwtland -b switches only from main (on $gwl_checked_out)" \
    "${gwl_checked_out/main/feat/x}" "$(git -C "$gwl" branch --show-current)"
  expect "gwtland's first way on from the default branch lands on a new branch, with $gwl_checked_out checked out in the main worktree" \
    "rc=0 pwd=$gwl W1|C1  " "$gwl_out $(_gwl_log feat/x) $(_gwl_kept)"
  expect "gwtland's first way on from the default branch leaves that where it was, with $gwl_checked_out checked out in the main worktree" \
    "$gwl_main" "$(git -C "$gwl" rev-parse main)"
done
expect "gwtland's first way on from the default branch leaves the branch that was checked out alone" \
  'O1|C1' "$(_gwl_log other)"

# Here other and main differ in f, so git would refuse to switch the main
# worktree from one to the other over the change to f
_gwl_default_fixture
_fixture_git -C "$gwl" switch -q -c other
_gwl_commit "$gwl" f O1
print -r -- mine >> "$gwl/f"
gwl_main="$(git -C "$gwl" rev-parse main)"
gwl_out="$(_gwl_first_way)"
expect "gwtland's first way on from the default branch lands on a new branch, with uncommitted changes in the main worktree" \
  "rc=0 pwd=$gwl W1|C1 $gwl_main  " "$gwl_out $(_gwl_log feat/x) $(git -C "$gwl" rev-parse main) $(_gwl_kept)"
expect "gwtland's first way on from the default branch leaves uncommitted changes in the main worktree as they were" \
  $'other M f C1\nO1\nmine' "$(git -C "$gwl" symbolic-ref --short HEAD)$(git -C "$gwl" status --porcelain --untracked-files=no) $(cat -- "$gwl/f")"

# A bare main repository has no files to check a branch out in. This one is a
# bare clone of a fixture, with a worktree of its own on wt.
_gwl_fixture
_fixture_git clone -q --bare "$gwl" "$gwl.git"
gwl="$gwl.git" gwl_wt="$gwl/.worktrees/wt"
_fixture_identity "$gwl"
_fixture_git -C "$gwl" config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
_gwl_origin_head
_fixture_git -C "$gwl" worktree add -q "$gwl_wt" wt
_fixture_git -C "$gwl_wt" branch -q --set-upstream-to=main
gwl_main="$(git -C "$gwl" rev-parse main)"
gwl_out="$(_gwl_first_way)"
expect "gwtland's first way on from the default branch lands on a new branch from a bare main repository" \
  "rc=0 pwd=$gwl W1|C1 $gwl_main  " "$gwl_out $(_gwl_log feat/x) $(git -C "$gwl" rev-parse main) $(_gwl_kept)"

_gwl_default_fixture
_gwl_commit "$gwl/origin" f C2
gwl_tip="$(git -C "$gwl" rev-parse wt)"
gwl_out="$(_gwl_run 'gwtland -b --dry-run topic')"; gwl_rc=$?
expect "gwtland -b --dry-run fetches, plans the rebase, fold, rename and switch but changes neither branch" \
  "0 4 C2|C1 C1 $gwl_tip dir branch main" \
  "$gwl_rc $(print -r -- "$gwl_out" | grep -cE 'rebase wt .*onto origin/main|fold 1 fixup|rename wt to topic|git switch --no-overwrite-ignore topic') $(_gwl_log origin/main) $(_gwl_log main) $(git -C "$gwl" rev-parse wt) $(_gwl_kept) $(git -C "$gwl" branch --show-current)"
print mine >> "$gwl/f"
gwl_out="$(_gwl_run 'gwtland -b -n')"
expect "gwtland -b -n plans to stay on a dirty checkout" 1 "$(print -r -- "$gwl_out" | grep -c 'not switch')"

local gwl_case
_gwl_refuses() {
  local before="$(git -C "$gwl" rev-parse main wt | paste -sd ' ')"
  gwl_out="$(_gwl_run "gwtland -b $1")"; gwl_rc=$?
  expect "gwtland -b refuses $2 before rebasing or removing anything, with advice" \
    "1 yes $before dir branch " \
    "$gwl_rc $([[ $gwl_out == *"$3"* ]] && print yes) $(git -C "$gwl" rev-parse main wt | paste -sd ' ') $(_gwl_kept) $(_gwl_paused)"
}
_gwl_default_fixture
_fixture_git -C "$gwl" branch local-topic
_fixture_git -C "$gwl/origin" branch remote-topic
_gwl_refuses main 'the default name' 'gwtland main'
_gwl_refuses local-topic 'a local name' 'another name'
_gwl_refuses remote-topic 'a name just fetched' 'another name'
_gwl_refuses bad..name 'an invalid name' 'another name'
_fixture_git -C "$gwl_wt" branch -q --set-upstream-to=local-topic
_gwl_refuses '' 'a different start branch' 'plain gwtland'
_fixture_git -C "$gwl_wt" branch --unset-upstream
_gwl_refuses '' 'no upstream' 'git branch --set-upstream-to=main'
_fixture_git -C "$gwl_wt" branch -q --set-upstream-to=main
_fixture_git -C "$gwl" remote set-url origin "$gwl/missing"
_gwl_refuses '' 'a failed fetch' 'does not appear to be a git repository'
_fixture_git -C "$gwl" remote set-url origin "$gwl/origin"
_fixture_git -C "$gwl" remote set-head origin -d
_gwl_refuses '' 'no origin/HEAD' 'git remote set-head origin'
_fixture_git -C "$gwl" remote remove origin
_gwl_refuses '' 'no origin' 'git remote add origin'

_gwl_default_fixture
_fixture_git -C "$gwl" branch feature/one
_fixture_git -C "$gwl/origin" branch project/one
for gwl_case in main/topic feature project project/one/topic; do
  _gwl_refuses "--dry-run $gwl_case" "a ref conflict at $gwl_case in the plan" 'another name'
  _gwl_refuses "$gwl_case" "a ref conflict at $gwl_case" 'another name'
done

_gwl_default_fixture
_fixture_git -C "$gwl_wt" bisect start --no-checkout
_gwl_refuses topic 'a bisect in the linked worktree' 'git bisect reset'

_gwl_lost_fixture
_fixture_git clone -q --single-branch "$gwl" "$gwl/origin"
_fixture_identity "$gwl/origin"
_gwl_commit "$gwl/origin" f C2
_fixture_git -C "$gwl" remote add origin "$gwl/origin"
_gwl_origin_head
_gwl_refuses topic 'a fold that changes files' 'then run gwtland -b topic again'
expect "gwtland -b undoes both the rebase onto C2 and the loss of h" 'C1 W2' \
  "$(cat "$gwl_wt/f") $(cat "$gwl_wt/h")"

_gwl_default_fixture
_gwl_commit "$gwl" b B2
print -r -- "B2 fixed" > "$gwl/b"
_fixture_git -C "$gwl" commit -qam "fixup! B2"
_fixture_git -C "$gwl_wt" reset -q --hard main
_gwl_commit "$gwl_wt" e E
_gwl_refuses topic 'inherited unpublished commits' 'fixup! B2'
GIT_SEQUENCE_EDITOR=: _fixture_git -C "$gwl" rebase --interactive --autosquash main~2
_fixture_git -C "$gwl/origin" pull -q --ff-only origin main
gwl_out="$(_gwl_run 'gwtland -b wt')"; gwl_rc=$?
expect "gwtland -b replays only E when main has folded and published B2" \
  '0 E|B2|C1 B2 fixed' "$gwl_rc $(_gwl_log wt) $(git -C "$gwl" show wt:b)"

_gwl_default_fixture
_gwl_commit "$gwl" b B2
_fixture_git -C "$gwl_wt" reset -q --hard main
_gwl_commit "$gwl_wt" e E
_fixture_git -C "$gwl" reset -q --hard main~1
gwl_out="$(_gwl_run 'gwtland -b --dry-run')"; gwl_rc=$?
expect "gwtland -b plans to replay E even though main only lost B2" '0 1' \
  "$gwl_rc $(print -r -- "$gwl_out" | grep -c '^  rebase wt (1 commit) onto origin/main')"
gwl_out="$(_gwl_run 'gwtland -b')"; gwl_rc=$?
expect "gwtland -b does not bring back the dropped B2" '0 E|C1' "$gwl_rc $(_gwl_log wt)"

_gwl_default_fixture
_fixture_git -C "$gwl_wt" reset -q --hard HEAD~1
_fixture_git -C "$gwl_wt" branch -q --set-upstream-to=origin/main
gwl_out="$(_gwl_run 'gwtland')"
expect "plain gwtland suggests -b for origin/main too" 'gwtland -b' "$(_gwl_commands | head -n 1)"
print C2 >> "$gwl/origin/f"
_fixture_git -C "$gwl/origin" add f
_gwl_commit "$gwl/origin" w C2
gwl_out="$(_gwl_run 'gwtland -b feature/topic')"; gwl_rc=$?
expect "gwtland -b keeps a conflict in place and names the command to retry" '1 yes dir branch 1' \
  "$gwl_rc $(_gwl_paused) $(_gwl_kept) $(print -r -- "$gwl_out" | grep -c 'rebase --continue.*gwtland -b feature/topic')"
print resolved > "$gwl_wt/w"
_fixture_git -C "$gwl_wt" add w
GIT_EDITOR=: _fixture_git -C "$gwl_wt" rebase --continue
_gwl_commit "$gwl/origin" f C3
gwl_out="$(_gwl_run 'gwtland -b feature/topic')"; gwl_rc=$?
expect "gwtland -b retries from the later remote base without replaying C2, and clears the remote upstream" \
  '0 W1|C3|C2|C1 C1 resolved ' \
  "$gwl_rc $(_gwl_log feature/topic) $(_gwl_log main) $(cat "$gwl/w") $(git -C "$gwl" for-each-ref --format='%(upstream)' refs/heads/feature/topic)"

for gwl_case in dirty bisect untracked ignored other; do
  _gwl_default_fixture
  case $gwl_case in
    dirty) print mine >> "$gwl/f" ;;
    bisect) _fixture_git -C "$gwl" bisect start --no-checkout ;;
    untracked) print mine > "$gwl/w" ;;
    ignored)
      print /w >> "$gwl/.git/info/exclude"
      print mine > "$gwl/w"
      ;;
    other) _fixture_git -C "$gwl" switch -qc other ;;
  esac
  gwl_main="$(git -C "$gwl" symbolic-ref HEAD)"
  gwl_out="$(_gwl_run 'gwtland --branch topic')"; gwl_rc=$?
  expect "gwtland -b succeeds but leaves the main worktree alone and gives the switch command ($gwl_case)" \
    "0 $gwl_main 1 W1|C1" "$gwl_rc $(git -C "$gwl" symbolic-ref HEAD) $(print -r -- "$gwl_out" | grep -c 'git switch --no-overwrite-ignore topic') $(_gwl_log topic)"
  if [[ $gwl_case == ignored ]]; then
    expect "gwtland -b preserves an ignored file in the way" mine "$(cat "$gwl/w")"
  fi
done

# A rebase that conflicts stops, and is left in progress for the caller
_gwl_fixture
_gwl_commit "$gwl" w C2
gwl_main="$(git -C "$gwl" rev-parse main)"
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland fails when the rebase conflicts" 1 "$gwl_rc"
expect "gwtland says how to finish or abort a conflicting rebase" 1 \
  "$(print -r -- "$gwl_out" | grep -c 'stopped on a conflict.*GIT_EDITOR=true git -c commit.gpgsign=false rebase --continue.*then run gwtland again.*git rebase --abort')"
expect "gwtland leaves the conflicting rebase in progress" yes "$(_gwl_paused)"
expect "gwtland keeps the worktree and the start branch when the rebase conflicts" "$gwl_main dir branch" \
  "$(git -C "$gwl" rev-parse main) $(_gwl_kept)"
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland refuses while a rebase is in progress" 1 "$gwl_rc"
expect "gwtland says a rebase is in progress" 1 "$(print -r -- "$gwl_out" | grep -c 'gwtland: a rebase is in progress')"
_fixture_git -C "$gwl_wt" rebase --abort

# A fixup! that conflicts with its target stops the rebase in the same way, with
# the start branch where it was; once it is finished, gwtland lands the branch
_gwl_fixture
_fixture_git -C "$gwl_wt" reset -q --hard HEAD~1
_gwl_commit "$gwl_wt" w W2
_gwl_commit "$gwl_wt" w "fixup! W1"
gwl_main="$(git -C "$gwl" rev-parse main)"
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland fails when the branch's own fixup! conflicts" 1 "$gwl_rc"
expect "gwtland says that a fixup may have stopped the rebase, and how to finish or abort it" 1 \
  "$(print -r -- "$gwl_out" | grep -c '^🔴 gwtland: .*stopped.*fixup.*GIT_EDITOR=true git -c commit.gpgsign=false rebase --continue.*then run gwtland again.*git rebase --abort')"
expect "gwtland leaves the rebase in progress and the start branch alone when a fixup! conflicts" \
  "yes $gwl_main dir branch" "$(_gwl_paused) $(git -C "$gwl" rev-parse main) $(_gwl_kept)"
gwl_out="$(_gwl_run 'gwtland')"
expect "gwtland says that a fixup may have paused the rebase in progress" 1 \
  "$(print -r -- "$gwl_out" | grep -c '^🔴 gwtland: a rebase is in progress.*fixup')"
# The fixup!'s line now comes before W2's, so W2 conflicts after it
local gwl_resolved
for gwl_resolved in $'W1\nfixup! W1' $'W1\nfixup! W1\nW2'; do
  print -r -- "$gwl_resolved" > "$gwl_wt/w"
  _fixture_git -C "$gwl_wt" add w
  GIT_EDITOR=true _fixture_git -C "$gwl_wt" rebase --continue
done
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland lands the branch once the fixup!'s conflicts are resolved" \
  "0 W2|W1|C1 $gwl_resolved  " "$gwl_rc $(_gwl_log main) $(git -C "$gwl" show main:w) $(_gwl_kept)"

# A fixup! that undoes all of its target stops the rebase with no conflict
_gwl_fixture
_fixture_git -C "$gwl_wt" reset -q --hard HEAD~1
_fixture_git -C "$gwl_wt" rm -q w
_fixture_git -C "$gwl_wt" commit -qm "fixup! W1"
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland stops at a fixup! that undoes its target, without calling it a conflict" '1 yes 1 0' \
  "$gwl_rc $(_gwl_paused) $(print -r -- "$gwl_out" | grep -c '^🔴 gwtland: .*stopped.*undoes') $(print -r -- "$gwl_out" | grep -c '^🔴.*stopped on a conflict')"
GIT_EDITOR=true _fixture_git -C "$gwl_wt" rebase --continue
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland lands the branch once a fixup! that undoes its target is continued" \
  '0 W1|C1 f' "$gwl_rc $(_gwl_log main) $(git -C "$gwl" ls-tree --name-only main)"

# When git refuses the fold, as for a pre-rebase hook, its reason is passed on
_gwl_fixture
printf '#!/bin/sh\necho "the hook refuses" >&2\nexit 1\n' > "$gwl/.git/hooks/pre-rebase"
chmod +x "$gwl/.git/hooks/pre-rebase"
gwl_main="$(git -C "$gwl" rev-parse main)"
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland passes on why git refuses to fold, and lands nothing" "1 1 $gwl_main dir branch" \
  "$gwl_rc $(print -r -- "$gwl_out" | grep -c '^the hook refuses$') $(git -C "$gwl" rev-parse main) $(_gwl_kept)"

# A cherry-pick of several commits paused after a conflict resolved with git
# commit has no CHERRY_PICK_HEAD, but still has commits to apply. The picks
# come from a side branch, so main stays put and no rebase is needed.
_gwl_fixture
_fixture_git -C "$gwl" switch -q -c side
_gwl_commit "$gwl" w X1
_gwl_commit "$gwl" x X2
_fixture_git -C "$gwl" switch -q main
_fixture_git -C "$gwl_wt" cherry-pick side~1 side
print -r -- resolved > "$gwl_wt/w"
_fixture_git -C "$gwl_wt" add w
_fixture_git -C "$gwl_wt" commit -q --no-edit
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland refuses while a cherry-pick sequence is paused" 1 "$gwl_rc"
expect "gwtland says a cherry-pick sequence is paused" 1 \
  "$(print -r -- "$gwl_out" | grep -c 'gwtland: a cherry-pick or revert of several commits is paused')"
_fixture_git -C "$gwl_wt" cherry-pick --abort

# A fast-forward that would overwrite files in the start branch's worktree
# stops, keeping the worktree; once they are gone, gwtland finishes
_gwl_fixture
print -r -- mine > "$gwl/w"
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland fails when the fast-forward would overwrite files" 1 "$gwl_rc"
expect "gwtland says the fast-forward failed and the worktree is kept" 1 \
  "$(print -r -- "$gwl_out" | grep -c "could not fast-forward main in $gwl .*the worktree is kept")"
expect "gwtland keeps the worktree, its branch and the files in the way" 'dir branch mine' \
  "$(_gwl_kept) $(cat -- "$gwl/w")"
rm -f -- "$gwl/w"
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland lands once the files in the way are gone" "0  " "$gwl_rc $(_gwl_kept)"

_gwl_fixture
# PWD changes on purpose: gwtland cds the caller's shell out of the worktree
expect "gwtland leaves no globals behind" '' \
  "$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$gwl_wt" _leak_diff 'gwtland' | grep -vx PWD)"
expect "gwtland landed the branch in the leak check" ' ' "$(_gwl_kept)"

# Usage
gwl_out="$(TESTCWD="$scratch" _isolated 'gwtland -n --help' 2>&1)"; gwl_rc=$?
expect "gwtland --help succeeds in any position, even outside a repository" \
  '0 1' "$gwl_rc $(print -r -- "$gwl_out" | grep -c '^Usage: gwtland ')"
gwl_out="$(TESTCWD="$scratch" _isolated 'gwtland' 2>&1)"; gwl_rc=$?
expect "gwtland refuses outside a repository" 1 "$gwl_rc"
gwl_out="$(TESTCWD="$scratch" _isolated 'gwtland --bogus' 2>&1)"; gwl_rc=$?
expect "gwtland refuses an unknown option" 1 "$(print -r -- "$gwl_out" | grep -c 'gwtland: unknown option: --bogus')"
