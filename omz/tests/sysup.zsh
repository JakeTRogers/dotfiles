# sysup, with PATH set to a directory of stand-ins and nothing else, so no real
# package manager, sudo, getRelease, gh or uv can be reached. Each stand-in is
# the same script under a program's name: it logs its name and arguments to
# $sysup_log and fails when that line is $SYSUP_FAIL. sudo logs too and runs
# nothing. gh answers the `skill --help` probe, unlogged, and fails it when
# $SYSUP_GH_NO_SKILL is set, as a gh without the command does. Run as root,
# sysup leaves sudo out, so the expected log does too.
#
# The line that is $SYSUP_SLOW takes $SYSUP_SECONDS seconds by the shell's clock
# and none of the check's: the stand-in signals the shell, which moves its
# SECONDS on. A real second can end during a run, so each check of a time allows
# for a few more.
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
[ "$line" = "$SYSUP_SLOW" ] && kill -USR1 "$PPID"
[ "$line" = "$SYSUP_FAIL" ] && exit 1
exit 0
SH
chmod +x "$sysup_standin"
local sudo_='sudo '
(( EUID == 0 )) && sudo_=''

_sysup_bin() {  # _sysup_bin <program...>: a new directory holding a stand-in for each
  local bin name
  bin="$(mktemp -d "$sandbox/bin.XXXXXX")"
  for name in "$@"; do
    ln -s "$sysup_standin" "$bin/$name"
  done
  print -r -- "$bin"
}
_sysup_run() {  # _sysup_run <programs> [sysup argument...]: its status, then the log; its output goes to $sysup_out
  local bin
  integer rc
  bin="$(_sysup_bin ${=1})"
  : > "$sysup_log"
  SYSUP_LOG="$sysup_log" ${sysup_isolated:-_isolated} "$with_colours"'
    TRAPUSR1() { (( SECONDS += SYSUP_SECONDS )) }
    PATH=$1; shift; sysup "$@"' "$bin" "${@:2}" > "$sysup_out.raw" 2>&1
  rc=$?
  _name_styles < "$sysup_out.raw" > "$sysup_out"
  print -r -- "status $rc"
  cat -- "$sysup_log"
}
_sysup_run_in_terminal() {  # the same on a terminal
  local sysup_isolated=_isolated_terminal
  _sysup_run "$@"
}
_sysup_said() {  # _sysup_said <text>: how many lines of the last run's output have it
  grep -cF -- "$1" "$sysup_out"
}
_sysup_summary() {  # the summary lines of the last run, from its heading on, with each time under 10 s as 0s
  sed -n '/sysup summary:/,$p' "$sysup_out" | sed 's/([0-9]s)/(0s)/'
}
local sysup_out="$sandbox/sysup.out" every='apt-get sudo getRelease gh uv'
local os_line="  ⏭️ os: left out, run 'sysup os' to upgrade the OS packages"  # os's summary line when no step is named
local uv_cmd='uv tool upgrade --all --exclude-newer P10D'  # the uv step, which skips releases younger than 10 days

# With no step named, every step but os: neither the package manager nor sudo runs
expect "sysup runs every step but os, in order, when none is named" \
  "status 0
getRelease upgrade --all
gh skill update --all
${uv_cmd}" "$(_sysup_run "$every")"
expect "sysup's summary starts with a line that says how to run os" \
  "sysup summary:
${os_line}
  ✅ release: done (0s)
  ✅ skills: done (0s)
  ✅ uv: done (0s)" "$(_sysup_summary)"
expect "sysup says it left os out in the summary only" 1 "$(_sysup_said 'left out')"

# Every step named, in order, each command once
expect "sysup runs every step in order when every step is named" \
  "status 0
${sudo_}apt-get update
${sudo_}apt-get upgrade
getRelease upgrade --all
gh skill update --all
${uv_cmd}" "$(_sysup_run "$every" os release skills uv)"
expect "sysup ends with a summary line per step named, os included" \
  $'sysup summary:\n  ✅ os: done (0s)\n  ✅ release: done (0s)\n  ✅ skills: done (0s)\n  ✅ uv: done (0s)' "$(_sysup_summary)"
expect "sysup names each command before it runs it" 1 \
  "$(_sysup_said "🔵 sysup: os: ${sudo_}apt-get upgrade")"

# The named steps only, in sysup's order whatever the order named
expect "sysup runs the steps named, in its own order" \
  "status 0
getRelease upgrade --all
${uv_cmd}" "$(_sysup_run "$every" uv release uv)"
expect "sysup's summary has only the steps named" \
  $'sysup summary:\n  ✅ release: done (0s)\n  ✅ uv: done (0s)' "$(_sysup_summary)"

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
${uv_cmd}" "$(SYSUP_FAIL='getRelease upgrade --all' _sysup_run "$every")"
expect "sysup's summary names the step that failed" \
  "sysup summary:
${os_line}
  🔴 release: getRelease upgrade --all failed with status 1 (0s)
  ✅ skills: done (0s)
  ✅ uv: done (0s)" "$(_sysup_summary)"
expect "sysup uv fails when uv's upgrade does" \
  "status 1
