# covers: omz/zshrc omz/checkout_reminder.zsh zsh/agent_shell.sh gpg/gpg-agent.conf
#
# zshrc chooses the editor from what is installed: Minimal mode has no nvim,
# and a Rebuild of a Dev container with a Home volume leaves only vi. Start an
# interactive zsh on the real zshrc, in a scratch home whose oh-my-zsh is an
# empty stub, with only stub editors on PATH, and ask Git which editor it opens.
# Run outside the checkout and without global config, so neither can set one.
local editor_home="$scratch/editor-home" editor_bin="$scratch/editor-bin" editor_stub
mkdir -p "$editor_home/.oh-my-zsh" "$editor_bin"/{nvim-vim,vim,none}
: > "$editor_home/.oh-my-zsh/oh-my-zsh.sh"
ln -s "$repo/omz/zshrc" "$editor_home/.zshrc"
for editor_stub in nvim-vim/nvim nvim-vim/vim vim/vim; do
  print -r -- '#!/bin/sh' > "$editor_bin/$editor_stub"
  chmod +x "$editor_bin/$editor_stub"
done
_zshrc_git_editor() {  # _zshrc_git_editor <editor-bin subdirectory> [NAME=value...]
  ( cd -- "$scratch" &&
    env -i HOME="$editor_home" USER=test TERM=xterm-256color PATH="$editor_bin/$1" \
      GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_BIN="${commands[git]}" \
      "${@:2}" "${commands[zsh]}" -d -i -c '"$GIT_BIN" var GIT_EDITOR' 2>/dev/null )
}
local ssh='SSH_CONNECTION=192.0.2.1 50000 192.0.2.2 22'
expect "zshrc opens nvim when it is installed" 'nvim' "$(_zshrc_git_editor nvim-vim)"
expect "zshrc opens vim over SSH even when nvim is installed" 'vim' "$(_zshrc_git_editor nvim-vim "$ssh")"
expect "zshrc opens vim when nvim is not installed" 'vim' "$(_zshrc_git_editor vim)"
expect "zshrc opens vi when neither nvim nor vim is installed" 'vi' "$(_zshrc_git_editor none)"

# zshrc makes an agent shell's commits unsigned through GIT_CONFIG_COUNT, which
# must beat a repo that signs, keep the pairs a parent set, and not grow in a
# nested shell. Same scratch home, in a repo whose own config signs; each probe
# prints commit.gpgsign as git reads it, then the pairs zshrc left.
local sign_repo="$scratch/sign-repo"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git init -q "$sign_repo" &&
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$sign_repo" config commit.gpgsign true
local sign_probe='print -r -- "$("$GIT_BIN" config commit.gpgsign)" ${GIT_CONFIG_COUNT-unset} ${GIT_CONFIG_KEY_0-}=${GIT_CONFIG_VALUE_0-} ${GIT_CONFIG_KEY_1-}=${GIT_CONFIG_VALUE_1-}'
_zshrc_signing() {  # _zshrc_signing <snippet> [NAME=value...]: its output in an interactive zsh on zshrc
  ( cd -- "$sign_repo" &&
    env -i HOME="$editor_home" USER=test TERM=xterm-256color PATH="$editor_bin/none" \
      GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
      GIT_BIN="${commands[git]}" ZSH_BIN="${commands[zsh]}" \
      "${@:2}" "${commands[zsh]}" -d -i -c "$1" 2>/dev/null )
}
expect "zshrc makes an agent shell's commits unsigned" 'false 1 commit.gpgsign=false =' \
  "$(_zshrc_signing "$sign_probe" AI_AGENT=test)"
expect "zshrc leaves signing alone outside an agent shell" 'true unset = =' \
  "$(_zshrc_signing "$sign_probe")"
expect "zshrc keeps the config pairs an agent shell inherits" \
  $'false 2 push.default=nothing commit.gpgsign=false\nnothing' \
  "$(_zshrc_signing "$sign_probe; \"\$GIT_BIN\" config push.default" AI_AGENT=test \
    GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=push.default GIT_CONFIG_VALUE_0=nothing)"
expect "zshrc adds no second pair in a nested agent shell" 'false 1 commit.gpgsign=false =' \
  "$(_zshrc_signing '"$ZSH_BIN" -d -i -c '"${(q)sign_probe}" AI_AGENT=test)"
expect "zshrc leaves a malformed GIT_CONFIG_COUNT alone" 'x =' \
  "$(_zshrc_signing 'print -r -- $GIT_CONFIG_COUNT ${GIT_CONFIG_KEY_0-}=${GIT_CONFIG_VALUE_0-}' \
    AI_AGENT=test GIT_CONFIG_COUNT=x)"

