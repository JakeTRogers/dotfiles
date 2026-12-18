# _fp_pick lists the keys it binds in the footer, in the order --binds gives
# them, after TAB for --multi, so that it never lists a key it did not bind. A
# stand-in podman lists one container, and fzf is a function that prints the
# footer and the keys it was told to bind.
local fp_bin="$sandbox/fp-bin"
mkdir -p "$fp_bin"
print -r -- '#!/bin/sh
printf "abc123\tweb\tnginx\tUp\t\n"' > "$fp_bin/podman"
chmod +x "$fp_bin/podman"
_fp_footer() {  # _fp_footer <_fp_pick argument>...: the footer, then each key bound
  PATH="$fp_bin:$PATH" _isolated '
    fzf() {
      print -r -- "${@[${@[(ie)--footer]}+1]}" >&2
      local bind
      for bind in ${${(M)@:#*:*\(*}%%:*}; do print -r -- "$bind" >&2; done
    }
    _fp_pick "$@"' "$@" 2>&1
}
expect "_fp_pick lists the keys it binds in the footer" \
  $'TAB (select multiple) ╱ CTRL-L (logs) ╱ CTRL-D (force remove)\nctrl-l\nctrl-d' \
  "$(_fp_footer --source ps --binds logs,rm --multi)"
expect "_fp_pick with no keys bound has an empty footer" '' "$(_fp_footer --source images --binds '')"

expect "_fp_pick leaves no globals behind" '' \
  "$(_leak_diff '_fp_pick --source ps --binds reload,logs --query x')"
