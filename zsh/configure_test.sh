#!/usr/bin/env bash
# Check the zsh Configure step: the two blocks it writes into the file bash
# reads at login, one that hands the shell over to zsh and one that gives an
# Agent shell its settings, and the login shell it sets.
#
#   bin/configure_test zsh

set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=bin/configure_harness.sh
source "${here%/*}/bin/configure_harness.sh"

###
# zsh: the hand-off to zsh and the Agent shell settings, in marked blocks of ~/.profile
###
# These machines have no ~/.bash_profile and no ~/.bash_login
profile="${home}/.profile"
handoff_start='# >>> dotfiles zsh >>>'
handoff_end='# <<< dotfiles zsh <<<'
agent_start='# >>> dotfiles agent shell >>>'
agent_end='# <<< dotfiles agent shell <<<'

# marked START END FILE prints the lines of FILE from the line START to the
# line END
marked() {
  awk -v start="${1}" -v end="${2}" '$0 == start { on = 1 } on { print } $0 == end { on = 0 }' "${3}"
}

# A machine with no ~/.profile gets one that holds the two blocks, an empty
# line between them, and nothing else. The checks below expect the blocks as
# this run wrote them.
new_home
configure zsh
handoff_block=() agent_block=()
if [ -f "${profile}" ]; then
  mapfile -t handoff_block < <(marked "${handoff_start}" "${handoff_end}" "${profile}")
  mapfile -t agent_block < <(marked "${agent_start}" "${agent_end}" "${profile}")
fi
blocks=("${handoff_block[@]}" '' "${agent_block[@]}")
if [ "${status}" -ne 0 ]; then
  fail "zsh failed on a machine with no ~/.profile: exit status ${status}: $(cat "${work}/out")"
elif [ "${#handoff_block[@]}" -lt 3 ] || [ "${#agent_block[@]}" -lt 3 ] ||
  ! printf '%s\n' "${blocks[@]}" | cmp -s - "${profile}" ||
  [ "$(grep -cxF -e "${handoff_start}" -e "${handoff_end}" -e "${agent_start}" -e "${agent_end}" "${profile}")" -ne 4 ]; then
  fail "zsh did not create ~/.profile as two marked blocks: $(cat "${profile}" 2>&1)"
elif ! grep -q 'exec zsh' <<< "${handoff_block[*]}"; then
  fail "the hand-off block zsh wrote does not start zsh: $(cat "${profile}")"
else
  pass 'zsh creates a missing ~/.profile that holds only its two marked blocks'
fi

# Before the block had markers, every run replaced the whole file
new_home
printf '%s\n' '# my own lines' 'export KEEP_ME=1' > "${profile}"
configure zsh
check_file 'zsh adds its blocks after the lines ~/.profile already holds' "${profile}" \
  '# my own lines' 'export KEEP_ME=1' '' "${blocks[@]}"
touch -d '2001-01-01 00:00:00' "${profile}"
written="$(stat -c '%Y' "${profile}")"
configure zsh
check_file 'zsh writes its blocks once, however often it runs' "${profile}" \
  '# my own lines' 'export KEEP_ME=1' '' "${blocks[@]}"
if [ "$(stat -c '%Y' "${profile}")" = "${written}" ]; then
  pass 'zsh does not write a ~/.profile that already holds its blocks'
else
  fail 'zsh wrote a ~/.profile that already held its blocks'
fi

# A Re-run brings the block to what the Checkout holds, where it stands
new_home
printf '%s\n' 'before=kept' "${handoff_start}" 'a line from an earlier Checkout' "${handoff_end}" 'after=kept' > "${profile}"
configure zsh
check_file 'zsh replaces only the lines between the markers of its hand-off block' "${profile}" \
  'before=kept' "${handoff_block[@]}" 'after=kept' '' "${agent_block[@]}"

new_home
printf 'export KEEP_ME=1' > "${profile}"
configure zsh
check_file 'zsh keeps a last line that does not end in a newline' "${profile}" \
  'export KEEP_ME=1' '' "${blocks[@]}"

# The file is written in place, so a link stays a link and the mode stays
new_home
printf '%s\n' 'export KEEP_ME=1' > "${home}/own_profile"
chmod 600 "${home}/own_profile"
ln -s own_profile "${profile}"
configure zsh
check_file 'zsh writes through a ~/.profile that is a symlink' "${home}/own_profile" \
  'export KEEP_ME=1' '' "${blocks[@]}"
