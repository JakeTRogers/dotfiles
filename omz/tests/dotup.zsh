# covers: omz/completions/_dotup
#
# dotup, in a fixture home whose ~/.zshrc links into a Checkout cloned from a
# local upstream. The Checkout's install.sh is a stand-in Installer that logs
# its arguments and the commit it ran at to $dotup_log, and exits with
# $DOTUP_INSTALL_STATUS. _dotup_reload, which would replace the shell, is
# stood in for by a function that logs "reload". Each run first checks that
# ~/.zshrc leads into the sandbox, so the real Checkout's Installer is never
# reached, and drops the ambient git config, whose hooks a pull would run.
local home="$sandbox/home"
local checkout="$home/dotfiles" dotup_log="$sandbox/dotup.log" dotup_out="$sandbox/dotup.out"
(
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
  set -e
  git init -q --bare -b main "$sandbox/up.git"
  git init -q -b main "$sandbox/seed"
  cd "$sandbox/seed" || exit 1
  git config user.email t@t; git config user.name t; git config commit.gpgsign false
  mkdir omz; print zshrc > omz/zshrc
  cat > install.sh <<'SH'
#!/bin/sh
echo "install.sh ($*) at $(git -C "$(dirname "$0")" log -1 --format=%s)" >> "$DOTUP_LOG"
exit "${DOTUP_INSTALL_STATUS:-0}"
SH
  chmod +x install.sh
  printf '%s\n' '# The Tool list' '' '# name command mode needs' \
    'git  git  minimal -' 'tmux tmux full    git' > tools.list
  git add -A; git commit -qm C1
  git push -q "$sandbox/up.git" main
  git clone -q "$sandbox/up.git" "$checkout"
  ln -s "$checkout/omz/zshrc" "$home/.zshrc"
) >"$setup_log" 2>&1 || _fixture_failed dotup
_fixture_identity "$checkout"

