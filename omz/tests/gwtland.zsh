# gwtland: land a linked worktree's branch for real. _gwl_fixture builds a
# main checkout m on main (C1) and a worktree m/.worktrees/wt on branch wt,
# created with --track main as the worktree hooks do, holding W1 and a fixup!
# of it. The repo config turns on the settings gwtland must override: an
# autosquash would fold the fixup!, updateRefs would move other branches, and
# verifySignatures would refuse the unsigned commits.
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
  _fixture_git -C "$gwl" config rebase.autoSquash true
  _fixture_git -C "$gwl" config rebase.updateRefs true
  _fixture_git -C "$gwl" config merge.verifySignatures true
  _gwl_commit "$gwl" f C1
  _fixture_git -C "$gwl" worktree add -q -b wt --track "$gwl_wt" main
  _gwl_commit "$gwl_wt" w W1
  _gwl_commit "$gwl_wt" w "fixup! W1"
}
_gwl_run() {  # _gwl_run <snippet> [dir]: run in the worktree with no ambient git config; combined output
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="${2:-$gwl_wt}" _isolated "$1" 2>&1
}
_gwl_log() {  # _gwl_log <rev>: its subjects, newest first
  git -C "$gwl" log --format=%s "$1" | paste -sd '|'
}
_gwl_kept() {  # whether the worktree and its branch are still there
  print -r -- "$([[ -d $gwl_wt ]] && print dir) $(git -C "$gwl" rev-parse --verify --quiet refs/heads/wt >/dev/null && print branch)"
}

# The start branch is checked out in the main worktree and has moved on: the
# branch is rebased onto it and main is fast-forwarded there
_gwl_fixture
_gwl_commit "$gwl" f C2
gwl_out="$(_gwl_run 'gwtland; print -r -- "rc=$? pwd=$PWD"')"
expect "gwtland succeeds and leaves the shell in the start branch's worktree" "rc=0 pwd=$gwl" \
  "$(print -r -- "$gwl_out" | tail -n 1)"
expect "gwtland rebases onto the start branch and fast-forwards it, keeping the fixup!" \
  'fixup! W1|W1|C2|C1' "$(_gwl_log main)"
expect "gwtland updates the files of the worktree the start branch is checked out in" \
  $'W1\nfixup! W1' "$(<"$gwl/w")"
expect "gwtland removes the worktree and deletes its branch" ' ' "$(_gwl_kept)"
expect "gwtland leaves only the main worktree" 1 "$(git -C "$gwl" worktree list | grep -c .)"
expect "gwtland says the landed commits need gresign" 1 \
  "$(print -r -- "$gwl_out" | grep -c '^⚠️ main has 2 new unsigned commits: the maintainer must run gresign before pushing it')"

# A branch already on the start branch's tip is landed as it is
_gwl_fixture
gwl_tip="$(git -C "$gwl_wt" rev-parse HEAD)"
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland lands a branch already on the start branch's tip" 0 "$gwl_rc"
expect "gwtland does not rewrite a branch already on the start branch's tip" \
  "$gwl_tip" "$(git -C "$gwl" rev-parse main)"

# The start branch is checked out nowhere: it is fast-forwarded with fetch,
# and the main worktree stays on its own branch
_gwl_fixture
_gwl_commit "$gwl" f C2
_fixture_git -C "$gwl" switch -q -c other main~1
gwl_out="$(_gwl_run 'gwtland; print -r -- "rc=$? pwd=$PWD"')"
expect "gwtland lands on a start branch no worktree has, from the main worktree" "rc=0 pwd=$gwl" \
  "$(print -r -- "$gwl_out" | tail -n 1)"
expect "gwtland fast-forwards a start branch no worktree has" \
  'fixup! W1|W1|C2|C1' "$(_gwl_log main)"
expect "gwtland leaves the main worktree on its own branch" 'other C1' \
  "$(git -C "$gwl" symbolic-ref --short HEAD) $(_gwl_log other)"
expect "gwtland removes the worktree and branch after a fetch fast-forward" ' ' "$(_gwl_kept)"

# --dry-run checks and plans, and changes nothing
_gwl_fixture
_gwl_commit "$gwl" f C2
gwl_main="$(git -C "$gwl" rev-parse main)" gwl_tip="$(git -C "$gwl_wt" rev-parse HEAD)"
gwl_out="$(_gwl_run 'gwtland --dry-run')"; gwl_rc=$?
expect "gwtland --dry-run succeeds" 0 "$gwl_rc"
expect "gwtland --dry-run plans the rebase and the merge" 2 \
  "$(print -r -- "$gwl_out" | grep -cE '^  (rebase wt \(2 commits\) onto main|fast-forward main in .* with git merge --ff-only wt)')"