${uv_cmd}" "$(SYSUP_FAIL="$uv_cmd" _sysup_run "$every" uv)"
expect "sysup's summary names the whole command that failed" \
  "sysup summary:
  🔴 uv: ${uv_cmd} failed with status 1 (0s)" "$(_sysup_summary)"
expect "sysup does not upgrade after a refresh that fails" \
  "status 1
${sudo_}apt-get update" "$(SYSUP_FAIL="${sudo_}apt-get update" _sysup_run "$every" os)"

# The summary's times: each step has its own, and a step that fails has one too
_sysup_took() {  # _sysup_took <step> <pattern>: yes when the last summary gives the step such a time, or else its line
  local line="$(grep "^  [^ ]* $1: " "$sysup_out")"
  [[ $line == *"("${~2}")" ]] && print yes || print -r -- "$line"
}
SYSUP_SLOW='gh skill update --all' SYSUP_SECONDS=12 _sysup_run "$every" >/dev/null
expect "sysup says how long a step took" yes "$(_sysup_took skills '1[2-9]s')"
expect "sysup does not add the time of one step to the next" yes "$(_sysup_took uv '[0-9]s')"
SYSUP_SLOW="${sudo_}apt-get update" SYSUP_SECONDS=725 _sysup_run "$every" os >/dev/null
expect "sysup gives a time of a minute or more in minutes and seconds" yes "$(_sysup_took os '12m <5-15>s')"
SYSUP_SLOW="$uv_cmd" SYSUP_FAIL="$uv_cmd" SYSUP_SECONDS=12 _sysup_run "$every" >/dev/null
expect "sysup says how long a step that failed took" yes "$(_sysup_took uv '1[2-9]s')"

# In a terminal each summary line has its marker's colour. The checks above have
# the same colour variables and no terminal, so they show that a file gets none.
SYSUP_FAIL='getRelease upgrade --all' _sysup_run_in_terminal 'getRelease gh' >/dev/null
expect "sysup colours each summary line after its marker in a terminal" \
  "<bold>sysup summary:<reset>
<yellow>${os_line}<reset>
<red>  🔴 release: getRelease upgrade --all failed with status 1 (0s)<reset>
<green>  ✅ skills: done (0s)<reset>
<yellow>  ⏭️ uv: left out, uv is not installed<reset>" "$(_sysup_summary)"
_sysup_run_in_terminal uv --dry-run uv >/dev/null
expect "sysup --dry-run has a blue summary line in a terminal" \
  $'<bold>sysup summary:<reset>\n<blue>  🔵 uv: dry run, nothing ran<reset>' "$(_sysup_summary)"
NO_COLOR=1 _sysup_run_in_terminal uv >/dev/null
expect "sysup leaves the summary plain with NO_COLOR" \
  "sysup summary:
${os_line}
  ⏭️ release: left out, getRelease is not installed
  ⏭️ skills: left out, gh is not installed
  ✅ uv: done (0s)" "$(_sysup_summary)"

# --dry-run prints the commands and runs none
expect "sysup --dry-run runs nothing" 'status 0' "$(_sysup_run "$every" --dry-run)"
expect "sysup --dry-run prints each command" 3 "$(_sysup_said 'would run: ')"
expect "sysup --dry-run names the command it would run" 1 \
  "$(_sysup_said '🔵 sysup: release would run: getRelease upgrade --all')"
expect "sysup --dry-run names uv's command with its cooldown" 1 \
  "$(_sysup_said "🔵 sysup: uv would run: ${uv_cmd}")"
expect "sysup --dry-run says so in its summary" \
  "sysup summary:
${os_line}
  🔵 release: dry run, nothing ran
  🔵 skills: dry run, nothing ran
  🔵 uv: dry run, nothing ran" "$(_sysup_summary)"
expect "sysup --dry-run os runs nothing" 'status 0' "$(_sysup_run "$every" --dry-run os)"
expect "sysup --dry-run os prints the refresh and the upgrade" \
  "🔵 sysup: os would run: ${sudo_}apt-get update
🔵 sysup: os would run: ${sudo_}apt-get upgrade" "$(grep -o '🔵 .* would run: [^<]*' "$sysup_out")"

# Usage errors run nothing
expect "sysup refuses an unknown step and runs nothing" 'status 1' "$(_sysup_run "$every" os pins)"
expect "sysup names the unknown step and the steps it knows" 1 \
  "$(_sysup_said '🔴 sysup: unknown step: pins (steps: os release skills uv)')"
expect "sysup refuses an unknown option and runs nothing" 'status 1' "$(_sysup_run "$every" --yes)"
expect "sysup --help runs nothing" 'status 0' "$(_sysup_run "$every" --help)"
expect "sysup --help shows the usage" 1 "$(_sysup_said 'Usage: sysup [--dry-run] [<step>...]')"

expect "sysup leaves no globals behind" '' \
  "$(SYSUP_LOG="$sysup_log" SYSUP_FAIL="$uv_cmd" \
    _leak_diff "PATH=${(q)$(_sysup_bin ${=every})} sysup; PATH=${(q)$(_sysup_bin ${=every})} sysup --dry-run os")"
