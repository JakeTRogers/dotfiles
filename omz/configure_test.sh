#!/usr/bin/env bash
# Check the omz Configure step: the links it makes and deletes, and the
# gitstatusd it fetches.
#
#   bin/configure_test omz

set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=bin/configure_harness.sh
source "${here%/*}/bin/configure_harness.sh"

###
# omz: the dangling links it deletes
###
# The step fetches the pinned plugins and the patched gitstatusd from this
# Checkout's pins, so it runs from a stand-in Checkout that pins neither and
# has files of its own to link. Its name holds characters that find's -lname
# reads as a pattern, one that also matches the path of ${work}/checko.
omz_checkout="${work}/check[out]"
mkdir -p "${omz_checkout}/omz/gitstatusd" "${omz_checkout}/omz/functions" \
  "${omz_checkout}/omz/completions" "${omz_checkout}/omz/scripts"
: > "${omz_checkout}/omz/pins"
echo "release_tag=''" > "${omz_checkout}/omz/gitstatusd/gitstatusd.env"
omz_completions=(_linked _also_linked)
omz_scripts=(linked.zsh also_linked.zsh)
touch "${omz_checkout}/omz/aliases.zsh" "${omz_checkout}/omz/variables.zsh" "${omz_checkout}/omz/zshrc" \
  "${omz_checkout}/omz/p10k.zsh" "${omz_completions[@]/#/${omz_checkout}/omz/completions/}" \
  "${omz_scripts[@]/#/${omz_checkout}/omz/scripts/}"

# The three directories the step clears of dangling links, as the omz Install
# step and an earlier run leave them
zsh_custom="${home}/.oh-my-zsh/custom"
link_dirs=("${zsh_custom}" "${zsh_custom}/completions" "${home}/bin")
new_home
mkdir -p "${link_dirs[@]}"
for dir in "${link_dirs[@]}"; do
  # the user's own: into a share that is not mounted during the run, and into
  # a directory whose path only the unescaped pattern matches
  ln -s /mnt/not-mounted/mine "${dir}/mine"
  ln -s "${work}/checko/omz/mine" "${dir}/mine_too"
  # to a file this Checkout no longer has
  ln -s "${omz_checkout}/omz/scripts/gone.zsh" "${dir}/gone"
done
checkout="${omz_checkout}" configure omz
kept=1 deleted=1 linked=1
for dir in "${link_dirs[@]}"; do
  if [ ! -L "${dir}/mine" ] || [ ! -L "${dir}/mine_too" ]; then kept=0; fi
  if [ -L "${dir}/gone" ]; then deleted=0; fi
done
for name in "${omz_completions[@]}"; do
  if [ "$(readlink "${zsh_custom}/completions/${name}")" != "${omz_checkout}/omz/completions/${name}" ]; then linked=0; fi
done
for name in "${omz_scripts[@]}"; do
  if [ "$(readlink "${home}/bin/${name}")" != "${omz_checkout}/omz/scripts/${name}" ]; then linked=0; fi
done
# linked before the step clears ${zsh_custom}, which must keep a live link
if [ "$(readlink "${zsh_custom}/aliases.zsh")" != "${omz_checkout}/omz/aliases.zsh" ]; then linked=0; fi
if [ "${status}" -ne 0 ]; then
  fail "omz failed in a home with dangling links: exit status ${status}: $(cat "${work}/out")"
elif [ "${linked}" -eq 0 ]; then
  fail "omz did not link every one of the Checkout's scripts and completions: $(ls -l "${link_dirs[@]}")"
else
  pass "omz links every one of the Checkout's scripts and completions"
  if [ "${kept}" -eq 1 ]; then
    pass 'omz keeps a dangling link that does not point into the Checkout'
  else
    fail "omz deleted a dangling link that does not point into the Checkout: $(ls -l "${link_dirs[@]}")"
  fi
  if [ "${deleted}" -eq 1 ]; then
    pass 'omz deletes a dangling link into the Checkout'
  else
    fail "omz kept a dangling link into the Checkout: $(ls -l "${link_dirs[@]}")"
  fi
fi

###
# omz: the gresign and gwtland commands
###
# The Checkout's scripts include the commands that run the gresign and gwtland
# functions from bash. The stand-in Checkout gets copies of them, which the
# step links into ~/bin with the other scripts, on a first run and a Re-run.
cp "${repo}/omz/scripts/gresign" "${repo}/omz/scripts/gwtland" "${omz_checkout}/omz/scripts/" || true
new_home
mkdir -p "${zsh_custom}"
checkout="${omz_checkout}" configure omz
checkout="${omz_checkout}" configure omz
commands_linked=1
for name in gresign gwtland; do
  if [ "$(readlink "${home}/bin/${name}")" != "${omz_checkout}/omz/scripts/${name}" ]; then commands_linked=0; fi
done
bin_entries="$(ls -A "${home}/bin")" || true
if [ "${status}" -ne 0 ]; then
  fail "omz failed on a Re-run with the gresign and gwtland commands: exit status ${status}: $(cat "${work}/out")"
