#!/usr/bin/env bash
# Check the getRelease Configure step: the binaries it moves into ~/.local/bin,
# the old copies it removes, the owner it adds to the ones getRelease trusts,
# and the getRelease that no history records, which it installs again. That one
# also checks the Install step, with a stand-in for what it downloads.
#
#   bin/configure_test getRelease

set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=bin/configure_harness.sh
source "${here%/*}/bin/configure_harness.sh"

###
# getRelease: the old copies it removes with $elevate
###
# A stand-in getRelease answers what the step asks of it. Its history is
# ${work}/history.json, which records the stand-in itself until a check says
# otherwise, so the step neither installs nor upgrades getRelease. relocate
# prints the report in ${work}/report.json, both in the layout of getRelease's
# own JSON. config set writes the value to a file named for its key in
# ${work}/config, replacing the one there, as getRelease does. config get
# prints the trusted owners in ${work}/trusted, or the one in
# GETRELEASE_TRUSTEDOWNERS, which getRelease puts before them.

# new_getrelease VERSION FILE writes that stand-in, of VERSION, to FILE
new_getrelease() {
  cat > "${2}" <<EOF
#!/bin/sh
case "\${1} \${2:-}" in
  'version '*) echo 'getRelease ${1} (linux/amd64)' ;;
  'history list') cat "${work}/history.json" ;;
  'history path') echo "${home}/.local/share/getRelease/history.json" ;;
  'relocate '*) cat "${work}/report.json" ;;
  'config get')
    if [ -n "\${GETRELEASE_TRUSTEDOWNERS:-}" ]; then echo "- \${GETRELEASE_TRUSTEDOWNERS}"; else cat "${work}/trusted"; fi
    ;;
  'config set') mkdir -p "${work}/config" && printf '%s\n' "\${4}" > "${work}/config/\${3}" ;;
  *) echo "the stand-in getRelease has no answer for: \$*" >&2; exit 1 ;;
esac
EOF
  chmod +x "${2}"
}
new_getrelease 2.1.0 "${bin}/getRelease"
echo '[]' > "${work}/trusted"

# history_records PATH... gives the stand-in getRelease a history that
# records one binary at each PATH, or none
history_records() {
  local path separator=''
  if [ "$#" -eq 0 ]; then
    echo '[]' > "${work}/history.json"
    return
  fi
  {
    printf '['
    for path in "$@"; do
      printf '%s\n  {\n    "binaries": [\n      {\n        "installPath": "%s"\n      }\n    ]\n  }' "${separator}" "${path}"
      separator=','
    done
    printf '\n]\n'
  } > "${work}/history.json"
}
history_records "${bin}/getRelease"

# relocate_report FROM... writes the report of a relocate that moved one
# binary from each FROM into ~/.local/bin and could not remove the old copy
relocate_report() {
  local from separator=''
  {
    printf '{\n  "dryRun": false,\n  "installDir": "%s",\n  "installDirUpdated": true,\n  "binaries": [' "${home}/.local/bin"
    for from in "$@"; do
      printf '%s\n    {\n      "package": "example/tool",\n      "binary": "tool",\n      "from": "%s",\n' "${separator}" "${from}"
      printf '      "to": "%s",\n      "status": "remove-failed",\n' "${home}/.local/bin/tool"
      printf '      "error": "remove %s: permission denied",\n      "hint": "sudo rm %s"\n    }' "${from}" "${from}"
      separator=','
    done
    printf '\n  ]\n}\n'
  } > "${work}/report.json"
}

# getRelease's earlier installs put binaries in /usr/local/bin with sudo, and
# only there does the step remove one as root
new_home
relocate_report /usr/local/bin/tool
configure getRelease
if [ "${status}" -ne 0 ]; then
  fail "getRelease failed with an old copy in /usr/local/bin: exit status ${status}: $(cat "${work}/out")"
elif [ "$(cat "${elevate_log}" 2> /dev/null)" != 'rm -f -- /usr/local/bin/tool' ]; then
  fail "getRelease ran with \$elevate: $(cat "${elevate_log}" 2> /dev/null), not rm -f -- /usr/local/bin/tool"