if [ -L "${profile}" ] && [ "$(stat -c '%a' "${home}/own_profile")" = 600 ]; then
  pass 'zsh keeps the symlink at ~/.profile and the mode of its file'
else
  fail "zsh replaced the symlink at ~/.profile or changed the mode of its file: $(ls -l "${home}")"
fi

# Markers that do not pair up do not say which lines are the block's, and
# taking every line after a start marker for the block would delete the
# user's own
check_unpaired() {
  local name="${1}"
  shift
  new_home
  printf '%s\n' "$@" > "${profile}"
  cp "${profile}" "${work}/before"
  configure zsh
  check_kept "${name}" "${profile}" "${profile}"
}
check_unpaired 'zsh leaves a ~/.profile alone whose start marker has no end marker' \
  'before=kept' "${handoff_start}" 'after=kept'
check_unpaired 'zsh leaves a ~/.profile alone whose end marker has no start marker' \
  'before=kept' "${handoff_end}" 'after=kept'
check_unpaired 'zsh leaves a ~/.profile alone that holds two marked blocks' \
  "${handoff_start}" "${handoff_end}" 'between=kept' "${handoff_start}" "${handoff_end}"

# What every run wrote as the whole of ~/.profile before the block had
# markers. A machine set up by an earlier Checkout has these lines at the top
# of the file, and they would run before the block.
mapfile -t unmarked <<'UNMARKED'
# override shell assignment
if [ -z "${NOZSH}" ] && [ $TERM = "xterm" -o $TERM = "xterm-256color" -o $TERM = "screen" ] && type zsh &> /dev/null; then
  export SHELL=$(which zsh)
  if [[ -o login ]]; then
    exec zsh -l
  else
    exec zsh
  fi
fi
UNMARKED
new_home
printf '%s\n' "${unmarked[@]}" > "${profile}"
configure zsh
check_file 'zsh replaces the unmarked lines an earlier Checkout wrote with its blocks' "${profile}" "${blocks[@]}"

new_home
printf '%s\n' "${unmarked[@]}" 'export ADDED_LATER=1' > "${profile}"
configure zsh
check_file 'zsh keeps the lines added after the unmarked ones' "${profile}" \
  'export ADDED_LATER=1' '' "${blocks[@]}"

# Only the whole of what an earlier Checkout wrote is taken for its own
new_home
printf '%s\n' "${unmarked[@]:0:8}" > "${profile}"
configure zsh
check_file 'zsh keeps unmarked lines that are not all of what an earlier Checkout wrote' "${profile}" \
  "${unmarked[@]:0:8}" '' "${blocks[@]}"

###
# zsh: what the hand-off does in the shells that read it
###
# sh and bash read the file, never zsh, and sh is dash on Debian and Ubuntu.
# A stand-in zsh says how it was started, in place of taking over the shell.
zsh_bin="${work}/zsh_bin"
mkdir "${zsh_bin}" "${work}/no_zsh_bin"
cat > "${zsh_bin}/zsh" <<'EOF'
#!/bin/sh
echo "zsh started with $* and SHELL=${SHELL}"
EOF
chmod +x "${zsh_bin}/zsh"
in_zsh="zsh started with -l and SHELL=${zsh_bin}/zsh"

new_home
configure zsh

# read_handoff SHELL OPTIONS PATH [NAME=VALUE]... starts SHELL with OPTIONS,
# PATH and each NAME=VALUE as its whole environment, and has it read
# ~/.profile and then say that it is still the same shell. What it prints goes
# to ${work}/read.out and its errors to ${work}/read.err. ${work}/plain.err
# gets the errors of the same start without the file, since bash complains
# of an interactive start that has no terminal.
read_handoff() {
  local shell="${1}" options="${2}" path="${3}"
  local -a words
  shift 3
  read -r -a words <<< "${shell}"
  words[0]="$(command -v "${words[0]}")"
  # shellcheck disable=SC2016  # the shell that is started expands HOME
  env -i HOME="${home}" PATH="${path}" "$@" "${words[@]}" "${options}" \
    '. "${HOME}/.profile"; echo still the same shell' < /dev/null > "${work}/read.out" 2> "${work}/read.err" || true
  env -i HOME="${home}" PATH="${path}" "$@" "${words[@]}" "${options}" \
    'echo still the same shell' < /dev/null > /dev/null 2> "${work}/plain.err" || true
}

