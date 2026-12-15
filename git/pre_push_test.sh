#!/usr/bin/env bash
# Check which pushes the shared pre-push hook refuses, and what it says:
#
#   git/pre_push_test.sh
#
# Every check is a real `git push` from a throwaway repo to a bare one next to
# it, through a copy of the hook in this Checkout. HOME, gpg's home directory
# and the keys are made for the run, so no key of yours is touched. Needs git,
# gpg, ssh-keygen and script, which gives a push a terminal.

set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=bin/test_harness.sh
source "${here%/*}/bin/test_harness.sh"

export HOME="${work}/home" GNUPGHOME="${work}/gnupg"
mkdir "${HOME}"
mkdir -m 700 "${GNUPGHOME}"
# gpg starts an agent for the throwaway keys, with a socket outside ${work}
trap '{ gpgconf --kill all; gpgconf --remove-socketdir; } > /dev/null 2>&1 || true; rm -rf -- "${work}"' EXIT

# A copy of the hook, as the git Configure step makes
mkdir "${work}/hooks"
cp "${here}/git-template/hooks/pre-push" "${work}/hooks/"
git config --global core.hooksPath "${work}/hooks"

# A push finds these programs and no others, so pre-commit is missing unless a
# check puts a stand-in on PATH
mkdir "${work}/tools"
for tool in bash dirname git gpg sh ssh-keygen tr; do
  ln -s "$(command -v "${tool}")" "${work}/tools/"
done

# new_key NAME makes a signing key and prints its fingerprint. gpg reports each
# step on stderr, which is shown only when one fails.
new_key() {
  if ! gpg --batch --passphrase '' --quick-gen-key "${1}" ed25519 sign never 2> "${work}/gpg.log" ||
    ! gpg --batch --with-colons --list-keys "=${1}" 2>> "${work}/gpg.log" | sed -n 's/^fpr:*\([0-9A-F]*\):$/\1/p'; then
    cat "${work}/gpg.log" >&2
    return 1
  fi
}
my_key="$(new_key mine)"
other_key="$(new_key other)"
# A gpg home directory with neither key, and one with only my public key
mkdir -m 700 "${work}/no_keys" "${work}/only_mine"
gpg --batch --export "${my_key}" | gpg --batch --quiet --homedir "${work}/only_mine" --import 2> /dev/null
git config --global user.signingkey "${my_key}"

# new_repo makes ${repo}, on main, with ${remote} as its origin. Its one
# commit is unsigned and already on origin.
new_repo() {
  rm -rf -- "${work}/repo" "${work}/remote.git"
  repo="${work}/repo"
  remote="${work}/remote.git"
  git init -q --bare --template= "${remote}"
  git init -q --template= "${repo}"
  git -C "${repo}" remote add origin "${remote}"
  commit 'on origin'
  git -C "${repo}" push -q --no-verify origin main
}

# commit SUBJECT [OPTION...] commits what is staged in ${repo}, or nothing,
# unsigned unless an option is -S
commit() {
  local subject="${1}"
  shift
  git -C "${repo}" commit -q --allow-empty -m "${subject}" "$@"
}

# rewrite SCRIPT runs sed's SCRIPT on the last commit of ${repo}, header and all
rewrite() {
  git -C "${repo}" cat-file commit HEAD | sed "${1}" > "${work}/commit"
  git -C "${repo}" reset -q --hard "$(git -C "${repo}" hash-object -t commit -w "${work}/commit")"
}

# short REV prints the short SHA of a commit in ${repo}
short() { git -C "${repo}" rev-parse --short "${1}"; }

# push [ARG...] pushes from ${repo}, on a terminal when ${term} holds its type.
# The output goes to ${work}/out, the exit status to ${status}, and ${moved} is
# empty when no ref of ${remote} changed.
push() {
  local before typed run=(git -C "${repo}" -c color.push=never push "$@")
  before="$(git -C "${remote}" for-each-ref)"
  if [ -n "${term-}" ]; then
    printf -v typed '%q ' "${run[@]}"
    run=("$(command -v script)" -qec "${typed}" /dev/null)
  fi
  status=0
  PATH="${path_first:+${path_first}:}${work}/tools" TERM="${term:-dumb}" SHELL="${BASH}" \
    "${run[@]}" > "${work}/out" 2>&1 || status=$?
  moved=yes
  [ "$(git -C "${remote}" for-each-ref)" != "${before}" ] || moved=''
}

