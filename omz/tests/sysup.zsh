# sysup, with PATH set to a directory of stand-ins and nothing else, so no real
# package manager, sudo, getRelease, gh or uv can be reached. Each stand-in is
# the same script under a program's name: it logs its name and arguments to
# $sysup_log and fails when that line is $SYSUP_FAIL. sudo logs too and runs
# nothing. gh answers the `skill --help` probe, unlogged, and fails it when
# $SYSUP_GH_NO_SKILL is set, as a gh without the command does. Run as root,
# sysup leaves sudo out, so the expected log does too.
local sysup_standin="$sandbox/sysup-standin" sysup_log="$sandbox/sysup.log"
cat > "$sysup_standin" <<'SH'
#!/bin/sh
line="${0##*/} $*"
if [ "$line" = "gh skill --help" ]; then
  [ -z "$SYSUP_GH_NO_SKILL" ] && exit 0
  echo 'unknown command "skill" for "gh"' >&2
  exit 1
fi
echo "$line" >> "$SYSUP_LOG"
[ "$line" = "$SYSUP_FAIL" ] && exit 1
exit 0
SH
chmod +x "$sysup_standin"
local sudo_='sudo '
(( EUID == 0 )) && sudo_=''

_sysup_bin() {  # _sysup_bin <program...>: a new directory holding a stand-in for each, or the real one for real:<program>
  local bin name
  bin="$(mktemp -d "$sandbox/bin.XXXXXX")"
  for name in "$@"; do
    if [[ $name == real:* ]]; then
      ln -s "${commands[${name#real:}]}" "$bin/${name#real:}"
    else
      ln -s "$sysup_standin" "$bin/$name"
    fi
  done
  print -r -- "$bin"
}
_sysup_run() {  # _sysup_run <programs> [sysup argument...]: its status, then the log; its output goes to $sysup_out
  local bin
  bin="$(_sysup_bin ${=1})"
  : > "$sysup_log"
  SYSUP_LOG="$sysup_log" _isolated 'PATH=$1; shift; sysup "$@"' "$bin" "${@:2}" > "$sysup_out" 2>&1
  print -r -- "status $?"
  cat -- "$sysup_log"
}
_sysup_said() {  # _sysup_said <text>: how many lines of the last run's output have it
  grep -cF -- "$1" "$sysup_out"
}
_sysup_summary() {  # the summary lines of the last run, from its heading on
  sed -n '/^sysup summary:$/,$p' "$sysup_out"
}
local sysup_out="$sandbox/sysup.out" every='apt-get sudo getRelease gh uv'
local os_line="  ⏭️ os: left out, run 'sysup os' to upgrade the OS packages"  # os's summary line when no step is named

# With no step named, every step but os: neither the package manager nor sudo runs
expect "sysup runs every step but os, in order, when none is named" \
  $'status 0\ngetRelease upgrade --all\ngh skill update --all\nuv tool upgrade --all' "$(_sysup_run "$every")"
expect "sysup's summary starts with a line that says how to run os" \
  "sysup summary:
${os_line}
  ✅ release: done
  ✅ skills: done
  ✅ uv: done" "$(_sysup_summary)"
expect "sysup says it left os out in the summary only" 1 "$(_sysup_said 'left out')"

# Every step named, in order, each command once
expect "sysup runs every step in order when every step is named" \
  "status 0
${sudo_}apt-get update
${sudo_}apt-get upgrade
getRelease upgrade --all
gh skill update --all
uv tool upgrade --all" "$(_sysup_run "$every" os release skills uv)"
expect "sysup ends with a summary line per step named, os included" \
  $'sysup summary:\n  ✅ os: done\n  ✅ release: done\n  ✅ skills: done\n  ✅ uv: done' "$(_sysup_summary)"
expect "sysup names each command before it runs it" 1 \
  "$(_sysup_said "🔵 sysup: os: ${sudo_}apt-get upgrade")"

# The named steps only, in sysup's order whatever the order named
expect "sysup runs the steps named, in its own order" \
  $'status 0\ngetRelease upgrade --all\nuv tool upgrade --all' "$(_sysup_run "$every" uv release uv)"
expect "sysup's summary has only the steps named" \
  $'sysup summary:\n  ✅ release: done\n  ✅ uv: done' "$(_sysup_summary)"

# os: whichever package manager the machine has
expect "sysup os refreshes and upgrades with dnf" \
  "status 0
${sudo_}dnf makecache
${sudo_}dnf upgrade" "$(_sysup_run 'dnf yum zypper sudo' os)"
expect "sysup os refreshes and upgrades with yum" \
  "status 0
${sudo_}yum makecache
${sudo_}yum update" "$(_sysup_run 'yum sudo' os)"
expect "sysup os refreshes and upgrades with zypper" \
  "status 0