# check_handoff NAME PRINTED passes when the last read_handoff printed exactly
# PRINTED, and reading the file added no error
check_handoff() {
  local name="${1}" printed="${2}"
  if [ "$(cat "${work}/read.out")" != "${printed}" ]; then
    fail "${name}: printed $(cat "${work}/read.out" "${work}/read.err")"
  elif ! cmp -s "${work}/read.err" "${work}/plain.err"; then
    fail "${name}: reading the file gave the error $(cat "${work}/read.err")"
  else
    pass "${name}"
  fi
}

for shell in sh dash 'bash --norc'; do
  command -v "${shell%% *}" > /dev/null || continue
  for term in xterm xterm-256color screen; do
    read_handoff "${shell}" -ic "${zsh_bin}" "TERM=${term}"
    check_handoff "${shell}: an interactive shell on ${term} becomes a login zsh" "${in_zsh}"
  done
  # Before, sh ran the whole test in the background and always went on to zsh
  read_handoff "${shell}" -ic "${zsh_bin}" TERM=xterm NOZSH=1
  check_handoff "${shell}: NOZSH keeps the shell" 'still the same shell'
  read_handoff "${shell}" -ic "${zsh_bin}" TERM=dumb
  check_handoff "${shell}: a terminal that is not xterm or screen keeps the shell" 'still the same shell'
  read_handoff "${shell}" -ic "${zsh_bin}"
  check_handoff "${shell}: a shell with no TERM keeps the shell, with no error" 'still the same shell'
  read_handoff "${shell}" -ic "${work}/no_zsh_bin" TERM=xterm
  check_handoff "${shell}: a machine with no zsh keeps the shell, with no error" 'still the same shell'
  # Such as a session script that reads ~/.profile
  read_handoff "${shell}" -c "${zsh_bin}" TERM=xterm
  check_handoff "${shell}: a shell that is not interactive keeps the shell" 'still the same shell'
done

###
# zsh: the hand-off goes into the file a bash login shell reads
###
# bash reads only the first of ~/.bash_profile, ~/.bash_login and ~/.profile
# that it finds. The RHEL family gives every account a ~/.bash_profile, so
# there the block did nothing in ~/.profile.
bash_profile="${home}/.bash_profile"
bash_login="${home}/.bash_login"

# check_bash_login NAME passes when a bash login shell in HOME as it is, one
# that is interactive on xterm, becomes a login zsh. bash reads /etc/profile
# first, which may print lines of its own, and which sets PATH afresh on Debian
# and openSUSE. A stand-in would be lost there, so this is the machine's own
# zsh, which says so from ~/.zlogin, a file that only a login zsh reads. The
# scripts of /etc/profile run programs such as find, so they get the caller's
# PATH: where one is missing, Fedora's command_not_found_handle asks on the
# terminal whether to install it. SHELL starts as bash, as a login sets it.
check_bash_login() {
  local name="${1}" printed
  # shellcheck disable=SC2016  # the zsh that is started expands SHELL
  echo 'echo "login zsh started with SHELL=${SHELL}"' > "${home}/.zlogin"
  printed="$(env -i HOME="${home}" PATH="${PATH}" TERM=xterm SHELL="$(command -v bash)" "$(command -v bash)" -lic \
    'echo still the same shell' < /dev/null 2> /dev/null || true)"
  if grep -qx -- 'login zsh started with SHELL=/.*/zsh' <<< "${printed}" &&
    ! grep -qxF 'still the same shell' <<< "${printed}"; then
    pass "${name}"
  else
    fail "${name}: printed ${printed}"
  fi
}

new_home
configure zsh
check_bash_login 'a bash login becomes zsh on a machine with only ~/.profile'

new_home
printf '%s\n' '# .bash_profile' 'export KEEP_ME=1' > "${bash_profile}"
configure zsh
check_file 'zsh adds its blocks to a ~/.bash_profile' "${bash_profile}" \
  '# .bash_profile' 'export KEEP_ME=1' '' "${blocks[@]}"
if [ -e "${profile}" ]; then
  fail "zsh created ~/.profile next to a ~/.bash_profile: $(cat "${profile}")"
