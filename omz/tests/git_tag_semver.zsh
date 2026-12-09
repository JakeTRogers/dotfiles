# covers: omz/completions/_git_tag_semver
#
# The completion offers HEAD, then commits newest first. It runs the real
# completion function, with _arguments and _describe stubbed so no ZLE session
# is needed.
_fixture_default_branch "$sandbox"
local w="$sandbox/w"
expect "git_tag_semver completes HEAD and newest-first hashes on the first call" \
  "HEAD"$'\n'"$(git -C "$w" log --format=%h | paste -sd $'\n')" \
  "$(TESTCWD="$w" _isolated '
     fpath=("${fdir:h}/completions" $fpath)
     autoload -Uz _git_tag_semver
     _arguments() { __git_tag_semver_commits }
     _describe() {
       [[ "$1" == -V ]] || { print -r -- "sorted completion"; return 1; }
       print -rl -- "${(@P)argv[-1]}"
     }
     _git_tag_semver' | cut -d: -f1)"