# check_pushed NAME passes when the last push went through
check_pushed() {
  if [ "${status}" -ne 0 ] || [ -z "${moved}" ]; then
    fail "${1}: exit status ${status}: $(cat "${work}/out")"
  else
    pass "${1}"
  fi
}

# check_refused NAME TEXT... passes when the last push changed nothing on the
# remote and its output holds every TEXT
check_refused() {
  local name="${1}" text
  shift
  if [ "${status}" -eq 0 ] || [ -n "${moved}" ]; then
    fail "${name}: the push went through: $(cat "${work}/out")"
    return
  fi
  for text in "$@"; do
    if ! grep -qF -- "${text}" "${work}/out"; then
      fail "${name}: the output does not hold '${text}': $(cat "${work}/out")"
      return
    fi
  done
  pass "${name}"
}

###
# Signatures
###
new_repo
commit 'feat: forgotten'
push origin main
check_refused 'an unsigned commit of my own stops the push' "$(short HEAD) feat: forgotten" unsigned gresign

git -C "${repo}" commit -q --amend --no-edit --allow-empty -S
push origin main
check_pushed 'the same push goes through once the commit is signed'

new_repo
commit 'fix: by someone else' --author 'me too <nottest@example.invalid>'
push origin main
check_pushed "someone else's unsigned commit does not stop a push"

new_repo
git -C "${repo}" switch -q -c feature
commit 'feat: signed' -S
push origin feature
check_pushed 'an unsigned commit that the remote already has does not stop a push'

new_repo
git init -q --bare --template= "${work}/fork.git"
git -C "${repo}" remote add fork "${work}/fork.git"
commit 'feat: on the fork'
git -C "${repo}" push -q --no-verify fork main
push origin main
check_pushed 'nor does one that only another remote has'
rm -rf -- "${work}/fork.git"

new_repo
commit 'feat: signed' -S
git -C "${repo}" update-ref -d refs/remotes/origin/main
git -C "${remote}" update-ref -d refs/heads/main
push origin main
check_refused 'the first push to a remote is checked from the first commit on' "$(short HEAD~1) on origin"

# A mirror clone has no remote-tracking branch, whatever its remote has
new_repo
commit 'feat: signed' -S
git -C "${repo}" update-ref -d refs/remotes/origin/main
push origin main
check_pushed 'with no remote-tracking branch, what the remote branch already has does not stop a push'

new_repo
commit 'feat: signed' -S
git -C "${repo}" update-ref -d refs/remotes/origin/main
git -C "${remote}" update-ref refs/heads/main \
  "$(git -C "${remote}" commit-tree -p main -m 'from elsewhere' 'main^{tree}')"
push --force origin main
check_refused 'a remote branch at a commit that is not here leaves out nothing' "$(short HEAD~1) on origin"

new_repo
commit 'feat: signed' -S"${other_key}"
push origin main
check_pushed 'a good signature by another key passes, as it does for gresign'

# signed_elsewhere KEY KEYRING makes ${repo} with a commit signed by KEY, and
# pushes it with the gpg home directory KEYRING, which lacks the public key, so
# git cannot check the signature
signed_elsewhere() {
  new_repo
  commit 'feat: signed elsewhere' -S"${1}"
  GNUPGHOME="${work}/${2}" push origin main
}

# check_signingkey WHAT KEY passes when, with user.signingkey set to KEY, which
# is WHAT, my signature passes and another's does not
check_signingkey() {
  git config --global user.signingkey "${2}"
  signed_elsewhere "${my_key}" no_keys
  check_pushed "without the public key, a signature by user.signingkey passes when that is ${1}"
  signed_elsewhere "${other_key}" only_mine
  check_refused 'and one by another key does not, where gpg has the public key of user.signingkey' \
    "$(short HEAD) feat: signed elsewhere" "signed with another key, ${other_key: -16}" gresign
}
check_signingkey 'a fingerprint' "${my_key}"
check_signingkey 'a fingerprint with a !' "${my_key}!"
check_signingkey 'a key ID' "${my_key: -16}"
check_signingkey 'a key ID with a !' "${my_key: -16}!"
check_signingkey 'a key ID in lower case' "0x$(tr '[:upper:]' '[:lower:]' <<< "${my_key: -16}")"
check_signingkey 'a name' mine