elif ! grep -qxF "🟢 getRelease moved example/tool: /usr/local/bin/tool -> ${home}/.local/bin/tool" "${work}/out"; then
  fail "getRelease did not report the move out of /usr/local/bin: $(cat "${work}/out")"
else
  pass "getRelease removes an old copy in /usr/local/bin with \$elevate"
fi

# The path comes from getRelease's history, a file in the home directory, so
# whatever can write there could have any file deleted as root
for from in /etc/example /usr/local/bin/../../etc/example /usr/local/bin/sub/tool /usr/local/bin/.. \
  /usr/local/bin/ /usr/local/bin /usr/local/binary/tool; do
  new_home
  relocate_report "${from}"
  configure getRelease
  if [ -e "${elevate_log}" ]; then
    fail "getRelease ran with \$elevate for an old copy at ${from}: $(cat "${elevate_log}")"
  elif [ "${status}" -eq 0 ]; then
    fail "getRelease reported success with an old copy left at ${from}: $(cat "${work}/out")"
  elif ! grep -qF "but could not remove the old copy; remove it yourself: sudo rm ${from}" "${work}/out" ||
    ! grep -q '^🔴 .* old copies remain' "${work}/out"; then
    fail "getRelease did not say how to remove the old copy at ${from}: $(cat "${work}/out")"
  else
    pass "getRelease leaves an old copy at ${from} to the user and fails"
  fi
done

new_home
relocate_report /etc/example /usr/local/bin/tool
configure getRelease
if [ "$(cat "${elevate_log}" 2> /dev/null)" = 'rm -f -- /usr/local/bin/tool' ] && [ "${status}" -ne 0 ]; then
  pass 'getRelease removes only the old copy in /usr/local/bin of two, and fails'
else
  fail "getRelease with two old copies exited ${status} and ran with \$elevate: $(cat "${elevate_log}" 2> /dev/null)"
fi

###
# getRelease: the line it prints for each binary relocate reports
###
# relocate_status_report STATUS TO ERROR UPDATED writes the report of a
# relocate that gave its one binary, from /usr/local/bin/tool, STATUS, TO and
# ERROR, and set installDir when UPDATED is true
relocate_status_report() {
  {
    printf '{\n  "dryRun": false,\n  "installDir": "%s",\n  "installDirUpdated": %s,\n  "binaries": [\n' "${home}/.local/bin" "${4}"
    printf '    {\n      "package": "example/tool",\n      "binary": "tool",\n      "from": "/usr/local/bin/tool",\n'
    printf '      "to": "%s",\n      "status": "%s"' "${2}" "${1}"
    if [ -n "${3}" ]; then
      printf ',\n      "error": "%s"' "${3}"
    fi
    printf '\n    }\n  ]\n}\n'
  } > "${work}/report.json"
}

# check_status_line STATUS TO ERROR UPDATED LINE passes when the Configure
# step, given that report, prints LINE for the binary
check_status_line() {
  local reported="${1}" line="${5}"
  new_home
  relocate_status_report "${reported}" "${2}" "${3}" "${4}"
  configure getRelease
  if grep -qxF -- "${line}" "${work}/out"; then
    pass "getRelease prints the line written for a binary relocate reports as ${reported}"
  else
    fail "getRelease did not print '${line}' for a binary relocate reports as ${reported}: $(cat "${work}/out")"
  fi
}

# getRelease 2.0.0 renamed invalid-name to invalid and install-failed to
# failed, and put what failed into the error. 1.7.0 and 1.8.0, which the step
# still accepts, report the old names.
moved_to="${home}/.local/bin/tool"
check_status_line missing "${moved_to}" '' true \
  "⚠️ getRelease skipped example/tool: /usr/local/bin/tool is missing; 'getRelease history prune' removes its record"
check_status_line conflict "${moved_to}" '' false \
  "🔴 getRelease skipped example/tool: conflict, ${moved_to} already exists"
