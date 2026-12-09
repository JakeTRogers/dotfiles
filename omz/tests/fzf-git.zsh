# covers: fzf/fzf-git.sh
#
# fzf-git.sh is vendored; the one change of ours checked here is the --no-sort
# its history pickers gained, so they keep git's newest-first order
local picker_command
_fixture_default_branch "$sandbox/default"
for picker_command in _fzf_git_stashes _fzf_git_lreflogs; do
  expect "$picker_command preserves history order while filtering" 'picker-order=preserved' \
    "$(TESTCWD="$sandbox/default/w" _isolated '
       source "${fdir:h:h}/fzf/fzf-git.sh" --run
       _fzf_git_fzf() {
         cat >/dev/null
         if (( ${argv[(Ie)--no-sort]} )); then
           print -r -- "picker-order=preserved" >&2
         else
           print -r -- "picker-order=sorted" >&2
         fi
       }
       '"$picker_command" 2>&1 | grep '^picker-order=')"
done