_dotup_upstream() {  # _dotup_upstream <subject>: a new commit on origin's main
  _fixture_git -C "$sandbox/seed" commit -q --allow-empty -m "$1"
  _fixture_git -C "$sandbox/seed" push -q "$sandbox/up.git" main
}
_dotup_in_home() {  # _dotup_in_home <snippet> [argument...]: run it in the fixture home
  HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_STATE_HOME="$home/.local/state" \
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null DOTUP_LOG="$dotup_log" \
    _isolated '
      [[ ${${:-$HOME/.zshrc}:A} == ${1:A}/* ]] || { print -r -- "not the fixture home"; exit 99; }
      shift
      _dotup_reload() { print -r -- reload >> "$DOTUP_LOG" }
      '"$1" "$sandbox" "${@:2}"
}
_dotup_run() {  # _dotup_run [dotup argument...]: its status, then the log; its output goes to $dotup_out
  : > "$dotup_log"
  _dotup_in_home 'dotup "$@"' "$@" > "$dotup_out" 2>&1
  print -r -- "status $?"
  cat -- "$dotup_log"
}
_dotup_said() {  # _dotup_said <text>: how many lines of the last run's output have it
  grep -cF -- "$1" "$dotup_out"
}
_dotup_head() {  # the subject of the Checkout's HEAD
  git -C "$checkout" log -1 --format=%s
}

# On the default branch with a clean work tree: pull, run the Installer, reload
_dotup_upstream C2
expect "dotup pulls, then runs the Installer with no arguments and reloads the shell" \
  $'status 0\ninstall.sh () at C2\nreload' "$(_dotup_run)"
expect "dotup brings the Checkout to origin's default branch" C2 "$(_dotup_head)"
expect "dotup says it is pulling" 1 "$(_dotup_said '🔵 dotup: pulling main in ~/dotfiles')"
expect "dotup passes its other arguments to the Installer, in order" \
  $'status 0\ninstall.sh (full --exclude neovim) at C2\nreload' "$(_dotup_run full --exclude neovim)"
expect "dotup names the Installer and its arguments before running it" 1 \
  "$(_dotup_said '🔵 dotup: running ~/dotfiles/install.sh full --exclude neovim')"
expect "dotup --no-reload keeps the shell" \
  $'status 0\ninstall.sh (minimal) at C2' "$(_dotup_run --no-reload minimal)"

# --no-pull leaves the Checkout where it is, and says nothing of it
_dotup_upstream C3
_fixture_git -C "$checkout" fetch -q origin
expect "dotup --no-pull runs the Installer on the Checkout as it is" \
  $'status 0\ninstall.sh () at C2\nreload' "$(_dotup_run --no-pull)"
expect "dotup --no-pull does not pull" C2 "$(_dotup_head)"
expect "dotup --no-pull does not say the pull was left out" 0 "$(_dotup_said 'left out')"

# The Installer fails: its status, and no reload
expect "dotup returns the status of an Installer that fails, and keeps the shell" \
  $'status 3\ninstall.sh () at C2' "$(DOTUP_INSTALL_STATUS=3 _dotup_run --no-pull)"
expect "dotup says the Installer failed" 1 \
  "$(_dotup_said '🔴 dotup: the Installer failed with status 3, so the shell was not reloaded')"

# Anywhere but a clean default branch the pull is left out, with a line saying
# why, and the Installer runs on the work in progress
_fixture_git -C "$checkout" checkout -q -b topic
expect "dotup on another branch runs the Installer without pulling" \
  $'status 0\ninstall.sh () at C2\nreload' "$(_dotup_run)"
expect "dotup on another branch says the pull was left out" 1 \
  "$(_dotup_said '⏭️ dotup: ~/dotfiles is on topic, not main, so the pull was left out')"
_fixture_git -C "$checkout" checkout -q --detach main
expect "dotup with a detached HEAD runs the Installer without pulling" \
  $'status 0\ninstall.sh () at C2\nreload' "$(_dotup_run)"
expect "dotup with a detached HEAD says the pull was left out" 1 \
  "$(_dotup_said '⏭️ dotup: ~/dotfiles has a detached HEAD, so the pull was left out')"
_fixture_git -C "$checkout" checkout -q main
print changed >> "$checkout/omz/zshrc"
expect "dotup with local changes runs the Installer without pulling" \
  $'status 0\ninstall.sh () at C2\nreload' "$(_dotup_run)"
expect "dotup with local changes says the pull was left out" 1 \
  "$(_dotup_said '⏭️ dotup: ~/dotfiles has local changes, so the pull was left out')"
_fixture_git -C "$checkout" checkout -q -- omz/zshrc
_fixture_git -C "$checkout" remote set-head origin -d
expect "dotup without origin/HEAD runs the Installer without pulling" \
  $'status 0\ninstall.sh () at C2\nreload' "$(_dotup_run)"
expect "dotup without origin/HEAD says the pull was left out" 1 \
  "$(_dotup_said '⏭️ dotup: ~/dotfiles has no origin/HEAD to name its default branch, so the pull was left out')"
_fixture_git -C "$checkout" remote set-head origin main

# An untracked file is not a local change: the pull goes ahead
print new > "$checkout/untracked"
expect "dotup pulls with an untracked file in the Checkout" \
  $'status 0\ninstall.sh () at C3\nreload' "$(_dotup_run)"
rm -f "$checkout/untracked"

# A shell started from a git hook inherits GIT_DIR, which would point the pull
# and the Installer's git at another repository
_root_repo "$sandbox/other" 1
_dotup_upstream C4
expect "dotup pulls the Checkout, not an inherited GIT_DIR" \
  $'status 0\ninstall.sh () at C4\nreload' "$(GIT_DIR="$sandbox/other/.git" _dotup_run)"

# A pull that fails stops dotup before the Installer: here the Checkout's main
# has a commit of its own, and origin's main has moved on
_fixture_git -C "$checkout" commit -q --allow-empty -m L1
_dotup_upstream C5
expect "dotup stops at a pull that fails, without running the Installer" \
  'status 1' "$(_dotup_run)"
expect "dotup says the pull failed" 1 \
  "$(_dotup_said '🔴 dotup: the pull failed, so the Installer did not run')"
expect "dotup leaves the Checkout where it was when the pull fails" L1 "$(_dotup_head)"
_fixture_git -C "$checkout" reset -q --hard origin/main

# No Checkout to find
mv "$home/.zshrc" "$home/.zshrc.moved"
print zshrc > "$home/.zshrc"
expect "dotup refuses when ~/.zshrc leads to no Checkout, and runs nothing" 'status 1' "$(_dotup_run)"
expect "dotup says why it found no Checkout" 1 \
  "$(_dotup_said '🔴 dotup: ~/.zshrc does not link to omz/zshrc in a Checkout, so there is no Installer to run')"
mv -f "$home/.zshrc.moved" "$home/.zshrc"

expect "dotup --help runs nothing" $'status 0' "$(_dotup_run --help)"
expect "dotup --help shows the usage" 1 \
  "$(_dotup_said 'Usage: dotup [--no-pull] [--no-reload] [<Installer argument>...]')"

# The reload itself: a shell that is not interactive, as a script's is, is
# not replaced, since a new zsh would read the script's input as commands
expect "the reload leaves a shell that is not interactive as it is" \
  $'⏭️ dotup: this shell is not interactive, so it was not reloaded\nstill here' \
  "$(HOME="$home" _isolated '_dotup_reload; print -r -- still here' 2>&1)"

# The completion offers the Tools in the Checkout's Tool list after
# --exclude and --include
expect "dotup's completion offers the Tools from the Checkout's Tool list" $'git\ntmux' \
  "$(HOME="$home" _isolated '
    fpath=("${fdir:h}/completions" $fpath)
    autoload -Uz _dotup
    _arguments() { __dotup_tools }
    compadd() { [[ $1 == -a ]] && print -rl -- ${(P)2} }
    _dotup' 2>&1)"

# The snippet's output is discarded, so a home that is not the fixture's shows
# up as a global instead
expect "dotup leaves no globals behind" '' \
  "$(HOME="$home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null DOTUP_LOG="$dotup_log" \
    _leak_diff "if [[ \${\${:-\$HOME/.zshrc}:A} == ${(q)sandbox:A}/* ]]; then
        _dotup_reload() { : }; dotup; dotup --no-pull --no-reload full
      else
        typeset -g not_the_fixture_home=1
      fi")"
