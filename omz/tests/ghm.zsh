# covers: git/git-template/hooks/post-merge omz/completions/_ghm
#
# ghm runs gh pr merge -d, which pulls the default branch partway through its
# output, and shows what this repo's post-merge hook said at the end instead. gh
# is a stand-in that prints its arguments, pulls for real as gh does, prints a
# line after the pull and exits with $GHM_RC. Each clone is one commit behind an
# origin whose main names a version with no tag.
local ghm_bin="$sandbox/ghm-bin" ghm_tmp="$sandbox/ghm-tmp"
local ghm_reminder='🏷️ v1.1.0 is not tagged on main yet: run czt to tag it and push it'
mkdir -p "$ghm_bin" "$ghm_tmp"
cat > "$ghm_bin/gh" <<'SH'
#!/bin/sh
echo "gh $*"
git pull -q --ff-only origin main
echo '✓ Deleted remote branch'
exit "${GHM_RC:-0}"
SH
chmod +x "$ghm_bin/gh"

_ghm_version() {  # _ghm_version <version>: commit it on the seed's main and push
  print -rl -- 'commitizen:' "  version: $1" '  tag_format: v$version' > "$sandbox/seed/.cz.yaml"
  _fixture_git -C "$sandbox/seed" add .cz.yaml
  _fixture_git -C "$sandbox/seed" commit -qm "bump: version $1"
  _fixture_git -C "$sandbox/seed" push -q "$sandbox/up.git" main
}
_ghm_clone() {  # _ghm_clone <dir>: a clone of origin as it is now, with this repo's hooks
  _fixture_git clone -q "$sandbox/up.git" "$1"
  _fixture_git -C "$1" config core.hooksPath "$repo/git/git-template/hooks"
}
_ghm_run() {  # _ghm_run <dir> <snippet>: its output, stderr included, then its status
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TMPDIR="$ghm_tmp" \
    PATH="$ghm_bin:$PATH" TESTCWD="$1" \
    ${ghm_isolated:-_isolated} "$with_colours { $2 } 2>&1"'; print -r -- "status $?"' | _name_styles
}
_ghm_run_in_terminal() {  # the same on a terminal
  local ghm_isolated=_isolated_terminal
  _ghm_run "$@"
}

_fixture_git init -q --bare -b main "$sandbox/up.git"
_fixture_git init -q -b main "$sandbox/seed"
_fixture_identity "$sandbox/seed"
_ghm_version 1.0.0
local ghm_clone
for ghm_clone in merge failed pull leak merge-{colour,plain,dumb} pull-{colour,plain,dumb}; do _ghm_clone "$sandbox/$ghm_clone"; done
_ghm_version 1.1.0

expect "ghm passes its arguments on, and ends with the tag reminder below a blank line" \
  $'gh pr merge -d -m 42\n✓ Deleted remote branch\n\n'"$ghm_reminder"$'\nstatus 0' \
  "$(_ghm_run "$sandbox/merge" 'ghm -m 42')"
# The same clone again: there is nothing to pull, so the hook does not run
expect "ghm adds nothing to gh's output when the hook has nothing to say" \
  $'gh pr merge -d\n✓ Deleted remote branch\nstatus 0' \
  "$(_ghm_run "$sandbox/merge" ghm)"
# gh can merge and pull, then fail to delete the remote branch
expect "ghm returns gh's status, and still shows the reminder" \
  $'gh pr merge -d\n✓ Deleted remote branch\n\n'"$ghm_reminder"$'\nstatus 3' \
  "$(GHM_RC=3 _ghm_run "$sandbox/failed" ghm)"
expect "ghm leaves no temporary file behind" '' "$(ls -A -- "$ghm_tmp")"
expect "a plain git pull still prints the reminder itself" \
  "$ghm_reminder"$'\nstatus 0' \
  "$(_ghm_run "$sandbox/pull" 'git pull -q --ff-only origin main')"

# In a terminal the line is green, as omz prints 🏷️ lines, and czt bold. The
# checks above have the same colour variables and no terminal.
local ghm_coloured='<green>🏷️ v1.1.0 is not tagged on main yet: run <bold>czt<reset><green> to tag it and push it<reset>'
expect "ghm colours the reminder in a terminal" \
  $'gh pr merge -d\n✓ Deleted remote branch\n\n'"$ghm_coloured"$'\nstatus 0' \
  "$(_ghm_run_in_terminal "$sandbox/merge-colour" ghm)"
expect "ghm leaves the reminder plain with NO_COLOR" \
  $'gh pr merge -d\n✓ Deleted remote branch\n\n'"$ghm_reminder"$'\nstatus 0' \
  "$(NO_COLOR=1 _ghm_run_in_terminal "$sandbox/merge-plain" ghm)"
expect "ghm leaves the reminder plain in a dumb terminal" \
  $'gh pr merge -d\n✓ Deleted remote branch\n\n'"$ghm_reminder"$'\nstatus 0' \
  "$(_ghm_run_in_terminal "$sandbox/merge-dumb" 'TERM=dumb ghm')"
expect "a plain git pull colours the reminder the same way in a terminal" \
  "$ghm_coloured"$'\nstatus 0' \
  "$(_ghm_run_in_terminal "$sandbox/pull-colour" 'git pull -q --ff-only origin main')"
expect "a plain git pull leaves the reminder plain with NO_COLOR" \
  "$ghm_reminder"$'\nstatus 0' \
  "$(NO_COLOR=1 _ghm_run_in_terminal "$sandbox/pull-plain" 'git pull -q --ff-only origin main')"
expect "a plain git pull leaves the reminder plain in a dumb terminal" \
  "$ghm_reminder"$'\nstatus 0' \
  "$(_ghm_run_in_terminal "$sandbox/pull-dumb" 'TERM=dumb git pull -q --ff-only origin main')"

expect "ghm --help after another argument shows its usage and runs no gh" \
  'Usage: ghm [<gh pr merge argument>...]' \
  "${${(f)"$(_ghm_run "$sandbox/merge" 'ghm 42 --help')"}[1]}"
expect "ghm leaves no globals behind" '' \
  "$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null PATH="$ghm_bin:$PATH" \
     TESTCWD="$sandbox/leak" _leak_diff ghm)"

# The completion hands gh's own the command line that ghm runs
expect "_ghm completes as gh pr merge -d, at the same word" 'gh pr merge -d 42 --sq at 6' \
  "$(_isolated '
    _gh() { print -r -- "$words at $CURRENT" }
    words=(ghm 42 --sq) CURRENT=3
    source "${fdir:h}/completions/_ghm"')"