${sudo_}zypper refresh
${sudo_}zypper update" "$(_sysup_run 'zypper sudo' os)"

# A missing program leaves its step out, with one line, and is no failure
expect "sysup leaves out every step whose program is missing, and succeeds" 'status 0' "$(_sysup_run '')"
expect "sysup says it left release out without getRelease" 1 \
  "$(_sysup_said '⏭️ sysup: release left out: getRelease is not installed')"
expect "sysup says it left skills out without gh" 1 \
  "$(_sysup_said '⏭️ sysup: skills left out: gh is not installed')"
expect "sysup says it left uv out without uv" 1 \
  "$(_sysup_said '⏭️ sysup: uv left out: uv is not installed')"
expect "sysup's summary says which steps were left out, with the same os line" \
  "sysup summary:
${os_line}
  ⏭️ release: left out, getRelease is not installed
  ⏭️ skills: left out, gh is not installed
  ⏭️ uv: left out, uv is not installed" "$(_sysup_summary)"
expect "sysup os leaves os out without a package manager, and succeeds" 'status 0' "$(_sysup_run 'sudo' os)"
expect "sysup os says there is no package manager" 1 \
  "$(_sysup_said '⏭️ sysup: os left out: no apt-get, dnf, yum or zypper is installed')"
expect "sysup os says so in its summary too" \
  $'sysup summary:\n  ⏭️ os: left out, no apt-get, dnf, yum or zypper is installed' "$(_sysup_summary)"
expect "sysup leaves skills out when gh has no skill command" 'status 0' \
  "$(SYSUP_GH_NO_SKILL=1 _sysup_run 'gh' skills)"
expect "sysup says gh has no skill command" 1 \
  "$(_sysup_said '⏭️ sysup: skills left out: gh has no skill command')"
if (( EUID != 0 )); then
  expect "sysup leaves os out without sudo, outside root" 'status 0' "$(_sysup_run 'apt-get' os)"
  expect "sysup says os needs sudo" 1 \
    "$(_sysup_said '⏭️ sysup: os left out: sudo is not installed, and this shell is not root')"
fi

# A failing step fails sysup, after the other steps have run
expect "sysup goes on after a step fails, and fails" \
  "status 1
getRelease upgrade --all
gh skill update --all
uv tool upgrade --all" "$(SYSUP_FAIL='getRelease upgrade --all' _sysup_run "$every")"
expect "sysup's summary names the step that failed" \
  "sysup summary:
${os_line}
  🔴 release: getRelease upgrade --all failed with status 1
  ✅ skills: done
  ✅ uv: done" "$(_sysup_summary)"
expect "sysup does not upgrade after a refresh that fails" \
  "status 1
${sudo_}apt-get update" "$(SYSUP_FAIL="${sudo_}apt-get update" _sysup_run "$every" os)"

# --dry-run prints the commands and runs none
expect "sysup --dry-run runs nothing" 'status 0' "$(_sysup_run "$every" --dry-run)"
expect "sysup --dry-run prints each command" 3 "$(_sysup_said 'would run: ')"
expect "sysup --dry-run names the command it would run" 1 \
  "$(_sysup_said '🔵 sysup: release would run: getRelease upgrade --all')"
expect "sysup --dry-run says so in its summary" \
  "sysup summary:
${os_line}
  🔵 release: dry run, nothing ran
  🔵 skills: dry run, nothing ran
  🔵 uv: dry run, nothing ran" "$(_sysup_summary)"
expect "sysup --dry-run os runs nothing" 'status 0' "$(_sysup_run "$every" --dry-run os)"
expect "sysup --dry-run os prints the refresh and the upgrade" \
  "🔵 sysup: os would run: ${sudo_}apt-get update
🔵 sysup: os would run: ${sudo_}apt-get upgrade" "$(grep -F 'would run: ' "$sysup_out")"

# Usage errors run nothing
expect "sysup refuses an unknown step and runs nothing" 'status 1' "$(_sysup_run "$every" os pins)"
expect "sysup names the unknown step and the steps it knows" 1 \
  "$(_sysup_said '🔴 sysup: unknown step: pins (steps: os release skills uv)')"
expect "sysup refuses an unknown option and runs nothing" 'status 1' "$(_sysup_run "$every" --yes)"
expect "sysup --help runs nothing" 'status 0' "$(_sysup_run "$every real:fold real:tput" --help)"
expect "sysup --help shows the usage" 1 "$(_sysup_said 'Usage: sysup [--dry-run] [<step>...]')"

expect "sysup leaves no globals behind" '' \
  "$(SYSUP_LOG="$sysup_log" SYSUP_FAIL='uv tool upgrade --all' \
    _leak_diff "PATH=${(q)$(_sysup_bin ${=every})} sysup; PATH=${(q)$(_sysup_bin ${=every})} sysup --dry-run os")"