# A key that signs with its subkeys. A signature holds the ID of the subkey that
# made it, and only the public key tells which key that belongs to.
gpg --batch --quiet --passphrase '' --quick-gen-key subkeys ed25519 cert never 2> /dev/null
primary="$(gpg --batch --with-colons --list-keys =subkeys | sed -n 's/^fpr:*\([0-9A-F]*\):$/\1/p')"
for _ in 1 2; do
  gpg --batch --quiet --passphrase '' --quick-add-key "${primary}" ed25519 sign never 2> /dev/null
done
mapfile -t subkeys < <(gpg --batch --with-colons --list-keys =subkeys | sed -n 's/^fpr:*\([0-9A-F]*\):$/\1/p' | tail -n 2)
git config --global user.signingkey "${primary}"
signed_elsewhere "${subkeys[1]}!" no_keys
check_pushed 'without the public key, a signature by a subkey of user.signingkey passes'
git config --global user.signingkey "${subkeys[0]}"
signed_elsewhere "${subkeys[1]}!" no_keys
check_pushed 'and so does one by another subkey of the same key'
git config --global user.signingkey "${my_key}"

# bad_signature puts a commit on main whose message was changed after it was
# signed
bad_signature() {
  new_repo
  commit 'feat: signed' -S"${my_key}"
  rewrite 's/^feat: signed$/feat: tampered/'
}
bad_signature
push origin main
check_refused 'a bad signature does not pass' "$(short HEAD) feat: tampered" 'bad signature' gresign

# A gpg that runs two days ago, when a key that has expired since was valid
cat > "${work}/past_gpg" <<PAST_GPG
#!/bin/sh
exec "$(command -v gpg)" --faked-system-time "$(($(date +%s) - 172800))!" "\$@"
PAST_GPG
chmod +x "${work}/past_gpg"
"${work}/past_gpg" --batch --quiet --passphrase '' --quick-gen-key expired ed25519 sign 1d 2> /dev/null
expired_signature() {
  new_repo
  git -C "${repo}" config gpg.program "${work}/past_gpg"
  commit 'feat: expired' -Sexpired
  git -C "${repo}" config --unset gpg.program
}
expired_signature
push origin main
check_refused 'a signature by an expired key does not pass, as it does not for gresign' \
  "$(short HEAD) feat: expired" expired gresign

###
# No user.signingkey
###
git config --global --unset user.signingkey
new_repo
commit 'feat: forgotten'
push origin main
check_refused 'with no user.signingkey an unsigned commit still stops the push' \
  "$(short HEAD) feat: forgotten (unsigned)" gresign

signed_elsewhere "${my_key}" no_keys
check_pushed 'with no user.signingkey a signature that git cannot check passes'

expired_signature
push origin main
check_pushed 'with no user.signingkey an expired signature passes'

bad_signature
push origin main
check_refused 'with no user.signingkey a bad signature does not pass' "$(short HEAD) feat: tampered" 'bad signature'
git config --global user.signingkey "${my_key}"

###
# A Git identity that lacks something
###
git config --global --unset user.email
export EMAIL=made-up@example.invalid
new_repo
commit 'feat: forgotten'
push origin main
check_refused 'with no user.email the address git makes up counts as mine' "$(short HEAD) feat: forgotten"
unset EMAIL
git config --global user.email test@example.invalid

# useConfigOnly keeps git from making up what is missing, as it also cannot on
# some machines. Only a commit that brings its own identity works there.
new_repo
git -C "${repo}" -c user.name=agent commit -q --allow-empty -m 'feat: forgotten'
git config --global user.useConfigOnly true
git config --global --unset user.name
push origin main
check_refused 'with no user.name a commit with my address counts as mine' "$(short HEAD) feat: forgotten"

git config --global user.name test
new_repo
commit 'fix: by someone else' --author 'other <other@example.invalid>'
commit 'feat: signed' -S"${other_key}"
git config --global --unset user.email
GNUPGHOME="${work}/no_keys" push origin main
check_refused 'with no address at all every commit counts as mine' \
  "$(short HEAD~1) fix: by someone else (unsigned)" 'No user.email is set' gresign