# Oh My Zsh is pinned to a commit in omz/pins, and its own update reminder
# would move it off that pin.
expect "zshrc keeps Oh My Zsh's update reminder off" 'disabled' \
  "$(_zshrc_signing 'zstyle -s :omz:update mode mode; print -r -- "$mode"')"

# Oh My Zsh saves at most 10,000 history entries, which a machine in daily use
# reaches. zshrc raises that and leaves HISTSIZE, the entries a shell holds, as
# Oh My Zsh sets it. The stub sets both, as Oh My Zsh does; bin/smoke_verify
# checks them with the real one.
local history_home="$scratch/history-home"
mkdir -p "$history_home/.oh-my-zsh"
print -r -- 'HISTSIZE=50000 SAVEHIST=10000' > "$history_home/.oh-my-zsh/oh-my-zsh.sh"
ln -s "$repo/omz/zshrc" "$history_home/.zshrc"
expect "zshrc saves 25,000 history entries, whatever Oh My Zsh set" 'SAVEHIST=25000 HISTSIZE=50000' \
  "$(_zshrc_signing 'print -r -- "SAVEHIST=$SAVEHIST HISTSIZE=$HISTSIZE"' HOME="$history_home")"

# The gpg-agent plugin asks gpgconf at every start, and hooks a
# gpg-connect-agent before every command, unless a style says whether
# gpg-agent is the ssh agent. That is so only when gpg-agent.conf turns
# enable-ssh-support on, which this repo's does not.
local gpg_ssh=no
grep -q '^[[:space:]]*enable-ssh-support' "$repo/gpg/gpg-agent.conf" && gpg_ssh=yes
expect "zshrc tells the gpg-agent plugin what gpg-agent.conf says of ssh support" "$gpg_ssh" \
  "$(_zshrc_signing 'zstyle -s :omz:plugins:gpg-agent ssh-support v; print -r -- "$v"')"

# The ssh-agent plugin uses the agent SSH_AUTH_SOCK names, forwarded or the
# desktop session's, instead of starting one of its own (agent-forwarding),
# and adds no key at shell start (lazy): checking the keys costs ssh-add and
# ssh-keygen at every start, and adding one asks for its passphrase there.
# When it does start an agent it says nothing (quiet), since it runs below the
# instant prompt preamble.
expect "zshrc has the ssh-agent plugin use the agent it finds, add no key at start and say nothing" \
  'yes yes yes' \
  "$(_zshrc_signing 'zstyle -s :omz:plugins:ssh-agent agent-forwarding f
    zstyle -s :omz:plugins:ssh-agent lazy l; zstyle -s :omz:plugins:ssh-agent quiet q
    print -r -- "$f $l $q"')"

# Powerlevel10k's instant prompt is on, as p10k.zsh says, and zshrc sources
# the prompt Powerlevel10k caches before the rest of it runs. The cached prompt
# here is a fake that says when it is sourced; only the stale Checkout
# reminder, which prints, may come before it.
local p10k_home="$scratch/p10k-home"
mkdir -p "$p10k_home/.oh-my-zsh" "$p10k_home/.cache"
: > "$p10k_home/.oh-my-zsh/oh-my-zsh.sh"
ln -s "$repo/omz/zshrc" "$p10k_home/.zshrc"
print -r -- 'print -r -- instant prompt' > "$p10k_home/.cache/p10k-instant-prompt-${(%):-%n}.zsh"
expect "p10k.zsh turns the instant prompt on, quietly" 'quiet' \
  "$("${commands[zsh]}" -f -c 'source "$1"; print -r -- $POWERLEVEL9K_INSTANT_PROMPT' zsh "$repo/omz/p10k.zsh" 2>&1)"
expect "zshrc sources the instant prompt Powerlevel10k caches" $'instant prompt\nshell done' \
  "$( ( cd -- "$scratch" && env -i HOME="$p10k_home" USER=test TERM=xterm-256color PATH="$editor_bin/none" \
    "${commands[zsh]}" -d -i -c 'print -r -- shell done' 2>&1 ) )"

# The wd plugin runs its whole script at every shell start, so the wd
# function loads it on first use instead (omz/tests/wd.zsh).
expect "zshrc leaves the wd plugin to the wd function" '0' \
  "$(_zshrc_signing 'print -r -- ${plugins[(Ie)wd]}')"