else
  pass 'zsh creates no ~/.profile next to a ~/.bash_profile'
fi
check_bash_login 'a bash login becomes zsh on a machine with a ~/.bash_profile'

new_home
printf '%s\n' 'export KEEP_ME=1' > "${bash_login}"
printf '%s\n' 'export KEEP_ME=2' > "${profile}"
configure zsh
check_file 'zsh adds its blocks to a ~/.bash_login' "${bash_login}" 'export KEEP_ME=1' '' "${blocks[@]}"
check_file 'zsh adds no block to a ~/.profile next to a ~/.bash_login' "${profile}" 'export KEEP_ME=2'
check_bash_login 'a bash login becomes zsh on a machine with a ~/.bash_login'

new_home
printf '%s\n' 'export KEEP_ME=1' > "${bash_profile}"
printf '%s\n' 'export KEEP_ME=2' > "${bash_login}"
configure zsh
check_file 'zsh adds its blocks to ~/.bash_profile, which bash reads before ~/.bash_login' "${bash_profile}" \
  'export KEEP_ME=1' '' "${blocks[@]}"
check_file 'zsh adds no block to a ~/.bash_login next to a ~/.bash_profile' "${bash_login}" 'export KEEP_ME=2'

# A machine that got a ~/.bash_profile after a run wrote the block to
# ~/.profile: the block moves, so that a Re-run keeps the one copy up to date
new_home
printf '%s\n' 'export KEEP_ME=1' > "${bash_profile}"
printf '%s\n' 'before=kept' "${handoff_start}" 'a line from an earlier Checkout' "${handoff_end}" 'after=kept' > "${profile}"
configure zsh
check_file 'zsh adds its blocks to a ~/.bash_profile made after an earlier run' "${bash_profile}" \
  'export KEEP_ME=1' '' "${blocks[@]}"
check_file 'zsh takes its hand-off block out of the ~/.profile bash no longer reads' "${profile}" 'before=kept' 'after=kept'

# Two of the files may be one, through a link either way. Taking the block out
# of the second name would take it out of the file bash reads.
new_home
printf '%s\n' 'export KEEP_ME=1' > "${profile}"
ln -s .profile "${bash_profile}"
configure zsh
check_file 'zsh keeps its blocks in a ~/.profile that ~/.bash_profile links to' "${profile}" 'export KEEP_ME=1' '' "${blocks[@]}"
check_bash_login 'a bash login becomes zsh on a machine whose ~/.bash_profile links to ~/.profile'
configure zsh
check_file 'zsh keeps those blocks on a Re-run' "${profile}" 'export KEEP_ME=1' '' "${blocks[@]}"

new_home
printf '%s\n' 'export KEEP_ME=1' > "${bash_profile}"
ln -s .bash_profile "${profile}"
configure zsh
check_file 'zsh keeps its blocks in a ~/.bash_profile that ~/.profile links to' "${bash_profile}" 'export KEEP_ME=1' '' "${blocks[@]}"

# bash finds no file through a link to a missing ~/.profile until the run
# creates it
new_home
ln -s .profile "${bash_profile}"
configure zsh
check_file 'zsh keeps its blocks in a ~/.profile it created, which ~/.bash_profile links to' "${profile}" "${blocks[@]}"

# The RHEL family machines an earlier Checkout set up: ~/.profile holds only
# its unmarked lines, which sh would still run
new_home
printf '%s\n' 'export KEEP_ME=1' > "${bash_profile}"
printf '%s\n' "${unmarked[@]}" 'export ADDED_LATER=1' > "${profile}"
configure zsh
check_file 'zsh takes the unmarked lines out of a ~/.profile next to a ~/.bash_profile' "${profile}" 'export ADDED_LATER=1'

new_home
printf '%s\n' 'export KEEP_ME=1' > "${bash_profile}"
printf '%s\n' 'before=kept' "${handoff_start}" 'after=kept' > "${profile}"
cp "${profile}" "${work}/before"
configure zsh
check_kept 'zsh leaves a ~/.profile alone whose markers do not pair up, next to a ~/.bash_profile' "${profile}" "${profile}"