check_status_line invalid '' 'invalid Install-as name ..: not a file name' false \
  '🔴 getRelease skipped example/tool: invalid Install-as name ..: not a file name'
check_status_line invalid-name '' 'invalid install name ..: not a file name' false \
  '🔴 getRelease skipped example/tool: invalid install name ..: not a file name'
check_status_line failed "${moved_to}" "installing ${moved_to}: exit status 1" false \
  "🔴 getRelease failed example/tool: installing ${moved_to}: exit status 1"
check_status_line install-failed "${moved_to}" 'exit status 1' false \
  "🔴 getRelease failed example/tool: installing ${moved_to}: exit status 1"

###
# getRelease: the owner whose releases skip the cooldown
###
# getRelease installs no release younger than its cooldown, which is for other
# people's. The step trusts the maintainer's own and leaves the cooldown as it
# is for the rest. config set replaces the whole list, so the step must give it
# the owners already there too.

# trust_owner_with TRUSTED... runs the step where config get prints each
# TRUSTED on a line of its own
trust_owner_with() {
  printf '%s\n' "$@" > "${work}/trusted"
  new_home
  rm -rf -- "${work}/config"
  relocate_report
  configure getRelease
  echo '[]' > "${work}/trusted"
}

# check_left_alone NAME passes when the last Configure step exited 0 and did
# not set the trusted owners
check_left_alone() {
  if [ "${status}" -ne 0 ]; then
    fail "${1}: exit status ${status}: $(cat "${work}/out")"
  elif [ -e "${work}/config/trustedOwners" ]; then
    fail "${1}: set them to $(cat "${work}/config/trustedOwners")"
  else
    pass "${1}"
  fi
}

trust_owner_with '[]'
check_file 'getRelease trusts the releases of JakeTRogers, and nobody else' "${work}/config/trustedOwners" JakeTRogers
if [ -e "${work}/config/cooldown" ]; then
  fail "getRelease set the cooldown to $(cat "${work}/config/cooldown")"
else
  pass 'getRelease leaves the cooldown as it is'
fi

# YAML puts an owner that looks like a number in quotes
trust_owner_with '- octocat' '- "123"' '- acme.ghe.com/acme'
check_file 'getRelease keeps the owners that it already trusts' "${work}/config/trustedOwners" \
  'octocat,123,acme.ghe.com/acme,JakeTRogers'

# getRelease 1.7.0 prints a list that was written by hand as one string as it is
trust_owner_with 'octocat,cli'
check_file 'getRelease keeps the owners of a list written as one string' "${work}/config/trustedOwners" \
  'octocat,cli,JakeTRogers'

trust_owner_with '- JakeTRogers'
check_left_alone 'getRelease leaves the trusted owners alone when JakeTRogers is the only one'
trust_owner_with '- octocat' '- jaketrogers' '- cli'
check_left_alone 'getRelease leaves the trusted owners alone when JakeTRogers is one of them, in any case'

trust_owner_with '- octocat' '- JakeTRogers-fork'
check_file 'getRelease does not take an owner whose name starts the same for JakeTRogers' "${work}/config/trustedOwners" \
  'octocat,JakeTRogers-fork,JakeTRogers'

# the variable hides the saved owners, which must not be lost, nor its own saved
GETRELEASE_TRUSTEDOWNERS=JakeTRogers trust_owner_with '- octocat'
check_file 'getRelease keeps the saved owners where GETRELEASE_TRUSTEDOWNERS hides them' "${work}/config/trustedOwners" \
  'octocat,JakeTRogers'

# a list that cannot be read must not be replaced
rm -f -- "${work}/trusted"
new_home
rm -rf -- "${work}/config"
relocate_report
configure getRelease
echo '[]' > "${work}/trusted"
if [ "${status}" -eq 0 ]; then
  fail "getRelease went on without the trusted owners it could not read: $(cat "${work}/out")"
elif [ -e "${work}/config/trustedOwners" ]; then
  fail "getRelease replaced trusted owners it could not read with $(cat "${work}/config/trustedOwners")"
else
  pass 'getRelease stops, and sets no trusted owners, when it cannot read them'
fi

