# _fold_fixups_rebase: the one rebase that folds Fixups, for gresign, its dry
# run and gwtland. Each check starts from a fresh repo: R1, which the rebase
# goes onto, then feat: z, feat: a, feat: b and a fixup! of feat: a.
local ffr ffr_base ffr_z
integer ffr_n=0
_ffr_repo() {  # a fresh repo in $ffr, with $ffr_base and $ffr_z set
  ffr="$sandbox/r$(( ++ffr_n ))"
  _root_repo "$ffr" 1
  local name
  for name in z a b; do
    print 1 > "$ffr/$name"
    _fixture_git -C "$ffr" add "$name"
    _fixture_git -C "$ffr" commit -qm "feat: $name"
  done
  print 2 > "$ffr/a"
  _fixture_git -C "$ffr" commit -qam "fixup! feat: a"
  ffr_base="$(git -C "$ffr" rev-parse HEAD~4)"
  ffr_z="$(git -C "$ffr" rev-parse HEAD~3)"
}
_ffr_run() {  # _ffr_run <arguments> [arg]...: fold in $ffr, with no ambient git config
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$ffr" \
    _isolated "_fold_fixups_rebase $1" "${@:2}" >>"$setup_log" 2>&1
}
_ffr_subjects() {  # the subjects after R1, oldest first
  git -C "$ffr" log --reverse --format=%s "$ffr_base..HEAD" | tr '\n' '|'
}

# Unsigned, whatever commit.gpgsign says: the gpg program here only fails
_ffr_repo
_fixture_git -C "$ffr" config commit.gpgsign true
_fixture_git -C "$ffr" config gpg.program false
_ffr_run '"$1"' "$ffr_base"
expect "_fold_fixups_rebase folds a fixup into its target, unsigned whatever commit.gpgsign says" \
  'rc=0 feat: z|feat: a|feat: b| a=2 N N N' \
  "rc=$? $(_ffr_subjects) a=$(git -C "$ffr" show HEAD:a) $(git -C "$ffr" log --format=%G? "$ffr_base..HEAD" | tr '\n' ' ' | sed 's/ $//')"
expect "_fold_fixups_rebase keeps the commits before the first one that changes, unsigned" \
  "$ffr_z" "$(git -C "$ffr" rev-parse HEAD~2)"

# git before 2.44 ignores --autosquash unless the rebase is interactive. This
# stand-in does the same on a newer git.
local ffr_old_git="$sandbox/old-git"
mkdir "$ffr_old_git"
print -r -- '#!/bin/sh
case " $* " in
  *" --interactive "*) ;;
  " rebase "*)
    for arg; do
      shift
      [ "$arg" = --autosquash ] || set -- "$@" "$arg"
    done
    ;;
esac
exec "'"${commands[git]}"'" "$@"' > "$ffr_old_git/git"
chmod +x "$ffr_old_git/git"
_ffr_repo
PATH="$ffr_old_git:$PATH" _ffr_run '"$1"' "$ffr_base"
expect "_fold_fixups_rebase folds on a git that folds only in an interactive rebase" \
  'feat: z|feat: a|feat: b|' "$(_ffr_subjects)"

# A fixup that does what a commit after its target does leaves that commit
# empty, and the rebase drops it and goes on, where an interactive one stops:
# the fixup of feat: b adds h, which feat: h added after it
_ffr_repo
_fixture_git -C "$ffr" reset -q --hard HEAD~1
print h > "$ffr/h"
_fixture_git -C "$ffr" add h
_fixture_git -C "$ffr" commit -qm 'feat: h'
_fixture_git -C "$ffr" rm -q h
_fixture_git -C "$ffr" commit -qm 'feat: no h'
print h > "$ffr/h"
_fixture_git -C "$ffr" add h
_fixture_git -C "$ffr" commit -q --fixup HEAD~2
_ffr_run '"$1"' "$ffr_base"
expect "_fold_fixups_rebase drops a commit that folding leaves empty, and goes on" \
  'rc=0 feat: z|feat: a|feat: b|feat: no h|' "rc=$? $(_ffr_subjects)"

# rebase.updateRefs moves a branch stacked inside the range, unless the caller
# says no other branch moves
_ffr_repo
_fixture_git -C "$ffr" config rebase.updateRefs true
_fixture_git -C "$ffr" branch stacked HEAD~1
local ffr_stacked="$(git -C "$ffr" rev-parse stacked)"
_ffr_run '--no-update-refs "$1"' "$ffr_base"
expect "_fold_fixups_rebase --no-update-refs moves no other branch" \
  "$ffr_stacked" "$(git -C "$ffr" rev-parse stacked)"
_ffr_repo
_fixture_git -C "$ffr" config rebase.updateRefs true
_fixture_git -C "$ffr" branch stacked HEAD~1
_ffr_run '"$1"' "$ffr_base"
expect "_fold_fixups_rebase moves a stacked branch as rebase.updateRefs says" \
  "$(git -C "$ffr" rev-parse HEAD)" "$(git -C "$ffr" rev-parse stacked)"

# --sign rewrites and signs every commit after the one it goes onto, with a
# throwaway SSH key, so no key of the user's is ever touched
_ffr_repo
ssh-keygen -q -t ed25519 -N '' -C t@t -f "$sandbox/key" >>"$setup_log" 2>&1
print -r -- "t@t $(<"$sandbox/key.pub")" > "$sandbox/allowed_signers"
_fixture_git -C "$ffr" config gpg.format ssh
_fixture_git -C "$ffr" config user.signingkey "$sandbox/key"
_fixture_git -C "$ffr" config gpg.ssh.allowedSignersFile "$sandbox/allowed_signers"
_ffr_run '--sign "$1"' "$ffr_base"
expect "_fold_fixups_rebase --sign folds and signs every commit after the one it goes onto" \
  'feat: z|feat: a|feat: b| G G G' \
  "$(_ffr_subjects) $(git -C "$ffr" log --format=%G? "$ffr_base..HEAD" | tr '\n' ' ' | sed 's/ $//')"

# An empty commit to go onto rewrites the root commit too
_ffr_repo
_ffr_run '""'
expect "_fold_fixups_rebase with no commit to go onto rewrites from the root" \
  'R1|feat: z|feat: a|feat: b|' "$(git -C "$ffr" log --reverse --format=%s | tr '\n' '|')"

_ffr_repo
expect "_fold_fixups_rebase leaves no globals behind" '' \
  "$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null TESTCWD="$ffr" _leak_diff "_fold_fixups_rebase $ffr_base")"
