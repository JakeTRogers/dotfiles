#!/usr/bin/env bash
# Check when the shared post-checkout hook sets a new worktree's Start branch as
# its branch's upstream, and what it says:
#
#   git/post_checkout_test.sh
#
# Every check creates worktrees, clones or checkouts in throwaway repos whose
# core.hooksPath holds a copy of the hook in this Checkout, with real git
# commands, or runs the hook as Copilot CLI does. Needs git, and zsh to run
# gwtland.

set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=bin/test_harness.sh
source "${here%/*}/bin/test_harness.sh"

# A copy of the hook, as the git Configure step makes, and the Shared Git
# config's setting that gives worktrees relative links
hooks="${work}/hooks"
hook="${hooks}/post-checkout"
mkdir "${hooks}"
cp "${here}/git-template/hooks/post-checkout" "${hooks}/"
git config --global core.hooksPath "${hooks}"
git config --global worktree.useRelativePaths true

# Stand-ins for what the hook must never run: pre-commit, first on PATH, and
# each repository's own post-checkout hook. Both record that they ran in
# ${ran}.
ran="${work}/ran"
mkdir "${work}/bin"
printf '#!/bin/sh\necho "pre-commit $*" >> "%s"\n' "${ran}" > "${work}/bin/pre-commit"
printf '#!/bin/sh\necho "the repository'"'"'s own hook" >> "%s"\n' "${ran}" > "${work}/own-hook"
chmod +x "${work}/bin/pre-commit" "${work}/own-hook"
export PATH="${work}/bin:${PATH}"

# unhooked GIT_ARG... runs git without the hook, to build what a check starts from
unhooked() { git -c core.hooksPath=/dev/null "$@"; }

# new_repo makes ${repo}, a main worktree on feat, whose one commit main and
# other are at too. Each call starts in a directory of its own, so the
# worktrees go next to the repo in it.
repos=0
new_repo() {
  repos=$((repos + 1))
  repo="${work}/${repos}/repo"
  unhooked init -q "$@" "${repo}"
  cp "${work}/own-hook" "${repo}/.git/hooks/post-checkout"
  echo first > "${repo}/file"
  echo 'repos: []' > "${repo}/.pre-commit-config.yaml"
  unhooked -C "${repo}" add file .pre-commit-config.yaml
  unhooked -C "${repo}" commit -q -m first
  unhooked -C "${repo}" branch other
  unhooked -C "${repo}" switch -q -c feat
}

# run DIR COMMAND... runs COMMAND in DIR. Its stdout goes to ${work}/out, its
# stderr to ${work}/err and its exit status to ${status}.
run() {
  local dir="${1}"
  shift
  status=0
  (cd "${dir}" && "$@") > "${work}/out" 2> "${work}/err" || status=$?
}

# upstream BRANCH prints the upstream of BRANCH in ${repo}, as gwtland reads it
upstream() { git -C "${repo}" for-each-ref --format='%(upstream)' "refs/heads/${1}"; }

# check_upstream NAME BRANCH UPSTREAM LINE passes when the last run exited 0,
# left BRANCH with UPSTREAM, which is empty for none, printed nothing on stdout,
# and printed exactly LINE on stderr, or nothing when it is empty
check_upstream() {
  local name="${1}" branch="${2}" expected="${3}" line="${4}" actual
  actual="$(upstream "${branch}")"
  if [ "${status}" -ne 0 ]; then
    fail "${name}: exit status ${status}: $(cat "${work}/out" "${work}/err")"
  elif [ "${actual}" != "${expected}" ]; then
    fail "${name}: the upstream of ${branch} is '${actual}', not '${expected}'"
  elif [ -s "${work}/out" ] || [ "$(cat "${work}/err")" != "${line}" ]; then
    fail "${name}: printed $(cat "${work}/out" "${work}/err")"
  else
    pass "${name}"
  fi
}

# said NEW START prints the line the hook prints when it sets START as the
# upstream of NEW
said() {
  echo "🔵 ${1} now tracks ${2}, which it started from, so that gwtland can land it there. To undo: git branch --unset-upstream ${1}"
}

###
# git worktree add: the Start branch is the branch of the checkout it runs from
###
new_repo
run "${repo}" git worktree add -q -b w ../w
check_upstream 'a new worktree tracks the branch of the main worktree it was added from' w refs/heads/feat "$(said w feat)"

