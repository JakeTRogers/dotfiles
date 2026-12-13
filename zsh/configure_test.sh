#!/usr/bin/env bash
# Check the zsh Configure step: the block it writes into the file bash reads at
# login, which hands the shell over to zsh, and the login shell it sets.
#
#   bin/configure_test zsh

set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=bin/configure_harness.sh
source "${here%/*}/bin/configure_harness.sh"

###
# zsh: the hand-off to zsh, in a marked block of ~/.profile
###
# These machines have no ~/.bash_profile and no ~/.bash_login
profile="${home}/.profile"
handoff_start='# >>> dotfiles zsh >>>'
handoff_end='# <<< dotfiles zsh <<<'

# A machine with no ~/.profile gets one that holds the block and nothing
# else. The checks below expect the block as this run wrote it.
new_home
configure zsh
block=()
[ ! -f "${profile}" ] || mapfile -t block < "${profile}"
if [ "${status}" -ne 0 ]; then
  fail "zsh failed on a machine with no ~/.profile: exit status ${status}: $(cat "${work}/out")"
elif [ "${#block[@]}" -lt 3 ] || [ "${block[0]}" != "${handoff_start}" ] ||
  [ "${block[${#block[@]} - 1]}" != "${handoff_end}" ] ||
  [ "$(grep -cxF -e "${handoff_start}" -e "${handoff_end}" "${profile}")" -ne 2 ]; then
  fail "zsh did not create ~/.profile as one marked block: $(cat "${profile}" 2>&1)"
elif ! grep -q 'exec zsh' "${profile}"; then
  fail "the block zsh wrote does not start zsh: $(cat "${profile}")"
else
  pass 'zsh creates a missing ~/.profile that holds only its marked block'
fi

# Before the block had markers, every run replaced the whole file
new_home
printf '%s\n' '# my own lines' 'export KEEP_ME=1' > "${profile}"
configure zsh
check_file 'zsh adds its block after the lines ~/.profile already holds' "${profile}" \
  '# my own lines' 'export KEEP_ME=1' '' "${block[@]}"
touch -d '2001-01-01 00:00:00' "${profile}"
written="$(stat -c '%Y' "${profile}")"
configure zsh
check_file 'zsh writes its block once, however often it runs' "${profile}" \
  '# my own lines' 'export KEEP_ME=1' '' "${block[@]}"
if [ "$(stat -c '%Y' "${profile}")" = "${written}" ]; then
  pass 'zsh does not write a ~/.profile that already holds its block'
else
  fail 'zsh wrote a ~/.profile that already held its block'
fi

# A Re-run brings the block to what the Checkout holds, where it stands
new_home
printf '%s\n' 'before=kept' "${handoff_start}" 'a line from an earlier Checkout' "${handoff_end}" 'after=kept' > "${profile}"
configure zsh
check_file 'zsh replaces only the lines between its markers' "${profile}" \
  'before=kept' "${block[@]}" 'after=kept'

new_home
printf 'export KEEP_ME=1' > "${profile}"
configure zsh
check_file 'zsh keeps a last line that does not end in a newline' "${profile}" \
  'export KEEP_ME=1' '' "${block[@]}"

# The file is written in place, so a link stays a link and the mode stays
new_home
printf '%s\n' 'export KEEP_ME=1' > "${home}/own_profile"
chmod 600 "${home}/own_profile"
ln -s own_profile "${profile}"
configure zsh
check_file 'zsh writes through a ~/.profile that is a symlink' "${home}/own_profile" \
  'export KEEP_ME=1' '' "${block[@]}"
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
check_file 'zsh replaces the unmarked lines an earlier Checkout wrote with its block' "${profile}" "${block[@]}"

new_home
printf '%s\n' "${unmarked[@]}" 'export ADDED_LATER=1' > "${profile}"
configure zsh
check_file 'zsh keeps the lines added after the unmarked ones' "${profile}" \
  'export ADDED_LATER=1' '' "${block[@]}"

# Only the whole of what an earlier Checkout wrote is taken for its own
new_home
printf '%s\n' "${unmarked[@]:0:8}" > "${profile}"
configure zsh
check_file 'zsh keeps unmarked lines that are not all of what an earlier Checkout wrote' "${profile}" \
  "${unmarked[@]:0:8}" '' "${block[@]}"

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
check_file 'zsh adds its block to a ~/.bash_profile' "${bash_profile}" \
  '# .bash_profile' 'export KEEP_ME=1' '' "${block[@]}"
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
check_file 'zsh adds its block to a ~/.bash_login' "${bash_login}" 'export KEEP_ME=1' '' "${block[@]}"
check_file 'zsh adds no block to a ~/.profile next to a ~/.bash_login' "${profile}" 'export KEEP_ME=2'
check_bash_login 'a bash login becomes zsh on a machine with a ~/.bash_login'

new_home
printf '%s\n' 'export KEEP_ME=1' > "${bash_profile}"
printf '%s\n' 'export KEEP_ME=2' > "${bash_login}"
configure zsh
check_file 'zsh adds its block to ~/.bash_profile, which bash reads before ~/.bash_login' "${bash_profile}" \
  'export KEEP_ME=1' '' "${block[@]}"
check_file 'zsh adds no block to a ~/.bash_login next to a ~/.bash_profile' "${bash_login}" 'export KEEP_ME=2'

# A machine that got a ~/.bash_profile after a run wrote the block to
# ~/.profile: the block moves, so that a Re-run keeps the one copy up to date
new_home
printf '%s\n' 'export KEEP_ME=1' > "${bash_profile}"
printf '%s\n' 'before=kept' "${handoff_start}" 'a line from an earlier Checkout' "${handoff_end}" 'after=kept' > "${profile}"
configure zsh
check_file 'zsh adds its block to a ~/.bash_profile made after an earlier run' "${bash_profile}" \
  'export KEEP_ME=1' '' "${block[@]}"
check_file 'zsh takes its block out of the ~/.profile bash no longer reads' "${profile}" 'before=kept' 'after=kept'

# Two of the files may be one, through a link either way. Taking the block out
# of the second name would take it out of the file bash reads.
new_home
printf '%s\n' 'export KEEP_ME=1' > "${profile}"
ln -s .profile "${bash_profile}"
configure zsh
check_file 'zsh keeps its block in a ~/.profile that ~/.bash_profile links to' "${profile}" 'export KEEP_ME=1' '' "${block[@]}"
check_bash_login 'a bash login becomes zsh on a machine whose ~/.bash_profile links to ~/.profile'
configure zsh
check_file 'zsh keeps that block on a Re-run' "${profile}" 'export KEEP_ME=1' '' "${block[@]}"

new_home
printf '%s\n' 'export KEEP_ME=1' > "${bash_profile}"
ln -s .bash_profile "${profile}"
configure zsh
check_file 'zsh keeps its block in a ~/.bash_profile that ~/.profile links to' "${bash_profile}" 'export KEEP_ME=1' '' "${block[@]}"

# bash finds no file through a link to a missing ~/.profile until the run
# creates it
new_home
ln -s .profile "${bash_profile}"
configure zsh
check_file 'zsh keeps its block in a ~/.profile it created, which ~/.bash_profile links to' "${profile}" "${block[@]}"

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
