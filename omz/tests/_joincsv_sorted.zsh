# _joincsv_sorted prepares each of joincsv's files for join. This one has CRLF
# line endings and no newline at its end.
printf 'id,name\r\n2,two\r\n1,one' > "$sandbox/rows.csv"
expect "_joincsv_sorted sorts the rows under the header, without carriage returns" \
  $'id,name\n1,one\n2,two' "$(TESTCWD="$sandbox" _isolated '_joincsv_sorted rows.csv')"
expect "_joincsv_sorted leaves no globals behind" '' \
  "$(TESTCWD="$sandbox" _leak_diff '_joincsv_sorted rows.csv')"