if grep -qF 'feat: signed' "${work}/out"; then
  fail "with no address a signature that git cannot check does not pass: $(cat "${work}/out")"
fi
git config --global --unset user.useConfigOnly
git config --global user.email test@example.invalid

###
# Signatures git cannot check at all
###
new_repo
commit 'feat: signed' -S
rm "${work}/tools/gpg"
push origin main
check_pushed 'a signed commit is not called unsigned where gpg is missing'

commit 'feat: forgotten'
commit 'feat: signed later' -S
push origin main
check_refused 'an unsigned one is, and it alone' "$(short HEAD~1) feat: forgotten (unsigned)"
if grep -qF 'signed later' "${work}/out"; then
  fail "a signed commit is listed with the unsigned ones: $(cat "${work}/out")"
fi
ln -s "$(command -v gpg)" "${work}/tools/"

# SSH signatures, with no gpg.ssh.allowedSignersFile
ssh-keygen -q -t ed25519 -N '' -f "${work}/ssh_key"
new_repo
git -C "${repo}" config gpg.format ssh
git -C "${repo}" config user.signingkey "${work}/ssh_key.pub"
commit 'feat: signed with SSH' -S
push origin main
check_pushed 'a commit signed with SSH is not called unsigned'

commit 'feat: forgotten'
push origin main
check_refused 'an unsigned commit stops the push of a repo that signs with SSH' \
  "$(short HEAD) feat: forgotten (unsigned)" gresign

# git stops at a signature of a kind that is newer than it, as one made with SSH
# is for git 2.25
new_repo
commit 'feat: signed some new way' -S
rewrite 's/ PGP SIGNATURE/ NEW SIGNATURE/'
push origin main
check_pushed 'a signature of a kind that git does not know passes'

bad_signature
commit 'feat: signed some new way' -S
rewrite 's/ PGP SIGNATURE/ NEW SIGNATURE/'
push origin main
check_refused 'and the other signatures in the push are still checked' "$(short HEAD~1) feat: tampered (bad signature)"

###
# Conflict markers. No line of this file may start with one, or the push of a
# commit that changes it would be refused.
###
ours='<<<<<<<'
base='|||||||'
theirs='>>>>>>>'

# add FILE LINE... puts LINEs in FILE of ${repo} and stages it
add() {
  local file="${repo}/${1}"
  shift
  printf '%s\n' "$@" > "${file}"
  git -C "${repo}" add --all
}

new_repo
add 'my notes.md' one old
commit 'docs: notes' -S
add 'my notes.md' one "${ours} Updated upstream" two ======= three "${theirs} Stashed changes"
commit 'docs: more notes' -S
push origin main
check_refused 'a conflict marker stops the push' \
  "my notes.md:2 ($(short HEAD) docs: more notes)" "my notes.md:6 ($(short HEAD) docs: more notes)"

add 'my notes.md' one two three
commit 'docs: tidy' -S
push origin main
check_refused 'a later commit that removes one does not help, and the message says what does' \
  "my notes.md:2 ($(short HEAD~1) docs: more notes)" 'fold each fix into the commit that added the line'

git -C "${repo}" push -q --no-verify origin main~1:main
push origin main
check_pushed 'a commit that removes one goes through'

new_repo
add café.md "${theirs} topic"
commit 'docs: by someone else' --author 'other <other@example.invalid>'
commit 'docs: signed' -S
push origin main
check_refused "one in someone else's commit stops it too" "café.md:1 ($(short HEAD~1) docs: by someone else)"

# merge.conflictStyle zdiff3, which the Shared Git config sets, adds the base
new_repo
add file one "${base} 1a2b3c4" two
commit 'feat: half resolved' -S
push origin main
check_refused 'a marker of the base, left when only the outer ones are removed, stops the push' \
  "file:2 ($(short HEAD) feat: half resolved)"