elif [ "${commands_linked}" -eq 0 ] || [ "${bin_entries}" != "$(printf '%s\n' also_linked.zsh gresign gwtland linked.zsh)" ]; then
  fail "omz did not leave one link into the Checkout for each of gresign and gwtland in ~/bin after a Re-run: $(ls -l "${home}/bin")"
else
  pass 'omz links the gresign and gwtland commands into ~/bin, one of each after a Re-run'
fi

###
# omz: zsh's dump of the completions
###
# Where Oh My Zsh keeps the dump: in its own cache directory or, when it cannot
# write there, in the user's. Each has a compiled copy beside it.
omz_caches=("${home}/.oh-my-zsh/cache" "${home}/.cache/oh-my-zsh")
# What else is in those places, which no change of a completion makes stale:
# Oh My Zsh's other caches, and the dump of a compinit that it does not run
omz_others=("${omz_caches[0]}/grep-alias" "${omz_caches[0]}/completions/_docker" "${home}/.zcompdump")

# dumped gives a new home the files that a Configure step and the first shell
# after it leave: the Checkout's completions and the links to them two days old,
# and the dump of them one day
dumped() {
  local cache
  new_home
  mkdir -p "${zsh_custom}"
  checkout="${omz_checkout}" configure omz
  mkdir -p "${omz_caches[@]}" "${omz_caches[0]}/completions"
  for cache in "${omz_caches[@]}"; do
    touch -d '1 day ago' "${cache}/.zcompdump-host-5.9" "${cache}/.zcompdump-host-5.9.zwc"
  done
  touch -d '1 day ago' "${omz_others[@]}"
  touch -d '2 days ago' "${zsh_custom}/completions"
  find "${zsh_custom}/completions" -type l -exec touch --no-dereference -d '2 days ago' {} +
  completions_dated '2 days ago'
}