# The gh and kubectl plugins regenerate their completions at every shell
# start; omz/completions ships _gh and _kubectl instead.
expect "zshrc loads neither the gh nor the kubectl plugin" '0 0' \
  "$(_zshrc_signing 'print -r -- ${plugins[(Ie)gh]} ${plugins[(Ie)kubectl]}')"

# zshrc autoloads every file in $ZSH_CUSTOM/functions and must leave its loop
# variable out of the interactive shell. The stub oh-my-zsh.sh sets no
# ZSH_CUSTOM, so the probe passes one that holds a single function file, and
# prints whether `file` is set, then whether that function was autoloaded.
local leak_custom="$scratch/leak-custom"
mkdir -p "$leak_custom/functions"
: > "$leak_custom/functions/leak_probe_fn"
expect "zshrc leaves no loop variable behind after autoloading the functions" '0 1' \
  "$(_zshrc_signing 'print -r -- ${+file} ${+functions[leak_probe_fn]}' ZSH_CUSTOM="$leak_custom")"

# zshrc names a locale only when the machine has it: en_US.UTF-8, or else the
# C.UTF-8 that small images carry instead. A locale the machine lacks makes
# perl and locale warn on every run and leaves them with plain C. Each
# directory under $locale_bin is a whole PATH whose stub `locale` lists what
# one machine has; the probe prints LANG, LANGUAGE, LC_CTYPE and LC_COLLATE as
# zshrc left them.
local locale_bin="$scratch/locale-bin" locale_case
local locale_probe='print -r -- ${LANG-unset} ${LANGUAGE-unset} ${LC_CTYPE-unset} ${LC_COLLATE-unset}'
_zshrc_locale_stub() {  # _zshrc_locale_stub <name> <locale>...: a machine whose `locale -a` lists them
  mkdir -p "$locale_bin/$1"
  { print -r -- '#!/bin/sh'; print -r -- "printf '%s\\n' ${(j: :)${(@q)@[2,-1]}}" } > "$locale_bin/$1/locale"
  chmod +x "$locale_bin/$1/locale"
}
_zshrc_locale_stub en-us C C.utf8 POSIX en_GB.utf8 en_US en_US.iso88591 en_US.utf8
_zshrc_locale_stub c-only C C.utf8 POSIX
_zshrc_locale_stub c-spelled-out C C.UTF-8 POSIX
_zshrc_locale_stub neither C POSIX en_US en_US.iso88591
expect "zshrc sets en_US.UTF-8 on a machine that has it" 'en_US.UTF-8 en_US.UTF-8 en_US.UTF-8 C' \
  "$(_zshrc_signing "$locale_probe" PATH="$locale_bin/en-us" LANG=C.UTF-8)"
expect "zshrc sets C.UTF-8 on a machine without en_US.UTF-8" 'C.UTF-8 unset C.UTF-8 C' \
  "$(_zshrc_signing "$locale_probe" PATH="$locale_bin/c-only" LANG=en_US.UTF-8)"
expect "zshrc finds C.UTF-8 however locale -a spells it" 'C.UTF-8 unset C.UTF-8 C' \
  "$(_zshrc_signing "$locale_probe" PATH="$locale_bin/c-spelled-out")"
expect "zshrc leaves the language alone on a machine with neither locale" 'C unset unset C' \
  "$(_zshrc_signing "$locale_probe" PATH="$locale_bin/neither" LANG=C)"
expect "zshrc leaves the language alone when it cannot list the locales" 'C.UTF-8 unset unset C' \
  "$(_zshrc_signing "$locale_probe" LANG=C.UTF-8)"
expect "zshrc leaves no variable behind after choosing the language" '0' \
  "$(_zshrc_signing 'print -r -- ${+locales}' PATH="$locale_bin/en-us")"