# From a linked worktree whose branch has moved on from feat
new_repo
unhooked -C "${repo}" worktree add -q -b wt-a ../wt-a
unhooked -C "${repo}/../wt-a" commit -q --allow-empty -m on-wt-a
run "${repo}/../wt-a" git worktree add -q -b w ../w
check_upstream 'a new worktree tracks the branch of the linked worktree it was added from' w refs/heads/wt-a "$(said w wt-a)"

# Named as the start point, as git worktree add records it in the branch's reflog
new_repo
run "${repo}" git worktree add -q -b w ../w feat
check_upstream 'a new worktree whose branch starts at the branch it was added from, by name, tracks it' w refs/heads/feat "$(said w feat)"

new_repo --object-format=sha256
run "${repo}" git worktree add -q -b w ../w
check_upstream 'a new worktree in a SHA-256 repository tracks the branch it was added from' w refs/heads/feat "$(said w feat)"

###
# Copilot CLI: it adds the worktree and runs the hook itself
###
# copilot_worktree NAME adds the worktree ../NAME to ${repo} on a new branch
# NAME at its HEAD, the way Copilot CLI does, which leaves git no checkout to
# run the hook for
copilot_worktree() {
  git -C "${repo}" update-ref -m copilot-worktree-reservation-test "refs/heads/${1}" HEAD
  git -C "${repo}" worktree add -q --no-checkout "../${1}" "${1}"
  git -C "${repo}/../${1}" reset -q --hard
}

# as_copilot START WORKTREE runs the hook as Copilot CLI does: in WORKTREE, for
# its HEAD, from a process whose working directory is START. The subshell execs
# the hook, so its parent is the sh in START.
as_copilot() {
  local tip
  tip="$(git -C "${2}" rev-parse HEAD)"
  # shellcheck disable=SC2016  # sh expands them
  run "${1}" env PATH="${path_first:+${path_first}:}${PATH}" \
    sh -c '(cd "$1" && exec "$2" "$3" "$4" 1); exit $?' sh "${2}" "${hook}" "${tip//?/0}" "${tip}"
}

new_repo
copilot_worktree w
as_copilot "${repo}" "${repo}/../w"
check_upstream 'a worktree that Copilot CLI adds tracks the branch of the checkout it was added from' w refs/heads/feat "$(said w feat)"

# With git's variables set for the new worktree, which the hook must not take
# for the start checkout's
new_repo
copilot_worktree w
w_git_dir="$(git -C "${repo}/../w" rev-parse --absolute-git-dir)"
GIT_DIR="${w_git_dir}" GIT_WORK_TREE="$(cd "${repo}/../w" && pwd)" GIT_INDEX_FILE="${w_git_dir}/index" \
  as_copilot "${repo}" "${repo}/../w"
check_upstream "a worktree that the hook runs in with GIT_DIR set for it tracks the start checkout's branch" w refs/heads/feat "$(said w feat)"

# Run in the main worktree, from a linked one whose branch is at the same commit
new_repo
unhooked -C "${repo}" worktree add -q -b wt ../wt
as_copilot "${repo}/../wt" "${repo}"
check_upstream 'the hook sets no upstream in a main worktree' feat '' ''

# From a clone whose feat is at the same commit as the repository's
new_repo
unhooked clone -q "${repo}" "${repo}/../clone"
copilot_worktree w
as_copilot "${repo}/../clone" "${repo}/../w"
check_upstream 'a worktree added from a checkout of another repository sets no upstream' w '' ''

# A bare repository's HEAD is no checkout's branch
new_repo
unhooked clone -q --bare "${repo}" "${repo}/../bare.git"
repo="${repo}/../bare.git"
run "${repo}" git worktree add -q -b w ../w
check_upstream 'a new worktree added from a bare repository sets no upstream' w '' ''

###
# gwtland lands the worktree on the upstream the hook gave it
###
# Plain gwtland, in a zsh with the omz functions of this Checkout
new_repo
run "${repo}" git worktree add -q -b w ../w
unhooked -C "${repo}/../w" commit -q --allow-empty -m on-w
# shellcheck disable=SC2016  # zsh expands them
run "${repo}/../w" zsh -f -c 'fpath=("$1" $fpath); for f in "$1"/*(.N:t); do autoload -Uz -- "$f"; done; gwtland' \
  zsh "${here%/*}/omz/functions"
