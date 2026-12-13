#!/usr/bin/env bash
# Check the bat Configure step: the link to this repo's settings, and the
# builds of bat's cache.
#
#   bin/configure_test bat

set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=bin/configure_harness.sh
source "${here%/*}/bin/configure_harness.sh"

###
# bat: a ~/.config/bat that is already there
###
# The real bat reads and writes outside HOME when XDG variables say so, and
# the link is made with ln -f, so the step runs with a stand-in bat and from a
# stand-in Checkout. The stand-in reports the version in ${work}/bat_version,
# records each build of its cache in ${command_log}, and builds it as bat
# does, with that version in metadata.yaml. Like bat on rockylinux:9, whose
# glibc is older than the one bat's build names, it warns on every call.
bat_cache="${home}/.cache/bat"
echo '0.27.0' > "${work}/bat_version"
cat > "${bin}/bat" <<EOF
#!/bin/sh
echo "bat: /lib64/libc.so.6: weak version \\\`GLIBC_2.39' not found (required by bat)" >&2
case "\$*" in
  --cache-dir) echo "${bat_cache}" ;;
  --version) echo "bat \$(cat "${work}/bat_version") (stand-in)" ;;
  'cache --build')
    echo "bat \$*" >> "${command_log}"
    mkdir -p "${bat_cache}"
    : > "${bat_cache}/themes.bin"
    : > "${bat_cache}/syntaxes.bin"
    printf 'bat_version: %s\ncreation_time:\n  secs_since_epoch: 1\n  nanos_since_epoch: 1\n' "\$(cat "${work}/bat_version")" > "${bat_cache}/metadata.yaml"
    ;;
  *) echo "the stand-in bat has no answer for: \$*" >&2; exit 1 ;;
esac
EOF
chmod +x "${bin}/bat"
bat_checkout="${work}/bat_checkout"
mkdir -p "${bat_checkout}/bat/config/themes"
echo '--theme="ours"' > "${bat_checkout}/bat/config/config"
echo 'ours' > "${bat_checkout}/bat/config/themes/ours.tmTheme"
# a Checkout older than any cache built here
touch -d '2001-01-01 00:00:00' "${bat_checkout}/bat/config/config" "${bat_checkout}/bat/config/themes/ours.tmTheme" \
  "${bat_checkout}/bat/config/themes" "${bat_checkout}/bat/config"
bat_dir="${home}/.config/bat"

# check_bat_linked NAME BUILT passes when the last Configure step exited 0,
# left ~/.config/bat a link to the Checkout's settings, and built bat's cache
# and said so when BUILT is yes, or built none and said the cache is current
# when it is no
check_bat_linked() {
  local name="${1}" built="${2}"
  if [ "${status}" -ne 0 ]; then
    fail "${name}: exit status ${status}: $(cat "${work}/out")"
  elif [ "$(readlink "${bat_dir}")" != "${bat_checkout}/bat/config" ]; then
    fail "${name}: ~/.config/bat is not a link to the Checkout's settings: $(ls -la "${home}/.config")"
  elif [ "${built}" = yes ] && [ "$(cat "${command_log}" 2> /dev/null)" != 'bat cache --build' ]; then
    fail "${name}: ran $(cat "${command_log}" 2> /dev/null), not bat cache --build"
  elif [ "${built}" = yes ] && [ "$(tail -n 1 "${work}/out")" != "🟢 bat's theme cache was rebuilt" ]; then
    fail "${name}: did not end with the line that says the cache was rebuilt: $(cat "${work}/out")"
  elif [ "${built}" = no ] && [ -e "${command_log}" ]; then
    fail "${name}: ran $(cat "${command_log}")"
  elif [ "${built}" = no ] && [ "$(cat "${work}/out")" != "🟢 bat's theme cache is current" ]; then
    fail "${name}: printed $(cat "${work}/out")"
  elif [ -L "${bat_checkout}/bat/config/config" ]; then
    fail "${name}: put a link inside the Checkout's settings"
  else
    pass "${name}"
  fi
}

new_home
checkout="${bat_checkout}" configure bat
check_bat_linked 'bat links its settings and builds the cache on a machine with no ~/.config' yes
checkout="${bat_checkout}" configure bat
check_bat_linked 'bat keeps its link and builds no cache on a later run that changes nothing' no

# The cache is out of date when this repo's settings or themes changed after
# it was built, or a theme was added or removed
for changed in config themes/ours.tmTheme themes; do
  touch -d '2001-01-02 00:00:00' "${bat_cache}/themes.bin"
  touch -d '2001-01-03 00:00:00' "${bat_checkout}/bat/config/${changed}"
  checkout="${bat_checkout}" configure bat
  check_bat_linked "bat builds the cache when bat/config/${changed} is newer than it" yes
  touch -d '2001-01-01 00:00:00' "${bat_checkout}/bat/config/${changed}"
done

rm "${bat_cache}/metadata.yaml"
checkout="${bat_checkout}" configure bat
check_bat_linked 'bat builds the cache when its metadata.yaml is missing' yes

rm "${bat_cache}/themes.bin"
checkout="${bat_checkout}" configure bat
check_bat_linked 'bat builds the cache when its themes.bin is missing' yes

# bat refuses a cache that another version built, and a Tool upgrade of bat
# leaves the old one behind
echo '0.28.0' > "${work}/bat_version"
checkout="${bat_checkout}" configure bat
check_bat_linked 'bat builds the cache when another bat version built it' yes
checkout="${bat_checkout}" configure bat
check_bat_linked 'bat builds no cache once the installed version built it' no
echo '0.27.0' > "${work}/bat_version"

# A machine where bat was used before the Installer ran. ln put the link
# inside the directory, over a config of the user's own, and bat went on
# without this repo's settings and theme while the step reported nothing.
new_home
mkdir -p "${bat_dir}/themes"
echo '--theme="mine"' > "${bat_dir}/config"
cp "${bat_dir}/config" "${work}/before"
checkout="${bat_checkout}" configure bat
check_kept 'bat leaves a ~/.config/bat directory alone and says its settings were not applied' \
  "${bat_dir}/config" "${bat_dir} "
if [ -L "${bat_dir}" ] || [ -L "${bat_dir}/config" ] || [ ! -d "${bat_dir}/themes" ]; then
  fail "bat changed a ~/.config/bat directory: $(ls -la "${bat_dir}")"
elif [ -e "${command_log}" ]; then
  fail "bat built the cache from a ~/.config/bat directory it did not link: $(cat "${command_log}")"
else
  pass 'bat builds no cache from a ~/.config/bat directory it did not link'
fi

finish_checks 'bat Configure step'