expect "gwtland --dry-run changes nothing" "$gwl_main $gwl_tip dir branch" \
  "$(git -C "$gwl" rev-parse main wt | paste -sd ' ') $(_gwl_kept)"

# Refusals leave everything as it was
print -r -- untracked > "$gwl_wt/new"
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland refuses a worktree with untracked files" 1 "$gwl_rc"
expect "gwtland says the worktree has uncommitted or untracked files, and lists them" 2 \
  "$(print -r -- "$gwl_out" | grep -cE 'has uncommitted or untracked files|^\?\? new$')"
expect "gwtland leaves a dirty worktree untouched" "$gwl_main $gwl_tip dir branch untracked" \
  "$(git -C "$gwl" rev-parse main wt | paste -sd ' ') $(_gwl_kept) $(<"$gwl_wt/new")"
_fixture_git -C "$gwl" config status.showUntrackedFiles no
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland refuses untracked files that status.showUntrackedFiles=no hides" 1 "$gwl_rc"
expect "gwtland lists untracked files that status.showUntrackedFiles=no hides" 1 \
  "$(print -r -- "$gwl_out" | grep -c '^?? new$')"
expect "gwtland leaves a worktree with hidden untracked files untouched" "$gwl_main $gwl_tip dir branch" \
  "$(git -C "$gwl" rev-parse main wt | paste -sd ' ') $(_gwl_kept)"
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
expect "gwtland <start branch> fast-forwards that branch" 'fixup! W1|W1|C2|C1' "$(_gwl_log main)"

# A rebase that conflicts stops, and is left in progress for the caller
_gwl_fixture
_gwl_commit "$gwl" w C2
gwl_main="$(git -C "$gwl" rev-parse main)"
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland fails when the rebase conflicts" 1 "$gwl_rc"
expect "gwtland says how to finish or abort a conflicting rebase" 1 \
  "$(print -r -- "$gwl_out" | grep -c 'stopped on a conflict.*GIT_EDITOR=true git -c commit.gpgsign=false rebase --continue.*then run gwtland again.*git rebase --abort')"
expect "gwtland leaves the conflicting rebase in progress" yes \
  "$([[ -d $(git -C "$gwl_wt" rev-parse --path-format=absolute --git-path rebase-merge) ]] && print yes)"
expect "gwtland keeps the worktree and the start branch when the rebase conflicts" "$gwl_main dir branch" \
  "$(git -C "$gwl" rev-parse main) $(_gwl_kept)"
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland refuses while a rebase is in progress" 1 "$gwl_rc"
expect "gwtland says a rebase is in progress" 1 "$(print -r -- "$gwl_out" | grep -c 'gwtland: a rebase is in progress')"
_fixture_git -C "$gwl_wt" rebase --abort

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
gwl_main="$(git -C "$gwl" rev-parse main)" gwl_tip="$(git -C "$gwl_wt" rev-parse HEAD)"
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland refuses while a cherry-pick sequence is paused" 1 "$gwl_rc"
expect "gwtland says a cherry-pick sequence is paused" 1 \
  "$(print -r -- "$gwl_out" | grep -c 'gwtland: a cherry-pick or revert of several commits is paused')"
expect "gwtland leaves a paused cherry-pick sequence untouched" "$gwl_main $gwl_tip dir branch" \
  "$(git -C "$gwl" rev-parse main wt | paste -sd ' ') $(_gwl_kept)"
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
  "$(_gwl_kept) $(<"$gwl/w")"
rm -f -- "$gwl/w"
gwl_out="$(_gwl_run 'gwtland')"; gwl_rc=$?
expect "gwtland lands once the files in the way are gone" "0  " "$gwl_rc $(_gwl_kept)"

_gwl_fixture
# PWD changes on purpose: gwtland cds the caller's shell out of the worktree
expect "gwtland leaves no globals behind" '' \
  "$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$gwl_wt" _leak_diff 'gwtland' | grep -vx PWD)"
expect "gwtland landed the branch in the leak check" ' ' "$(_gwl_kept)"

# Usage
gwl_out="$(TERM=dumb TESTCWD="$scratch" _isolated 'gwtland -n --help' 2>&1)"; gwl_rc=$?
expect "gwtland --help succeeds in any position, even outside a repository" \
  '0 1' "$gwl_rc $(print -r -- "$gwl_out" | grep -c '^Usage: gwtland ')"
gwl_out="$(TESTCWD="$scratch" _isolated 'gwtland' 2>&1)"; gwl_rc=$?
expect "gwtland refuses outside a repository" 1 "$gwl_rc"
gwl_out="$(TESTCWD="$scratch" _isolated 'gwtland --bogus' 2>&1)"; gwl_rc=$?
expect "gwtland refuses an unknown option" 1 "$(print -r -- "$gwl_out" | grep -c 'gwtland: unknown option: --bogus')"