# completions_dated DATE gives each completion in the Checkout, and the
# directory they are in, that date
completions_dated() {
  touch -d "${1}" "${omz_checkout}"/omz/completions/* "${omz_checkout}/omz/completions"
}

# check_dumps NAME COUNT passes when the last Configure step exited 0 and left
# COUNT of the four dump files, 4 or 0, and every other file. It says so when it
# deleted them.
check_dumps() {
  local name="${1}" count="${2}" left file said=4
  if grep -q "^🟢 deleted zsh's cache of the completions" "${work}/out"; then said=0; fi
  left="$(find "${omz_caches[@]}" -maxdepth 1 -name '.zcompdump-*')"
  for file in "${omz_others[@]}"; do
    if [ ! -e "${file}" ]; then
      fail "${name}: deleted ${file}"
      return
    fi
  done
  if [ "${status}" -ne 0 ]; then
    fail "${name}: exit status ${status}: $(cat "${work}/out")"
  elif [ "$(grep -c . <<<"${left}")" -ne "${count}" ]; then
    fail "${name}: left ${left:-no dump}: $(cat "${work}/out")"
  elif [ "${said}" -ne "${count}" ]; then
    fail "${name}: printed $(cat "${work}/out")"
  else
    pass "${name}"
  fi
}

dumped
rm -- "${omz_checkout}/omz/completions/_linked"
touch "${omz_checkout}/omz/completions/_in_its_place"
checkout="${omz_checkout}" configure omz
check_dumps "omz deletes the dump of the completions when one replaced another, so that their number is the same" 0
dumped
checkout="${omz_checkout}" configure omz
check_dumps 'omz keeps the dump of the completions on a Re-run that changes none' 4
dumped
echo '#compdef also_linked' > "${omz_checkout}/omz/completions/_also_linked"
touch -d '2 days ago' "${omz_checkout}/omz/completions"
checkout="${omz_checkout}" configure omz
check_dumps 'omz deletes the dump of the completions when one has new contents, such as a new #compdef line' 0
# A shell started between the pull and the Re-run writes a dump newer than both
# the completions, with the old links still in place
dumped
mv -- "${omz_checkout}/omz/completions/_in_its_place" "${omz_checkout}/omz/completions/_in_its_place_too"
completions_dated '2 days ago'
checkout="${omz_checkout}" configure omz
check_dumps 'omz deletes a dump newer than the completions when it was made before this run linked them' 0
dumped
touch "${zsh_custom}/completions"
checkout="${omz_checkout}" configure omz
check_dumps 'omz deletes a dump that was made before an earlier run linked the completions' 0

###
# omz: the gitstatusd it fetches
###
# powerlevel10k is pinned to a fixture whose gitstatus/install records that it
# ran, in place of downloading powerlevel10k's own gitstatusd, and whose
# build.info names gitstatus v1.5.5. A stand-in curl hands out a stand-in
# patched gitstatusd, or fails while ${work}/curl.fails exists.
p10k_fixture="${work}/p10k"
git init -q --template= "${p10k_fixture}"
mkdir "${p10k_fixture}/gitstatus"
cat > "${p10k_fixture}/gitstatus/install" <<EOF
#!/bin/sh
echo "gitstatus/install \$*" >> "${command_log}"
EOF
chmod +x "${p10k_fixture}/gitstatus/install"
echo 'gitstatus_version="v1.5.5"' > "${p10k_fixture}/gitstatus/build.info"
git -C "${p10k_fixture}" add .
git -C "${p10k_fixture}" commit -q -m powerlevel10k
mkdir -p "${omz_checkout}/bin"
cp "${repo}/bin/pin_checkout" "${omz_checkout}/bin/"
echo "powerlevel10k ${p10k_fixture} $(git -C "${p10k_fixture}" rev-parse HEAD)" > "${omz_checkout}/omz/pins"

echo 'a stand-in patched gitstatusd' > "${work}/gitstatusd"
patched_sha256="$(sha256sum "${work}/gitstatusd")"
patched_sha256="${patched_sha256%% *}"
cat > "${bin}/curl" <<EOF
#!/bin/sh
echo "curl \$*" >> "${command_log}"
[ ! -e "${work}/curl.fails" ] || exit 22
while [ "\$#" -gt 1 ]; do
  if [ "\$1" = -o ]; then
    cp "${work}/gitstatusd" "\$2"
    exit 0
  fi
  shift
done
exit 2
EOF
chmod +x "${bin}/curl"

# pin_release TAG pins the patched gitstatusd release TAG, or none when TAG is
# empty, in the stand-in Checkout
pin_release() {
  printf "release_repo='example/dotfiles'\nrelease_tag='%s'\nrelease_sha256='%s'\n" "${1}" "${patched_sha256}" \
    > "${omz_checkout}/omz/gitstatusd/gitstatusd.env"
}

# check_gitstatus NAME FETCHED passes when the last Configure step exited 0
# and ran powerlevel10k's gitstatus/install when FETCHED is yes, or did not
# when it is no
check_gitstatus() {
  local name="${1}" fetched="${2}" ran=no
  if grep -q '^gitstatus/install' "${command_log}" 2> /dev/null; then
    ran=yes
  fi
  if [ "${status}" -ne 0 ]; then
    fail "${name}: exit status ${status}: $(cat "${work}/out")"
  elif [ "${ran}" != "${fetched}" ]; then
    fail "${name}: ran gitstatus/install: ${ran}: $(cat "${work}/out")"
  else
    pass "${name}"
  fi
}

patched="${home}/.local/share/gitstatusd/v1.5.5/gitstatusd"
pin_release gitstatusd-v1.5.5-1
new_home
checkout="${omz_checkout}" configure omz
check_gitstatus "omz fetches no gitstatusd of powerlevel10k's own where the patched one installs" no
if ! cmp -s "${work}/gitstatusd" "${patched}"; then
  fail "omz did not install the patched gitstatusd at ${patched}: $(cat "${work}/out")"
elif ! grep -qxF '🟢 patched gitstatusd gitstatusd-v1.5.5-1 installed' "${work}/out"; then
  fail "omz did not say it installed the patched gitstatusd: $(cat "${work}/out")"
else
  pass 'omz installs the patched gitstatusd that matches powerlevel10k, and says so'
fi
p10k_said="🟢 powerlevel10k is now at its pin, $(git -C "${p10k_fixture}" rev-parse HEAD | cut -c 1-7)"
if ! grep -qxF "${p10k_said}" "${work}/out"; then
  fail "omz did not say it brought powerlevel10k to its pin: $(cat "${work}/out")"
else
  pass 'omz says it brought powerlevel10k to its pin'
fi
checkout="${omz_checkout}" configure omz
check_gitstatus 'omz fetches no gitstatusd on a Re-run with the patched one installed' no
if grep -qF 'is now at its pin' "${work}/out"; then
  fail "omz named a pin that did not move: $(cat "${work}/out")"
else
  pass 'omz says nothing of a pin that did not move'
fi

# Each case in which the prompt uses powerlevel10k's own gitstatusd fetches
# it, when this run brought powerlevel10k to its pin
touch "${work}/curl.fails"
new_home
checkout="${omz_checkout}" configure omz
check_gitstatus "omz fetches powerlevel10k's own gitstatusd when the patched one fails to download" yes
rm -f -- "${work}/curl.fails"

pin_release gitstatusd-v1.5.4-1
new_home
checkout="${omz_checkout}" configure omz
check_gitstatus "omz fetches powerlevel10k's own gitstatusd when the patched one is another version" yes
checkout="${omz_checkout}" configure omz
check_gitstatus "omz fetches no gitstatusd on a Re-run that leaves powerlevel10k where it was" no

pin_release ''
new_home
checkout="${omz_checkout}" configure omz
check_gitstatus "omz fetches powerlevel10k's own gitstatusd when no patched release is pinned" yes

pin_release gitstatusd-v1.5.5-1
printf '#!/bin/sh\necho aarch64\n' > "${bin}/uname"
chmod +x "${bin}/uname"
new_home
checkout="${omz_checkout}" configure omz
check_gitstatus "omz fetches powerlevel10k's own gitstatusd on a machine that is not x86_64" yes

finish_checks 'omz Configure step'
