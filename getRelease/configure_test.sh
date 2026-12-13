#!/usr/bin/env bash
# Check the getRelease Configure step: the binaries it moves into ~/.local/bin,
# the old copies it removes, and its own record in getRelease's history.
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
# own JSON. An install of getRelease itself is recorded in ${command_log}, and
# fails while ${work}/install.fails exists.
cat > "${bin}/getRelease" <<EOF
#!/bin/sh
case "\${1} \${2:-}" in
  'version '*) echo 'getRelease 2.1.0 (linux/amd64)' ;;
  'history list') cat "${work}/history.json" ;;
  'history path') echo "${home}/.local/share/getRelease/history.json" ;;
  'relocate '*) cat "${work}/report.json" ;;
  'config set') ;;
  'JakeTRogers/getRelease@'*)
    echo "getRelease \$*" >> "${command_log}"
    if [ -e "${work}/install.fails" ]; then
      echo 'Error: the stand-in could not reach GitHub' >&2
      exit 1
    fi
    ;;
  *) echo "the stand-in getRelease has no answer for: \$*" >&2; exit 1 ;;
esac
EOF
chmod +x "${bin}/getRelease"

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
# getRelease: its own record in its history
###
# The Install step downloads getRelease with curl, so its history did not
# record it, and getRelease upgrade --all, which works from that history,
# never moved it. Installing it once through itself records it, at the
# release that runs: the cooldown would put an older one in its place.
record='getRelease JakeTRogers/getRelease@v2.1.0 --cooldown 0'
installs_line="🟢 getRelease installs into ${home}/.local/bin without sudo"
mkdir -p "${work}/home_bin"
cp "${bin}/getRelease" "${work}/home_bin/getRelease"

# configure_unrecorded runs the step with the stand-in at
# ~/.local/bin/getRelease, as the Install step leaves it, and a history that
# records nothing
configure_unrecorded() {
  new_home
  mkdir -p "${home}/.local/bin"
  cp "${work}/home_bin/getRelease" "${home}/.local/bin/getRelease"
  history_records
  relocate_report
  path_first="${home}/.local/bin" configure getRelease
}

configure_unrecorded
if [ "${status}" -ne 0 ]; then
  fail "getRelease failed with an unrecorded getRelease in ~/.local/bin: exit status ${status}: $(cat "${work}/out")"
elif [ "$(cat "${command_log}" 2> /dev/null)" != "${record}" ]; then
  fail "getRelease ran $(cat "${command_log}" 2> /dev/null), not ${record}"
elif [ "$(tail -n 1 "${work}/out")" != "${installs_line}" ]; then
  fail "getRelease did not end with '${installs_line}': $(cat "${work}/out")"
else
  pass 'getRelease records an unrecorded getRelease in ~/.local/bin at the release that runs'
fi

history_records "${home}/.local/bin/getRelease"
relocate_report
path_first="${home}/.local/bin" configure getRelease
if [ "${status}" -ne 0 ]; then
  fail "getRelease failed once its history recorded it: exit status ${status}: $(cat "${work}/out")"
elif [ -e "${command_log}" ]; then
  fail "getRelease installed itself again once its history recorded it: $(cat "${command_log}")"
else
  pass 'getRelease does not install itself again once its history records it'
fi

# A Re-run that cannot reach GitHub still finishes, and a later one records it
touch "${work}/install.fails"
configure_unrecorded
rm -f -- "${work}/install.fails"
if [ "${status}" -ne 0 ]; then
  fail "getRelease failed when it could not record itself: exit status ${status}: $(cat "${work}/out")"
elif ! grep -qxF 'Error: the stand-in could not reach GitHub' "${work}/out" ||
  ! grep '^⚠️ ' "${work}/out" | grep -qF 'could not record itself in its history'; then
  fail "getRelease did not warn that it could not record itself, with getRelease's error: $(cat "${work}/out")"
elif [ "$(tail -n 1 "${work}/out")" != "${installs_line}" ]; then
  fail "getRelease did not end with '${installs_line}': $(cat "${work}/out")"
else
  pass 'getRelease warns and goes on when it cannot record itself'
fi

finish_checks 'getRelease Configure step'