# git writes longer markers for a file with a conflict-marker-size attribute, and
# for a conflict between the bases of a criss-cross merge
new_repo
add file "${ours}<< Temporary merge branch 1" two "${base}|| 1a2b3c4" four "${theirs}>> Temporary merge branch 2"
commit 'feat: longer markers' -S
push origin main
check_refused 'so do markers longer than seven characters' "file:1 ($(short HEAD) feat: longer markers)" \
  "file:3 ($(short HEAD) feat: longer markers)" "file:5 ($(short HEAD) feat: longer markers)"

new_repo
add heading.md Title ======= '' "text ${ours} HEAD" " ${theirs} topic" "${ours}" "${theirs}>" "${ours#<} HEAD" \
  "${base}" "${base#|} a | b |"
commit 'docs: heading' -S
push origin main
check_pushed 'a heading underlined with seven = does not stop a push, nor does a marker inside a line'

new_repo
add .gitattributes 'my.lock -diff'
add my.lock one "${ours} HEAD"
commit 'build: lock' -S
push origin main
check_refused 'a marker in a file that .gitattributes marks -diff stops the push' "my.lock:2 ($(short HEAD) build: lock)"

# git merge leaves no marker in a binary file, so one that holds such a line has
# it on purpose, as an archive of a test fixture can
new_repo
printf 'a\0b\n%s HEAD\n' "${ours}" > "${repo}/archive"
add other one
commit 'test: archive' -S
push -q origin main
check_pushed 'a marker in a binary file does not stop a push'
if [ -s "${work}/out" ]; then
  fail "a binary file has the hook print something: $(cat "${work}/out")"
fi

# conflicted_merge LINE commits, in ${repo}, a merge of topic into main with its
# conflict left in: line 2 of file, which is LINE on main. The sides are signed,
# and main's is on origin.
conflicted_merge() {
  add file one two three
  commit 'feat: file' -S
  git -C "${repo}" switch -q -c topic
  add file one topic three
  commit 'feat: topic' -S
  git -C "${repo}" switch -q main
  add file one "${1}" three
  commit 'feat: main' -S
  git -C "${repo}" push -q --no-verify origin main
  git -C "${repo}" merge -q topic > /dev/null 2>&1 || true
  git -C "${repo}" add --all
  commit 'Merge topic' -S
}

new_repo
conflicted_merge main
push origin main
check_refused 'a conflict marker left in a merge commit stops the push' \
  "file:2 ($(short HEAD) Merge topic)" "file:6 ($(short HEAD) Merge topic)"

new_repo
add .gitattributes 'file -diff'
conflicted_merge main
push origin main
check_refused 'and in one of a file that .gitattributes marks -diff' \
  "file:2 ($(short HEAD) Merge topic)" "file:6 ($(short HEAD) Merge topic)"

new_repo
conflicted_merge "${ours} on purpose"
push origin main
check_refused 'so does one next to a marker that the remote already has' "file:2 ($(short HEAD) Merge topic)"
if grep -qF 'file:3' "${work}/out"; then
  fail "a marker that the remote already has is listed: $(cat "${work}/out")"
fi

# The marker is on the remote already, and the merge only brings it along
new_repo
git -C "${repo}" switch -q -c topic
commit 'feat: topic' -S
git -C "${repo}" switch -q main
add fixture "${ours} on purpose"
commit 'test: fixture' -S
git -C "${repo}" push -q --no-verify origin main
git -C "${repo}" switch -q topic
git -C "${repo}" merge -q --no-ff -S -m 'Merge main' main
push origin topic
check_pushed 'a merge that brings in a marker the remote already has does not stop a push'

# So is this one, and renaming its file adds no line
new_repo
add fixture one two "${ours} on purpose" three
commit 'test: fixture' -S
git -C "${repo}" push -q --no-verify origin main
git -C "${repo}" mv fixture renamed
commit 'test: rename' -S
push origin main
check_pushed 'renaming a file that has a marker does not stop a push'

git -C "${repo}" mv renamed again
add again one two "${ours} on purpose" three "${theirs} new"
commit 'test: rename and add' -S
push origin main
check_refused 'but one added along with the rename does' "again:5 ($(short HEAD) test: rename and add)"
if grep -qF 'again:3' "${work}/out"; then
  fail "a marker that came with the rename is listed: $(cat "${work}/out")"
fi