# bat refuses a theme cache that an older bat built, so after a Tool upgrade
# of bat it fails on every call until the cache is rebuilt. zshrc rebuilds it
# in the background, silently, when the bat binary is newer than the cache's
# metadata.yaml and ~/.config/bat is the link the bat Configure step makes.
# Without a cache it does nothing: bat builds one itself. The stub bat logs its
# arguments and prints, so output zshrc lets through shows. Each probe prints
# what the shell printed, then, once the stub has had time to run, its calls.
local bat_home="$scratch/bat-home" bat_bin="$scratch/bat-bin" bat_log="$scratch/bat.log"
mkdir -p "$bat_home/.oh-my-zsh" "$bat_bin/none"
: > "$bat_home/.oh-my-zsh/oh-my-zsh.sh"
ln -s "$repo/omz/zshrc" "$bat_home/.zshrc"
{
  print -r -- '#!/bin/sh'
  print -r -- 'echo "bat $*" >> "$BAT_LOG"; echo bat says; echo bat warns >&2'
} > "$bat_bin/bat"
chmod +x "$bat_bin/bat"
touch -d '2026-06-01' "$bat_bin/bat"
# _zshrc_bat <cache dir under $bat_home> <newer|older|none> <repo|elsewhere|directory> [NAME=value...]:
# bat newer or older than the cache's metadata.yaml, or no cache; ~/.config/bat
# a link to this repo's bat/config, a link elsewhere, or a directory
_zshrc_bat() {
  rm -rf "$bat_home"/{.cache,xdg,own,.config}
  : > "$bat_log"
  if [[ $2 != none ]]; then
    mkdir -p "$bat_home/$1"
    : > "$bat_home/$1/metadata.yaml"
    touch -d "${${(M)2:#newer}:+2026-01-01}${${(M)2:#older}:+2026-12-01}" "$bat_home/$1/metadata.yaml"
  fi
  mkdir -p "$bat_home/.config"
  case $3 in
    repo) ln -s "$repo/bat/config" "$bat_home/.config/bat" ;;
    elsewhere) ln -s "$scratch" "$bat_home/.config/bat" ;;
    directory) mkdir "$bat_home/.config/bat" ;;
  esac
  ( cd -- "$scratch" &&
    env -i HOME="$bat_home" USER=test TERM=xterm-256color PATH="$bat_bin" BAT_LOG="$bat_log" \
      "${@:4}" "${commands[zsh]}" -d -i -c 'print -r -- shell done' 2>&1 )
  local i
  for i in {1..20}; do [[ -s $bat_log ]] && break; sleep 0.05; done
  cat -- "$bat_log"
}
expect "zshrc rebuilds bat's cache, silently, when bat is newer" $'shell done\nbat cache --build' \
  "$(_zshrc_bat .cache/bat newer repo)"
expect "zshrc leaves bat's cache alone when it is newer than bat" 'shell done' \
  "$(_zshrc_bat .cache/bat older repo)"
expect "zshrc leaves bat to build a cache that is not there" 'shell done' \
  "$(_zshrc_bat .cache/bat none repo)"
expect "zshrc leaves bat's cache alone when ~/.config/bat links elsewhere" 'shell done' \
  "$(_zshrc_bat .cache/bat newer elsewhere)"
expect "zshrc leaves bat's cache alone when ~/.config/bat is a directory" 'shell done' \
  "$(_zshrc_bat .cache/bat newer directory)"
expect "zshrc does nothing for bat when bat is not installed" 'shell done' \
  "$(_zshrc_bat .cache/bat newer repo PATH="$bat_bin/none")"
expect "zshrc finds bat's cache under XDG_CACHE_HOME" $'shell done\nbat cache --build' \
  "$(_zshrc_bat xdg/bat newer repo XDG_CACHE_HOME="$bat_home/xdg")"
expect "zshrc finds bat's cache under ~/.cache when XDG_CACHE_HOME is relative" $'shell done\nbat cache --build' \
  "$(_zshrc_bat .cache/bat newer repo XDG_CACHE_HOME=xdg)"
expect "zshrc finds bat's cache at BAT_CACHE_PATH first" $'shell done\nbat cache --build' \
  "$(_zshrc_bat own newer repo XDG_CACHE_HOME="$bat_home/xdg" BAT_CACHE_PATH="$bat_home/own")"

# Inside tmux, zshrc has each prompt label the pane with its directory, and
# each line that runs label it with the machine an ssh command connects to,
# which the next prompt clears. Outside tmux, or where tmux is missing, it adds
# neither hook.
local tmux_bin="$scratch/tmux-bin"
mkdir -p "$tmux_bin"
print -r -- '#!/bin/sh' > "$tmux_bin/tmux"
chmod +x "$tmux_bin/tmux"
local tmux_hooks='print -r -- ${(M)precmd_functions:#_tmux*} / ${(M)preexec_functions:#_tmux*}'
expect "zshrc labels the tmux pane from a prompt hook and an ssh hook inside tmux" \
  '_tmux_label_dir _tmux_label_ssh / _tmux_label_ssh' \
  "$(_zshrc_signing "$tmux_hooks" PATH="$tmux_bin" TMUX_PANE=%1)"
expect "zshrc adds no tmux hook outside tmux" '/' "$(_zshrc_signing "$tmux_hooks" PATH="$tmux_bin")"
expect "zshrc adds no tmux hook where tmux is missing" '/' "$(_zshrc_signing "$tmux_hooks" TMUX_PANE=%1)"