if [ "${status}" -ne 0 ]; then
  fail "gwtland did not land a worktree whose upstream the hook set: exit status ${status}: $(cat "${work}/out" "${work}/err")"
elif [ "$(git -C "${repo}" log -1 --format=%s feat)" != on-w ] || [ -e "${repo}/../w" ]; then
  fail "gwtland did not land w on feat and remove it: $(git -C "${repo}" log --oneline feat) $(ls "${repo}/..")"
else
  pass 'plain gwtland lands a worktree on the upstream the hook gave it'
fi

###
# A git command that fails in the hook fails nothing else
###
# Every git the hook runs fails, with a message
mkdir "${work}/failing"
printf '#!/bin/sh\necho "stub: git failed" >&2\nexit 1\n' > "${work}/failing/git"
chmod +x "${work}/failing/git"
new_repo
copilot_worktree w
path_first="${work}/failing" as_copilot "${repo}" "${repo}/../w"
check_upstream 'the hook exits 0 and prints nothing when git fails' w '' ''

# Only the write of the upstream fails, as the config file is locked
new_repo
copilot_worktree w
: > "${repo}/.git/config.lock"
as_copilot "${repo}" "${repo}/../w"
rm "${repo}/.git/config.lock"
check_upstream 'the hook exits 0 and prints nothing when it cannot write the upstream' w '' ''

###
# What a new worktree or a clone keeps as it is
###
# An upstream that --track sets, here to the branch the start checkout has too
new_repo
run "${repo}" git worktree add -q -b w --track ../w feat
check_upstream 'a new worktree keeps the upstream that --track gives it' w refs/heads/feat ''

new_repo
run "${repo}" git worktree add -q --detach ../d
check_upstream 'a new worktree with a detached HEAD sets no upstream' feat '' ''

new_repo
unhooked -C "${repo}" switch -q --detach
run "${repo}" git worktree add -q -b w ../w
check_upstream 'a new worktree added from a checkout with a detached HEAD sets no upstream' w '' ''

# The new branch starts at other, which feat has moved on from
new_repo
unhooked -C "${repo}" commit -q --allow-empty -m second
run "${repo}" git worktree add -q -b w ../w other
check_upstream 'a new worktree added from a checkout whose branch is at another commit sets no upstream' w '' ''

# The new branch starts at other, which is at feat's commit: the command named
# another Start branch than the checkout's, and the reflog of the new branch
# says so, whether git worktree add creates it or -B resets it
new_repo
run "${repo}" git worktree add -q -b w ../w other
check_upstream 'a new worktree whose branch starts at another branch at the same commit sets no upstream' w '' ''

new_repo
unhooked -C "${repo}" branch w
unhooked -C "${repo}" commit -q --allow-empty -m second
unhooked -C "${repo}" branch -f other feat
run "${repo}" git worktree add -q -B w ../w other
check_upstream 'a new worktree whose branch -B resets to another branch at the same commit sets no upstream' w '' ''

new_repo
run "${repo}/.." git clone -q repo clone
repo="${repo}/../clone"
check_upstream 'a clone keeps the upstream it gets' feat refs/remotes/origin/feat ''

###
# Checkouts in a worktree that already exists change nothing
###
new_repo
unhooked -C "${repo}" worktree add -q -b wt ../wt
wt="${repo}/../wt"
run "${wt}" git switch -q -c s
check_upstream 'git switch -c of a new branch in a linked worktree sets no upstream' s '' ''
run "${wt}" git switch -q other
check_upstream 'git switch of a branch in a linked worktree sets no upstream' other '' ''
run "${wt}" git checkout -q -b c
check_upstream 'git checkout -b of a new branch in a linked worktree sets no upstream' c '' ''
echo changed > "${wt}/file"
run "${wt}" git checkout -q -- file
check_upstream 'git checkout of files in a linked worktree sets no upstream' c '' ''
run "${repo}" git checkout -q -b m
check_upstream 'git checkout -b of a new branch in the main worktree sets no upstream' m '' ''

# Every repository above has a .pre-commit-config.yaml and a post-checkout hook
# of its own
if [ -e "${ran}" ]; then
  fail "the hook ran what it must not: $(cat "${ran}")"
else
  pass 'the hook runs neither pre-commit nor the repository'"'"'s own hooks'
fi

finish_checks 'post-checkout hook'