# The tree of a first commit has nothing to compare with
new_repo
git -C "${repo}" switch -q --orphan fresh
add fixture "${ours} on purpose"
commit 'test: fixture' -S
push origin fresh
check_refused 'a marker in a first commit stops the push' "fixture:1 ($(short HEAD) test: fixture)"

commit 'feat: forgotten'
push origin fresh
check_refused 'one push reports unsigned commits and conflict markers together' \
  "$(short HEAD) feat: forgotten (unsigned)" 'fixture:1'

push --no-verify origin fresh
check_pushed '--no-verify is the way past both checks'

###
# Pushes of refs other than a branch with new commits
###
new_repo
git -C "${repo}" push -q --no-verify origin main:old
push origin --delete old
check_pushed 'deleting a remote branch works'

commit 'feat: forgotten'
git -C "${repo}" push -q --no-verify origin main:old
git -C "${repo}" update-ref -d refs/remotes/origin/old
push origin :old main
check_refused 'deleting one does not hide an unsigned commit in the same push' "$(short HEAD) feat: forgotten"

new_repo
git -C "${repo}" tag light
git -C "${repo}" tag -a -m 'annotated' annotated
git -C "${repo}" tag blob "$(echo blob | git -C "${repo}" hash-object -w --stdin)"
push origin --tags
check_pushed 'pushing tags works, of something other than a commit too'

commit 'feat: forgotten'
git -C "${repo}" tag -a -m 'annotated' -f annotated > /dev/null
push origin annotated --force
check_refused 'a tag does not carry an unsigned commit past the check' "$(short HEAD) feat: forgotten"

commit 'feat: signed' -S
push origin 'HEAD^{/feat: signed}:refs/heads/subject'
check_refused 'a commit named by its subject is checked too' "$(short HEAD~1) feat: forgotten"

###
# Colour
###
red=$'\e[31m' yellow=$'\e[33m' reset=$'\e[0m'
new_repo
commit 'feat: forgotten'
add file "${ours} HEAD"
commit 'feat: file' -S # both checks refuse this push
term=xterm-256color push origin main
check_refused 'in a terminal a refusal is red, and the commits and files it names are yellow' \
  "${red}🔴 These commits of yours need your signature. Run gresign, then push again:${reset}" \
  "  ${yellow}$(short HEAD~1) feat: forgotten${reset} (unsigned)" \
  "${red}🔴 These lines are left over from a conflict:${reset}" \
  "  ${yellow}file:1${reset} ($(short HEAD) feat: file)" \
  '  Each commit is checked, so a later one that removes a line does not help:'

# check_plain NAME passes when the last push was refused, with the same lines
# and no escape sequence
check_plain() {
  check_refused "${1}" '🔴 These commits of yours need your signature. Run gresign, then push again:' \
    "  $(short HEAD~1) feat: forgotten (unsigned)" '🔴 These lines are left over from a conflict:' \
    "  file:1 ($(short HEAD) feat: file)"
  if grep -qF $'\e' "${work}/out"; then
    fail "${1}, but the output has an escape sequence: $(cat -v "${work}/out")"
  fi
}
push origin main
check_plain 'without a terminal a refusal is plain'
NO_COLOR=1 term=xterm-256color push origin main
check_plain 'with NO_COLOR a refusal is plain in a terminal too'
term=dumb push origin main
check_plain 'and so it is in a dumb terminal'

bad_signature
term=xterm-256color push origin main
check_refused 'a commit with a bad signature is yellow as well' \
  "  ${yellow}$(short HEAD) feat: tampered${reset} (bad signature)"

###
# The repo's own pre-push hooks, which pre-commit runs
###
# A stand-in for pre-commit that records its arguments and the refs it reads,
# and ends with the exit status in ${work}/verdict
mkdir "${work}/pre-commit"
cat > "${work}/pre-commit/pre-commit" <<STAND_IN
#!$(command -v bash)
printf '%s\n' "\$@" > "${work}/args"
$(command -v cat) > "${work}/refs"
exit "\$(< "${work}/verdict")"
STAND_IN
chmod +x "${work}/pre-commit/pre-commit"

# new_hooked_repo makes ${repo} a repo that uses pre-commit, and forgets what
# the stand-in recorded
new_hooked_repo() {
  new_repo
  rm -f -- "${work}/args" "${work}/refs"
  add .pre-commit-config.yaml 'repos: []'
  commit 'ci: hooks' -S
}