###
# getRelease: one that its history does not record
###
# Earlier Install steps did not record getRelease in its history, from which
# getRelease upgrade --all works, so that never moved it. Today's Install step
# has getRelease record itself, and the Configure step runs it for a getRelease
# that is not recorded.
#
# The Install step runs the script that getRelease's latest release attaches.
# The stand-in curl prints a stand-in for that script, or fails, as without a
# network, while ${work}/offline exists. Like the real one, that script has
# getRelease, here 2.4.0, install itself into its installDir with its
# installCommand, where GETRELEASE_INSTALLDIR and GETRELEASE_INSTALLCOMMAND come
# before the saved settings, and record itself. A directory it is given becomes
# the saved installDir. It installs into no directory but ~/.local/bin, and the
# stand-in sudo records its command in ${command_log} before it runs it.
release_script_url='https://github.com/JakeTRogers/getRelease/releases/latest/download/install.sh'
latest='getRelease 2.4.0 (linux/amd64)'
installs_line="🟢 getRelease installs into ${home}/.local/bin without sudo"
sudo_install='sudo install -m 755 {source} {target}'
new_getrelease 2.4.0 "${work}/latest_getRelease"
cat > "${bin}/curl" <<EOF
#!/bin/sh
echo "curl \$*" >> "${command_log}"
if [ -e "${work}/offline" ]; then
  echo 'curl: (6) the stand-in could not resolve github.com' >&2
  exit 6
fi
case " \$* " in
  *' ${release_script_url} '*) cat "${work}/release_script" ;;
  *) echo "the stand-in curl has no answer for: \$*" >&2; exit 22 ;;
esac
EOF
cat > "${bin}/sudo" <<EOF
#!/bin/sh
echo "sudo \$*" >> "${command_log}"
exec "\$@"
EOF
chmod +x "${bin}/curl" "${bin}/sudo"
# The history that the stand-in script leaves behind
history_records "${home}/.local/bin/getRelease"
mv -- "${work}/history.json" "${work}/installed_history.json"
cat > "${work}/release_script" <<EOF
set -eu
if [ "\$#" -gt 0 ]; then
  printf '%s\n' "\${1}" > "${work}/config/installDir"
fi
install_dir="\${GETRELEASE_INSTALLDIR:-\$(cat "${work}/config/installDir")}"
install_command="\${GETRELEASE_INSTALLCOMMAND:-\$(cat "${work}/config/installCommand")}"
if [ "\${install_dir}" != "${home}/.local/bin" ]; then
  echo "the stand-in release installs nothing into \${install_dir}" >&2
  exit 1
fi
mkdir -p "\${install_dir}"
\$(printf '%s\n' "\${install_command}" | sed -e 's|{source}|${work}/latest_getRelease|' -e "s|{target}|\${install_dir}/getRelease|")
cp "${work}/installed_history.json" "${work}/history.json"
EOF

# new_unrecorded VERSION FILE gives the machine a getRelease of VERSION at FILE
# that its history does not record, and saved settings that install binaries
# into /usr/local/bin with sudo
new_unrecorded() {
  new_home
  mkdir -p "${2%/*}" "${work}/config"
  new_getrelease "${1}" "${2}"
  history_records
  printf '%s\n' /usr/local/bin > "${work}/config/installDir"
  printf '%s\n' "${sudo_install}" > "${work}/config/installCommand"
  relocate_report
}

# configure_again runs the step with ~/.local/bin first on PATH, as install.sh
# sets it, in the state the last check left
configure_again() {
  path_first="${home}/.local/bin" configure getRelease
}

# check_installed NAME VERSION passes when the last Configure step ended as
# one that succeeds does, with VERSION in ~/.local/bin, put there without sudo
check_installed() {
  if [ "${status}" -ne 0 ]; then
    fail "${1}: exit status ${status}: $(cat "${work}/out")"
  elif [ "$("${home}/.local/bin/getRelease" version)" != "${2}" ]; then
    fail "${1}: ~/.local/bin holds $("${home}/.local/bin/getRelease" version)"
  elif grep -q '^sudo ' "${command_log}" 2> /dev/null; then
    fail "${1}: ran $(cat "${command_log}")"
  elif [ "$(tail -n 1 "${work}/out")" != "${installs_line}" ]; then
    fail "${1}: did not end with '${installs_line}': $(cat "${work}/out")"
  else
    pass "${1}"
  fi
}