###
# zsh: the Agent shell settings, which a login shell reads
###
# VS Code Copilot runs its commands in bash, which never reads zshrc. Its
# runtime, which has AI_AGENT set, starts one bash login shell, which is not
# interactive, and adds what that shell exports to every command.
sign_repo="${work}/sign_repo"
git init -q "${sign_repo}"
git -C "${sign_repo}" config commit.gpgsign true

# agent_login SHELL [NAME=VALUE]... starts SHELL as such a login shell, with
# each NAME=VALUE in its environment, in a repo whose own config signs. It
# prints the Agent shell variables that SHELL exports, then commit.gpgsign
# and push.default as git reads them there, one per line. bash reads
# /etc/profile first, which may print lines of its own.
agent_login() {
  local shell="${1}"
  shift
  # shellcheck disable=SC2016  # the shell that is started expands these
  (cd "${sign_repo}" && env -i HOME="${home}" PATH="${PATH}" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null "$@" \
    "$(command -v "${shell}")" -lc 'env; echo "commit.gpgsign=$(git config commit.gpgsign)"
      echo "push.default=$(git config push.default)"' < /dev/null 2> /dev/null) |
    grep -E '^(GIT_PAGER|GH_PAGER|GIT_CONFIG_(COUNT|KEY_[0-9]+|VALUE_[0-9]+)|commit\.gpgsign|push\.default)=' | LC_ALL=C sort
}

# check_agent_login NAME PRINTED SHELL [NAME=VALUE]... passes when
# agent_login SHELL [NAME=VALUE]... prints the lines in PRINTED
check_agent_login() {
  local name="${1}" printed="${2}"
  shift 2
  if [ "$(agent_login "$@")" = "${printed}" ]; then
    pass "${name}"
  else
    fail "${name}: printed $(agent_login "$@")"
  fi
}

unsigned="$(printf '%s\n' GH_PAGER=cat GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=commit.gpgsign GIT_CONFIG_VALUE_0=false \
  GIT_PAGER=cat commit.gpgsign=false push.default=)"
signed="$(printf '%s\n' commit.gpgsign=true push.default=)"
new_home
configure zsh
# sh is dash on Debian and Ubuntu, and bash elsewhere
for shell in bash sh dash; do
  command -v "${shell}" > /dev/null || continue
  check_agent_login "${shell}: a login with AI_AGENT set makes commits unsigned and turns the pagers off" "${unsigned}" \
    "${shell}" AI_AGENT=test
  check_agent_login "${shell}: a login without AI_AGENT leaves signing and the pagers alone" "${signed}" "${shell}"
  check_agent_login "${shell}: a login with AI_AGENT empty leaves signing and the pagers alone" "${signed}" \
    "${shell}" AI_AGENT=
done

# The pair goes after the pairs the login inherits, which stay. git reads the
# count as decimal, so 01 is 1. A pair for commit.gpgsign, in any letter case,
# is there already, from a parent Agent shell, Claude Code's settings or ccm,
# and a count that is not a number, which git rejects, is left as it is.
inherited=(GIT_CONFIG_KEY_0=push.default GIT_CONFIG_VALUE_0=nothing)
appended="$(printf '%s\n' GH_PAGER=cat GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=push.default GIT_CONFIG_KEY_1=commit.gpgsign \
  GIT_CONFIG_VALUE_0=nothing GIT_CONFIG_VALUE_1=false GIT_PAGER=cat commit.gpgsign=false push.default=nothing)"
check_agent_login 'a login with AI_AGENT set adds its pair after the ones it inherits' "${appended}" \
  bash AI_AGENT=test GIT_CONFIG_COUNT=1 "${inherited[@]}"
check_agent_login 'a login with AI_AGENT set reads an inherited count of 01 as 1' "${appended}" \
  bash AI_AGENT=test GIT_CONFIG_COUNT=01 "${inherited[@]}"
for key in commit.gpgsign COMMIT.GPGSIGN; do
  check_agent_login "a login with AI_AGENT set adds no pair to an inherited ${key} pair" "${appended/=commit.gpgsign/=${key}}" \
    bash AI_AGENT=test GIT_CONFIG_COUNT=2 "${inherited[@]}" "GIT_CONFIG_KEY_1=${key}" GIT_CONFIG_VALUE_1=false
done
check_agent_login 'a login with AI_AGENT set leaves a count that is not a number alone' \
  "$(printf '%s\n' GH_PAGER=cat GIT_CONFIG_COUNT=x GIT_PAGER=cat commit.gpgsign= push.default=)" \
  bash AI_AGENT=test GIT_CONFIG_COUNT=x

# The block goes into the file the hand-off goes into, the one bash reads
new_home
printf '%s\n' 'export KEEP_ME=1' > "${bash_profile}"
configure zsh
check_agent_login 'bash: a login with AI_AGENT set gets the settings on a machine with a ~/.bash_profile' "${unsigned}" \
  bash AI_AGENT=test

# A Re-run brings the block to what the Checkout holds, where it stands
new_home
printf '%s\n' 'before=kept' "${agent_start}" 'a line from an earlier Checkout' "${agent_end}" 'after=kept' > "${profile}"
configure zsh
check_file 'zsh replaces only the lines between the markers of its Agent shell block' "${profile}" \
  'before=kept' "${agent_block[@]}" 'after=kept' '' "${handoff_block[@]}"

new_home
printf '%s\n' 'export KEEP_ME=1' > "${bash_profile}"
printf '%s\n' 'before=kept' "${agent_start}" 'a line from an earlier Checkout' "${agent_end}" 'after=kept' > "${profile}"
configure zsh
check_file 'zsh takes its Agent shell block out of the ~/.profile bash no longer reads' "${profile}" 'before=kept' 'after=kept'

check_unpaired 'zsh leaves a ~/.profile alone whose Agent shell start marker has no end marker' \
  'before=kept' "${agent_start}" 'after=kept'
check_unpaired 'zsh leaves a ~/.profile alone whose Agent shell end marker has no start marker' \
  'before=kept' "${agent_end}" 'after=kept'
check_unpaired 'zsh leaves a ~/.profile alone whose Agent shell block is inside its hand-off block' \
  "${handoff_start}" "${agent_start}" "${agent_end}" "${handoff_end}"

# The block names the Checkout's file in quotes, whatever its path holds
quoted_checkout="${work}/a 'quoted' Checkout"
mkdir -p "${quoted_checkout}/zsh"
cp "${repo}/zsh/agent_shell.sh" "${quoted_checkout}/zsh"
new_home
checkout="${quoted_checkout}" configure zsh
check_agent_login 'bash: a login with AI_AGENT set gets the settings from a Checkout whose path needs quotes' "${unsigned}" \
  bash AI_AGENT=test

# A Checkout that moved leaves the block naming a file that is gone, which
# must not stop the login or print on it
new_home
checkout="${work}/moved" configure zsh
for shell in bash sh dash; do
  command -v "${shell}" > /dev/null || continue
  # shellcheck disable=SC2016  # the shell that is started expands HOME
  printed="$(env -i HOME="${home}" PATH="${PATH}" AI_AGENT=test "$(command -v "${shell}")" -c \
    '. "${HOME}/.profile"; echo "${GIT_PAGER-unset} ${GIT_CONFIG_COUNT-unset}"' < /dev/null 2>&1 || true)"
  if [ "${printed}" = 'unset unset' ]; then
    pass "${shell}: the Agent shell block does nothing, silently, when the Checkout's file is missing"
  else
    fail "${shell}: the Agent shell block with the Checkout's file missing printed ${printed}"
  fi
done

###
# zsh: the login shell
###
# The step changes the login shell with chsh, through $elevate, of an account
# whose login shell is not zsh, and says so once chsh succeeds. root stands in
# for that account, and the stand-in chsh is there only to be found.
printf '#!/bin/sh\necho root\n' > "${bin}/whoami"
printf '#!/bin/sh\nexit 1\n' > "${bin}/chsh"
chmod +x "${bin}/whoami" "${bin}/chsh"
new_home
configure zsh
if [ "$(awk -F: '$1 == "root" { print $NF }' /etc/passwd)" = "$(command -v zsh)" ]; then
  check_output "zsh says the login shell is already zsh" '🟢 the login shell is already zsh'
elif [ "$(cat "${elevate_log}" 2> /dev/null)" != "chsh -s $(command -v zsh) root" ]; then
  fail "zsh ran with \$elevate: $(cat "${elevate_log}" 2> /dev/null), not chsh -s $(command -v zsh) root"
else
  check_output 'zsh says it changed the login shell once chsh succeeds' '🟢 changed the login shell to zsh for root'
fi

finish_checks 'zsh Configure step'