new_hooked_repo
echo 0 > "${work}/verdict"
git -C "${repo}" push -q --no-verify origin main:old main:topic
commit 'feat: signed' -S
path_first="${work}/pre-commit" push origin main main:topic :old
check_pushed "a push goes through when the repo's own hooks pass"
head="$(git -C "${repo}" rev-parse HEAD)"
printf '%s\n' \
  "refs/heads/main ${head} refs/heads/main $(git -C "${repo}" rev-parse HEAD~2)" \
  "refs/heads/main ${head} refs/heads/topic $(git -C "${repo}" rev-parse HEAD~1)" \
  "(delete) ${head//?/0} refs/heads/old $(git -C "${repo}" rev-parse HEAD~1)" | sort > "${work}/expected"
if ! sort "${work}/refs" | cmp -s - "${work}/expected"; then
  fail "the repo's own hooks got other refs than git gave: $(cat "${work}/refs")"
elif [ "$(tail -n 3 "${work}/args")" != $'--\norigin\n'"${remote}" ] || ! grep -qx -- --hook-type=pre-push "${work}/args"; then
  fail "pre-commit got other arguments than before: $(cat "${work}/args")"
else
  pass "the repo's own hooks get the pushed refs, and the remote's name and URL"
fi

new_hooked_repo
echo 1 > "${work}/verdict"
path_first="${work}/pre-commit" push origin main
check_refused "a push stops when one of the repo's own hooks fails"

echo 0 > "${work}/verdict"
new_hooked_repo
commit 'feat: forgotten'
path_first="${work}/pre-commit" push origin main
check_refused 'an unsigned commit stops the push of a repo that uses pre-commit' "$(short HEAD) feat: forgotten"
if [ -e "${work}/args" ]; then
  fail "the repo's own hooks ran for a push that the checks refuse"
fi

push origin main
check_refused 'and when pre-commit is missing' "$(short HEAD) feat: forgotten"

new_hooked_repo
push origin main
check_refused 'a push of a repo that uses pre-commit still needs it installed' 'not found'

new_repo
commit 'feat: forgotten'
add file "${ours} HEAD"
commit 'feat: file' -S
path_first="${work}/pre-commit" push origin main
check_refused 'both checks work in a repo with no .pre-commit-config.yaml' "$(short HEAD~1) feat: forgotten" 'file:1'

###
# The list that omz's repos asks for
###
# list_unsigned [REF...] gives the hook the one argument that git never does,
# with REFs of ${repo} as if each was pushed to a new branch. Its output goes to
# ${work}/out.
list_unsigned() {
  local ref
  status=0
  for ref in "$@"; do
    echo "${ref} $(git -C "${repo}" rev-parse "${ref}") ${ref} 0"
  done > "${work}/listed"
  (cd "${repo}" && PATH="${work}/pre-commit:${work}/tools" "${work}/hooks/pre-push" --list-unsigned) \
    < "${work}/listed" > "${work}/out" 2>&1 || status=$?
}

# check_listed NAME LINE... passes when the hook printed the LINEs, in any order,
# and no more, and left the repo's own hooks alone
check_listed() {
  local name="${1}" expected=''
  shift
  [ "$#" -eq 0 ] || expected="$(printf '%s\n' "$@" | sort)"
  if [ "${status}" -ne 0 ] || [ "$(sort "${work}/out")" != "${expected}" ]; then
    fail "${name}: exit status ${status}: $(cat "${work}/out")"
  elif [ -e "${work}/args" ]; then
    fail "${name}: the repo's own hooks ran"
  else
    pass "${name}"
  fi
}

new_hooked_repo
commit 'feat: forgotten'
git -C "${repo}" switch -q -c topic
add file "${ours} HEAD"
commit 'feat: signed' -S
commit 'feat: forgotten too'
list_unsigned main topic
check_listed '--list-unsigned prints the commits that a push would be refused for, and nothing else' \
  "  $(short HEAD) feat: forgotten too (unsigned)" "  $(short HEAD~2) feat: forgotten (unsigned)"

list_unsigned HEAD~3
check_listed 'and nothing when there is none'

list_unsigned
check_listed 'or when it is given no ref'

finish_checks 'pre-push'