new_unrecorded 2.1.0 "${home}/.local/bin/getRelease"
configure_again
check_installed 'getRelease replaces an unrecorded getRelease in ~/.local/bin with the latest release, without the saved sudo' "${latest}"
configure_again
if [ -e "${command_log}" ]; then
  fail "getRelease installed itself again once its history recorded it: $(cat "${command_log}")"
else
  check_installed 'getRelease does not install itself again once its history records it' "${latest}"
fi

# Without a network a Re-run still finishes, and a later one records getRelease
touch "${work}/offline"
new_unrecorded 2.1.0 "${home}/.local/bin/getRelease"
configure_again
rm -f -- "${work}/offline"
if grep '^⚠️ ' "${work}/out" | grep -F 'could not record itself in its history' > /dev/null; then
  check_installed 'getRelease warns and goes on with an unrecorded getRelease when the Install step fails' 'getRelease 2.1.0 (linux/amd64)'
else
  fail "getRelease did not warn that it could not record itself: exit status ${status}: $(cat "${work}/out")"
fi
configure_again
check_installed 'getRelease replaces the unrecorded getRelease on the next run that reaches GitHub' "${latest}"

# The checks below need a getRelease in /usr/local/bin, where its oldest Install
# step put it, and no check may write there. So they run a copy of both steps
# in which that directory is ${old_bin}.
old_bin="${work}/old_bin"
old_steps="${work}/old_steps"
mkdir -p "${old_steps}/getRelease"
cp "${repo}/getRelease/install.sh" "${old_steps}/getRelease/"
sed "s|/usr/local/bin|${old_bin}|g" "${repo}/getRelease/configure.sh" > "${old_steps}/getRelease/configure.sh"
chmod +x "${old_steps}/getRelease/configure.sh"

# configure_old_bin runs that copy with ~/.local/bin first on PATH, then
# ${old_bin}
configure_old_bin() {
  steps="${old_steps}" path_first="${home}/.local/bin:${old_bin}" configure getRelease
}

# check_left_in_place NAME FILE VERSION passes when the last Configure step
# failed because the Install step did, without a warning that it goes on, and
# left VERSION at FILE, with nothing removed and nothing else installed
check_left_in_place() {
  if [ "${status}" -eq 0 ]; then
    fail "${1}: exit status 0: $(cat "${work}/out")"
  elif ! grep -q '^🔴 getRelease install failed: ' "${work}/out"; then
    fail "${1}: did not say that the Install step failed: $(cat "${work}/out")"
  elif grep -q '^⚠️ ' "${work}/out"; then
    fail "${1}: warned as if it went on: $(cat "${work}/out")"
  elif [ -e "${elevate_log}" ]; then
    fail "${1}: ran with \$elevate: $(cat "${elevate_log}")"
  elif [ "$("${2}" version)" != "${3}" ]; then
    fail "${1}: ${2} holds $("${2}" version)"
  elif [ "${2}" != "${home}/.local/bin/getRelease" ] && [ -e "${home}/.local/bin/getRelease" ]; then
    fail "${1}: ~/.local/bin holds a getRelease"
  else
    pass "${1}"
  fi
}

# A getRelease older than 1.7.0 has no relocate, so the run cannot go on with it
touch "${work}/offline"
new_unrecorded 1.6.0 "${home}/.local/bin/getRelease"
configure_again
check_left_in_place 'getRelease fails, and keeps an unrecorded getRelease too old to relocate, when the Install step fails' \
  "${home}/.local/bin/getRelease" 'getRelease 1.6.0 (linux/amd64)'
new_unrecorded 2.1.0 "${old_bin}/getRelease"
configure_old_bin
check_left_in_place 'getRelease fails, and keeps the unrecorded getRelease in /usr/local/bin, when the Install step fails' \
  "${old_bin}/getRelease" 'getRelease 2.1.0 (linux/amd64)'

