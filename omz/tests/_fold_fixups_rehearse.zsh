# _fold_fixups_rehearse: run a command in a throwaway clone of this repo, for
# a dry run that folds for real. The checks run in the feature branch of
# _fixture_feature_branch, or in a linked worktree of it, with TMPDIR in
# $ffh_tmp, which must be empty again after each.
local ffh_tmp="$sandbox/tmp" ffh_out ffh_head
mkdir "$ffh_tmp"
_fixture_feature_branch "$sandbox"
ffh_head="$(git -C "$sandbox/w" rev-parse HEAD)"
_ffh_run() {  # _ffh_run <dir> <snippet> [arg]...: run a snippet there with no ambient git config
  TMPDIR="$ffh_tmp" GIT_CONFIG_GLOBAL="${ffh_config:-/dev/null}" GIT_CONFIG_SYSTEM=/dev/null \
    TESTCWD="$1" _isolated "$2" "${@:3}"
}

# The command runs in a clone of its own, detached at HEAD, with the user's
# identity and its own TMPDIR, and its status is returned
ffh_out="$(_ffh_run "$sandbox/w" '
  _fold_fixups_rehearse zsh -fc '"'"'
    print -r -- "$(git rev-parse HEAD) $(git symbolic-ref -q HEAD || print detached)"
    print -r -- "$(git var GIT_COMMITTER_IDENT | cut -d">" -f1)>"
    [[ $PWD != "$1" && $(git rev-parse --show-toplevel) == $PWD ]] && print own clone
    [[ $TMPDIR == "$2"/?* && $PWD == $TMPDIR/* ]] && print own TMPDIR
    exit 3'"'"' zsh "$PWD" "$TMPDIR"
  print -r -- "rc=$?"' 2>&1)"
expect "_fold_fixups_rehearse runs the command in a clone of its own, detached at HEAD, as the user, and returns its status" \
  "$ffh_head detached|t <t@t>|own clone|own TMPDIR|rc=3" "${ffh_out//$'\n'/|}"
expect "_fold_fixups_rehearse leaves no clone behind" '' "$(ls -A -- "$ffh_tmp")"

# Whatever the command does in the clone, here no file of either worktree or of
# the repo changes, a stash and staged, unstaged and untracked changes
# included, and the clone goes away. The command commits, moves a branch,
# rewrites and leaves a rebase in progress, and it runs a second time with the
# variables that git sets for a hook, which must not send it to the user's repo.
_ffh_state() {  # every file of both worktrees and of the repo, by checksum
  find "$sandbox/w" "$sandbox/linked" -type f -exec cksum {} + | sort | cksum
}
local ffh_state ffh_meddle='
  git commit -q --allow-empty -m meddled &&
    git branch -f main HEAD && git branch -f feat HEAD &&
    git stash clear && git tag meddled &&
    print meddled > f && git add f && git reset -q --hard HEAD~1 &&
    GIT_SEQUENCE_EDITOR="sed -i 1s/^pick/edit/" git rebase -q -i HEAD~1 >/dev/null 2>&1 &&
    [[ -d $(git rev-parse --git-path rebase-merge) ]] && print meddled'
_fixture_git -C "$sandbox/w" checkout -q -b other
_fixture_git -C "$sandbox/w" worktree add "$sandbox/linked" feat
print stashed >> "$sandbox/linked/f"
_fixture_git -C "$sandbox/linked" stash
print staged >> "$sandbox/linked/f"
_fixture_git -C "$sandbox/linked" add f
print unstaged >> "$sandbox/linked/f"
print untracked > "$sandbox/linked/new.txt"
ffh_state="$(_ffh_state)"
ffh_out="$(_ffh_run "$sandbox/linked" '
  _fold_fixups_rehearse zsh -fc "$1"
  export GIT_DIR="$(git rev-parse --absolute-git-dir)" GIT_WORK_TREE="$PWD"
  export GIT_INDEX_FILE="$GIT_DIR/index"
  _fold_fixups_rehearse zsh -fc "$1"' "$ffh_meddle" 2>&1)"
expect "_fold_fixups_rehearse runs the command in a linked worktree, also with GIT_DIR set" \
  'meddled|meddled' "${ffh_out//$'\n'/|}"
expect "_fold_fixups_rehearse leaves refs, stash, index and files as they are" \
  "$ffh_state" "$(_ffh_state)"
expect "_fold_fixups_rehearse leaves no clone behind after a command that rewrites" '' "$(ls -A -- "$ffh_tmp")"
_fixture_git -C "$sandbox/w" worktree remove --force "$sandbox/linked"

# No hook runs, whatever the user's own Git config says: git 2.54 can also
# take a hook's command from there
local ffh_hook
mkdir "$sandbox/hooks"
for ffh_hook in pre-rebase post-checkout pre-commit prepare-commit-msg commit-msg post-commit post-rewrite; do
  print -r -- '#!/bin/sh
echo "${0##*/}" >> "'"$sandbox/ran"'"' > "$sandbox/hooks/$ffh_hook"
  chmod +x "$sandbox/hooks/$ffh_hook"
done
cat > "$sandbox/user.gitconfig" <<CONFIG
[core]
  hooksPath = $sandbox/hooks
[hook "from config"]
  event = pre-rebase
  event = post-checkout
  event = pre-commit
  event = post-commit
  event = post-rewrite
  command = echo config >> "$sandbox/ran"
CONFIG
ffh_out="$(ffh_config="$sandbox/user.gitconfig" _ffh_run "$sandbox/w" '_fold_fixups_rehearse zsh -fc "$1"' \
  "$ffh_meddle" 2>&1)"
expect "_fold_fixups_rehearse runs the command with no hooks" 'meddled|' \
  "$ffh_out|$(cat -- "$sandbox/ran" 2>/dev/null)"

# Interrupted, it still removes the clone. The command signals its whole
# process group, as a terminal or a timeout does, and setsid keeps that group
# to this run.
local ffh_try
(
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TMPDIR="$ffh_tmp"
  cd -- "$sandbox/w" && setsid --wait zsh -f -c '
    fpath=($1 $fpath); autoload -Uz -- "$1"/*(:t)
    _fold_fixups_rehearse zsh -fc "ls -A -- \"$2\" > \"$3\"; kill -s TERM 0; sleep 5"' \
    zsh "$functions_dir" "$ffh_tmp" "$sandbox/during"
) >>"$setup_log" 2>&1
# The shell may be gone before its subshell has removed the clone
for ffh_try in {1..50}; do
  [[ -z "$(ls -A -- "$ffh_tmp")" ]] && break
  sleep 0.1
done
expect "_fold_fixups_rehearse has a temporary directory of its own while the command runs" 1 \
  "$(wc -l < "$sandbox/during")"
expect "_fold_fixups_rehearse leaves nothing behind when the command is interrupted" '' \
  "$(ls -A -- "$ffh_tmp")"

# With no commit to clone, it fails before the command runs
_fixture_git init -q "$sandbox/empty"
expect "_fold_fixups_rehearse returns 1 and runs nothing in a repo with no commits" 'rc=1' \
  "$(_ffh_run "$sandbox/empty" '_fold_fixups_rehearse print ran; print -r -- "rc=$?"' 2>/dev/null)"

expect "_fold_fixups_rehearse leaves no globals behind" '' \
  "$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$sandbox/w" \
     _leak_diff '_fold_fixups_rehearse true')"
