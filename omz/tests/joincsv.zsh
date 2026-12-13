# joincsv, on files in a directory of its own. Each check gives what joincsv
# writes to stdout, then its stderr and status, so a refused call shows that it
# left stdout empty.
local csv_dir="$sandbox/csv"
mkdir -p "$csv_dir/dir.csv"
printf 'id,name\n2,two\n1,one\n' > "$csv_dir/a.csv"
printf 'id,owner\n1,ann\n2,bob\n' > "$csv_dir/b.csv"
cp "$csv_dir/b.csv" "$csv_dir/-b.csv"
_joincsv_run() {  # _joincsv_run <arguments, as typed>: stdout, then stderr and the status
  TESTCWD="$csv_dir" _isolated_streams "joincsv $1" | sed -E 's|/[a-z/]+/fd/[0-9]+|FD|'
}

expect "joincsv adds the second file's column to the first" \
  $'id,name,owner\n1,one,ann\n2,two,bob\nstderr: rc=0' "$(_joincsv_run 'a.csv b.csv')"

expect "joincsv refuses a file that does not exist" \
  $'stderr: 🔴 joincsv: file not found: nope\nrc=1' "$(_joincsv_run 'a.csv nope')"
expect "joincsv refuses a directory" \
  $'stderr: 🔴 joincsv: not a regular file: dir.csv\nrc=1' "$(_joincsv_run 'dir.csv a.csv')"
# Each file is read twice, which a pipe does not allow
expect "joincsv refuses a process substitution" \
  $'stderr: 🔴 joincsv: not a regular file: FD\nrc=1' "$(_joincsv_run 'a.csv <(cat b.csv)')"
# root reads a file whatever its mode
if (( EUID != 0 )); then
  install -m 000 "$csv_dir/b.csv" "$csv_dir/secret.csv"
  expect "joincsv refuses a file it cannot read" \
    $'stderr: 🔴 joincsv: file not readable: secret.csv\nrc=1' "$(_joincsv_run 'a.csv secret.csv')"
fi
expect "joincsv refuses a single file, pointing to --help" \
  $'stderr: 🔴 joincsv: expected two CSV files, got 1\nRun \'joincsv --help\' for usage.\nrc=1' "$(_joincsv_run 'a.csv')"
expect "joincsv refuses a third file, pointing to --help" \
  $'stderr: 🔴 joincsv: expected two CSV files, got 3\nRun \'joincsv --help\' for usage.\nrc=1' \
  "$(_joincsv_run 'a.csv b.csv b.csv')"
expect "joincsv reads a file whose name starts with -" \
  $'id,name,owner\n1,one,ann\n2,two,bob\nstderr: rc=0' "$(_joincsv_run 'a.csv -b.csv')"

expect "joincsv with no arguments shows its help" $'Usage: joincsv <file1> <file2>\nstderr: rc=0' \
  "$(_joincsv_run '' | sed -n '1p;$p')"
expect "joincsv leaves no globals behind" '' "$(TESTCWD="$csv_dir" _leak_diff 'joincsv a.csv b.csv')"
