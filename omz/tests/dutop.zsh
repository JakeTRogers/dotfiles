# dutop, driven through a stand-in du that logs its arguments to $dutop_log and
# prints sixty sizes in no order, as du does, and a stand-in sudo that logs
# itself and runs the rest. The real sudo is never reached: the stand-ins come
# first on PATH. Run as root, dutop leaves sudo out, so the expected log does too.
local dutop_bin="$sandbox/dutop-bin" dutop_log="$sandbox/dutop.log"
mkdir -p "$dutop_bin" "$sandbox/here" "$sandbox/there"
cat > "$dutop_bin/du" <<'SH'
#!/bin/sh
echo "du $*" >> "$DUTOP_LOG"
for n in 7 60 3 45 12 59 1 33 50 8 21 40 2 55 16 38 9 27 44 5 31 58 14 49 11 36 \
  4 53 19 42 6 30 57 13 47 22 35 10 52 25 41 18 56 29 46 15 39 24 54 17 43 26 \
  51 20 48 28 34 23 37 32; do
  printf '%s\te%s\n' "$n" "$n"
done
SH
print -r -- '#!/bin/sh
echo sudo >> "$DUTOP_LOG"
exec "$@"' > "$dutop_bin/sudo"
chmod +x "$dutop_bin/du" "$dutop_bin/sudo"
local dutop_sudo=$'sudo\n'
(( EUID == 0 )) && dutop_sudo=''

_dutop_run() {  # _dutop_run [dutop argument...]: its output and status, then the log
  : > "$dutop_log"
  PATH="$dutop_bin:$PATH" DUTOP_LOG="$dutop_log" \
    _isolated 'dutop "$@" 2>&1; print -r -- "status $?"' "$@"
  cat -- "$dutop_log"
}
local dutop_out

dutop_out="$(TESTCWD="$sandbox/here" _dutop_run)"
expect "dutop looks one level down in the current directory by default" \
  "${dutop_sudo}du -m -a --max-depth=1 -- ." "$(print -r -- "$dutop_out" | sed -n '/^status /,$p' | sed 1d)"
dutop_out="$(_dutop_run "$sandbox/there")"
expect "dutop looks one level down in the directory given" \
  "${dutop_sudo}du -m -a --max-depth=1 -- $sandbox/there" "$(print -r -- "$dutop_out" | sed -n '/^status /,$p' | sed 1d)"
expect "dutop shows the 50 largest, largest first" \
  "50 60 59 11" \
  "$(print -r -- "$dutop_out" | sed '/^status /,$d' | awk '{ n++; if (n == 1) first = $1; if (n == 2) second = $1; last = $1 } END { print n, first, second, last }')"
expect "dutop returns 0 when du succeeds" 1 "$(print -r -- "$dutop_out" | grep -c '^status 0$')"
dutop_out="$(_dutop_run -- -odd)"
expect "dutop passes a directory named like an option to du as a directory" \
  "${dutop_sudo}du -m -a --max-depth=1 -- -odd" "$(print -r -- "$dutop_out" | sed -n '/^status /,$p' | sed 1d)"

expect "dutop with two directories gives a usage error without running du" \
  $'🔴 dutop: unexpected argument: '"$sandbox/there"$'\nRun \'dutop --help\' for usage.\nstatus 1' "$(_dutop_run "$sandbox/here" "$sandbox/there")"
expect "dutop with an unknown option gives a usage error without running du" \
  $'🔴 dutop: unknown option: -x\nRun \'dutop --help\' for usage.\nstatus 1' "$(_dutop_run -x)"

expect "dutop leaves no globals behind" '' \
  "$(PATH="$dutop_bin:$PATH" DUTOP_LOG="$dutop_log" _leak_diff 'dutop "$PWD"')"
