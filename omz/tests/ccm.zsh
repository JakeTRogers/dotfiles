# ccm: what it makes of the commits that Copilot did or did not make. A
# stand-in copilot records its arguments and then runs $CCM_DO in the repo, and
# a stand-in gresign prints its arguments, so nothing leaves the machine and no
# key is used. The fixture repos ask for signed commits and have a gpg that
# only fails, so a commit works there only when ccm turned signing off for it.
local ccm_bin="$sandbox/ccm-bin" ccm_repo ccm_out ccm_head
mkdir -p "$ccm_bin"
_failing_stub "$ccm_bin/gpg"
print -r -- '#!/bin/sh
printf "%s\n" "$@" > "$CCM_ARGS"
eval "$CCM_DO"' > "$ccm_bin/copilot"
chmod +x "$ccm_bin/copilot"

integer ccm_n=0
_ccm_repo() {  # _ccm_repo [n]: set ccm_repo to a fresh repo of commits R1..Rn, or of none
  ccm_repo="$sandbox/ccm$(( ++ccm_n ))"
  if (( $# )); then
    _root_repo "$ccm_repo" "$1"
  else
    _fixture_git init -q -b main "$ccm_repo"
    _fixture_identity "$ccm_repo"
  fi
  _fixture_git -C "$ccm_repo" config commit.gpgsign true
  _fixture_git -C "$ccm_repo" config gpg.program "$ccm_bin/gpg"
}
_ccm_in() {  # _ccm_in <harness helper> <snippet> [arg]...: run it in ccm_repo with the stand-ins
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null CCM_ARGS="$sandbox/ccm-args" \
    PATH="$ccm_bin:$PATH" TESTCWD="$ccm_repo" "$@"
}
# _ccm_run <what Copilot does> [ccm argument]...: ccm's output and status.
# CCM_SIGN is what the stand-in gresign does after it prints its arguments.
_ccm_run() {
  rm -f -- "$sandbox/ccm-args"
  CCM_DO="$1" _ccm_in _isolated '
    gresign() { print -r -- "gresign $*"; eval "$CCM_SIGN" }
    ccm "$@" 2>&1
    print -r -- "rc=$?"' "${@:2}"
}
_ccm_log() {  # _ccm_log <git log argument>...: the lines ccm prints for those commits
  git -C "$ccm_repo" --no-pager log --reverse --format='%h %s' "$@"
}

_ccm_repo 1
print new > "$ccm_repo/new"
expect "ccm leaves no globals behind" '' \
  "$(CCM_DO='git add new; git commit -qm one' _ccm_in _leak_diff 'gresign() { : }; ccm')"
expect "ccm got as far as a commit in that check" one "$(git -C "$ccm_repo" log -1 --format=%s)"

_ccm_repo 1
expect "ccm in a repo with no changes fails" "🔴 ccm: nothing to commit.
rc=1" "$(_ccm_run 'git commit -q --allow-empty -m one')"
expect "ccm in a repo with no changes does not start Copilot" '' "$(cat "$sandbox/ccm-args" 2>/dev/null)"

# An untracked file is a change too, and one run can make several commits
print 1 > "$ccm_repo/one"
print 2 > "$ccm_repo/two"
ccm_head="$(git -C "$ccm_repo" rev-parse HEAD)"
ccm_out="$(_ccm_run 'git add one; git commit -qm one; git add two; git commit -qm two' 'closes #61')"
expect "ccm has gresign sign the commits made since the old HEAD, then lists them" \
  "🤖 Asking Copilot to commit...
gresign --no-squash $ccm_head
$(_ccm_log "$ccm_head..HEAD")
rc=0" "$ccm_out"
expect "ccm passes its extra text on to Copilot" 1 "$(grep -cxF 'The user adds: closes #61' "$sandbox/ccm-args")"
expect "ccm allows Copilot to change the repo only with git add and git commit" \
  "--allow-tool=shell(git add)
--allow-tool=shell(git commit)" "$(grep -E '^--(allow|yolo)' "$sandbox/ccm-args")"

# git reads its GIT_CONFIG_KEY_n settings up to GIT_CONFIG_COUNT, so a setting
# that is already there must keep its number
print 3 > "$ccm_repo/three"
GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=user.name GIT_CONFIG_VALUE_0=theirs \
  _ccm_run 'git add three; git commit -qm three' >/dev/null
expect "ccm turns signing off for Copilot and keeps the settings already in GIT_CONFIG_COUNT" 'N theirs three' \
  "$(git -C "$ccm_repo" log -1 --format='%G? %an %s')"

# No new commit is a failure, whether or not Copilot says so
_ccm_repo 1
print 1 > "$ccm_repo/one"
expect "ccm fails when Copilot makes no commit, and signs nothing" "🤖 Asking Copilot to commit...
🔴 ccm: Copilot made no commit.
rc=1" "$(_ccm_run :)"
expect "ccm returns Copilot's own status when it fails without a commit" "🤖 Asking Copilot to commit...
🔴 ccm: Copilot failed with status 3.
🔴 ccm: Copilot made no commit.
rc=3" "$(_ccm_run 'exit 3')"

ccm_head="$(git -C "$ccm_repo" rev-parse HEAD)"
ccm_out="$(_ccm_run 'git add one; git commit -qm one; exit 3')"
expect "ccm signs the commits Copilot made before it failed, and still fails" \
  "🤖 Asking Copilot to commit...
🔴 ccm: Copilot failed with status 3.
gresign --no-squash $ccm_head
$(_ccm_log "$ccm_head..HEAD")
rc=3" "$ccm_out"

print 2 > "$ccm_repo/two"
ccm_head="$(git -C "$ccm_repo" rev-parse HEAD)"
ccm_out="$(CCM_SIGN='return 1' _ccm_run 'git add two; git commit -qm two')"
expect "ccm fails when gresign does, and says that the commits are unsigned" \
  "🤖 Asking Copilot to commit...
gresign --no-squash $ccm_head
🔴 ccm: the new commits are not signed; run gresign before you push.
$(_ccm_log "$ccm_head..HEAD")
rc=1" "$ccm_out"

# gresign's rebase sets uncommitted changes aside and puts them back unstaged,
# so a second ccm would find nothing staged and commit every change
print 3 > "$ccm_repo/three"
print 4 > "$ccm_repo/unstaged"
print 1b > "$ccm_repo/one"
_fixture_git -C "$ccm_repo" add one three
ccm_head="$(git -C "$ccm_repo" rev-parse HEAD)"
ccm_out="$(_ccm_run 'git commit -qm three -- three')"
expect "ccm signs nothing and fails when Copilot leaves changes staged" "🤖 Asking Copilot to commit...
🔴 ccm: Copilot left changes staged, so its commits are not signed yet; commit or unstage the rest, then run gresign.
$(_ccm_log "$ccm_head..HEAD")
rc=1" "$ccm_out"
expect "ccm leaves those changes staged" "M  one
?? unstaged" "$(git -C "$ccm_repo" status --porcelain)"

# An amend replaces the old HEAD, so signing starts at that one's parent
_ccm_repo 2
print 1 > "$ccm_repo/one"
ccm_head="$(git -C "$ccm_repo" rev-parse HEAD~1)"
ccm_out="$(_ccm_run 'git add one; git commit -q --amend -m amended' 'amend the last commit')"
expect "ccm signs an amended commit, and nothing before it" "🤖 Asking Copilot to commit...
gresign --no-squash $ccm_head
$(_ccm_log -1)
rc=0" "$ccm_out"

# Before the first commit there is no old HEAD to start after
_ccm_repo
print 1 > "$ccm_repo/one"
ccm_out="$(_ccm_run 'git add one; git commit -qm first')"
expect "ccm signs from the first commit on in a repo that had none" "🤖 Asking Copilot to commit...
gresign --no-squash
$(_ccm_log)
rc=0" "$ccm_out"