# A 🔴 line goes to stderr, which the checks above do not tell from stdout
new_unrecorded 1.6.0 "${home}/.local/bin/getRelease"
split_streams=yes configure_again
if grep -qF '🔴' "${work}/out"; then
  fail "getRelease printed a 🔴 line on stdout when the Install step failed: $(cat "${work}/out")"
elif ! grep -qxF "🔴 getRelease install failed: could not run ${release_script_url}" "${work}/err"; then
  fail "getRelease did not print on stderr that the Install step failed: $(cat "${work}/err")"
else
  pass 'getRelease prints on stderr that the Install step failed'
fi
rm -f -- "${work}/offline"

new_unrecorded 1.6.0 "${home}/.local/bin/getRelease"
configure_again
check_installed 'getRelease replaces an unrecorded getRelease in ~/.local/bin that is too old to relocate' "${latest}"

new_unrecorded 1.6.0 "${old_bin}/getRelease"
configure_old_bin
if [ "$(cat "${elevate_log}" 2> /dev/null)" = "rm -f -- ${old_bin}/getRelease" ]; then
  check_installed 'getRelease replaces the unrecorded getRelease in /usr/local/bin with one in ~/.local/bin, without the saved sudo' "${latest}"
else
  fail "getRelease did not remove the unrecorded getRelease in /usr/local/bin: exit status ${status}: $(cat "${work}/out")"
fi
check_file 'getRelease saves an installCommand without sudo once every binary has moved' "${work}/config/installCommand" \
  'install -m 755 {source} {target}'

# check_settings_kept NAME passes when the last Configure step failed because
# relocate was blocked, after the Install step ran, and left the saved
# installDir and installCommand as new_unrecorded saved them
check_settings_kept() {
  local settings
  settings="$(cat "${work}/config/installDir" "${work}/config/installCommand")"
  if [ "${status}" -eq 0 ]; then
    fail "${1}: exit status 0: $(cat "${work}/out")"
  elif ! grep -qxF '🟢 getRelease installed' "${work}/out" || ! grep -q '^🔴 .* keeps its installDir and installCommand$' "${work}/out"; then
    fail "${1}: did not install getRelease and then stop at relocate: $(cat "${work}/out")"
  elif [ "${settings}" != "/usr/local/bin"$'\n'"${sudo_install}" ]; then
    fail "${1}: the settings are now ${settings}"
  else
    pass "${1}"
  fi
}

# A machine whose relocate is blocked can still do a Tool upgrade with sudo,
# since both settings stay, also when the Install step ran before relocate did
new_unrecorded 2.1.0 "${home}/.local/bin/getRelease"
relocate_status_report conflict "${moved_to}" '' false
configure_again
check_settings_kept 'getRelease keeps installDir and installCommand when relocate is blocked, with an unrecorded getRelease in ~/.local/bin'
new_unrecorded 2.1.0 "${old_bin}/getRelease"
relocate_status_report conflict "${moved_to}" '' false
configure_old_bin
check_settings_kept 'getRelease keeps installDir and installCommand when relocate is blocked, with an unrecorded getRelease in /usr/local/bin'

# One that something else put elsewhere is not the Installer's to replace
new_unrecorded 2.1.0 "${work}/elsewhere/getRelease"
path_first="${work}/elsewhere" configure getRelease
if [ "${status}" -eq 0 ] || [ -e "${command_log}" ] || [ -e "${elevate_log}" ]; then
  fail "getRelease did not stop at an unrecorded getRelease elsewhere: exit status ${status}: $(cat "${work}/out")"
elif ! grep -qF "🔴 getRelease's history does not record ${work}/elsewhere/getRelease" "${work}/out"; then
  fail "getRelease did not name the unrecorded getRelease elsewhere: $(cat "${work}/out")"
else
  pass 'getRelease leaves an unrecorded getRelease anywhere else to the user and fails'
fi

finish_checks 'getRelease Configure step'
