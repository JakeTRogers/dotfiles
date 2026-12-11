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

# In a commitizen repo the versions come from .cz.yaml on origin's default
# branch, and each goes on the commit that brought it in. _czt_fixture builds
# that history on the bare $cz_up, as GitHub would after three pull requests:
#   R1  version 0.1.0, never tagged, older than the newest tag
#   R2  version 1.0.0, tagged v1.0.0
#   M1  merges a feature and the bump to 1.1.0
#   M2  merges the bump to 1.1.1
#   M3  merges a docs change, no bump
# $cz_w is a clone made at R2, left on a branch of its own: nothing in it knows
# about the merges until git_tag_semver fetches.
local cz_up cz_w cz_seed
local fake_gpg="$sandbox/fake-gpg"
# git signs through gpg.program and wants SIG_CREATED on its status fd. It
# writes the tag to the program's stdin, and a stub that exits without reading
# it can close the pipe first: git then fails the signing on EPIPE.
cat > "$fake_gpg" <<'GPG'
#!/bin/sh
cat >/dev/null
printf '\n[GNUPG:] SIG_CREATED D 1 8 00 0 X\n' >&2
printf -- '-----BEGIN PGP SIGNATURE-----\nfake\n-----END PGP SIGNATURE-----\n'
GPG
chmod +x "$fake_gpg"

# _czt_fixture <name> [pyproject]: a fresh copy of that history in $sandbox/<name>,
# with the config in .cz.yaml, or in pyproject.toml among tables that hold keys
# of the same names, below values whose lines look like a table's header or a key
_czt_fixture() {
  cz_up="$sandbox/$1/up.git" cz_w="$sandbox/$1/w" cz_seed="$sandbox/$1/seed"
  local format=${2:-yaml}
  (
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
    set -e
    _cz_yaml() { printf -- '---\ncommitizen:\n  name: cz_conventional_commits\n  tag_format: v$version\n  version: %s\n  version_scheme: semver\n' "$1" > .cz.yaml }
    _cz_pyproject() {
      cat > pyproject.toml <<TOML
[project]
name = "demo"
version = "9.9.9"

[tool.commitizen]
style = [
    ["qmark"]
]
bump_message = """
bump: version \$current_version → \$new_version

version = "8.8.8"
[skip ci]
"""
tag_format = 'v\$version'
version="$1"  # cz bump writes this

[tool.other]
version_provider = "uv"
TOML
    }
    _pr() {  # _pr <branch> <version or ""> : a branch off main, merged with a merge commit
      git checkout -qb "$1" main
      print "$1" > "$1.txt"; git add -A; git commit -qm "feat: $1"
      if [[ -n $2 ]]; then _cz_$format "$2"; git add -A; git commit -qm "bump: version $2"; fi
      git checkout -q main
      git merge -q --no-ff "$1" -m "Merge pull request from $1"
    }
    git init -q --bare -b main "$cz_up"
    git init -q -b main "$cz_seed"
    cd "$cz_seed"
    _fixture_identity "$cz_seed"
    git remote add origin "$cz_up"
    _cz_$format 0.1.0; git add -A; git commit -qm R1
    _cz_$format 1.0.0; git add -A; git commit -qm R2
    git tag -a v1.0.0 -m v1.0.0
    git push -q origin main v1.0.0
    git clone -q "$cz_up" "$cz_w"
    _fixture_identity "$cz_w"
    git -C "$cz_w" checkout -qb work
    _pr a 1.1.0
    _pr b 1.1.1
    _pr c ''
    git push -q origin main
  ) >"$setup_log" 2>&1 || _fixture_failed "commitizen repo"
}
_czt() {  # $1 = snippet; its combined output, run in $cz_w with no ambient git config
  (
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
    export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=gpg.program GIT_CONFIG_VALUE_0="$fake_gpg"
    TESTCWD="$cz_w" _isolated "$1" 2>&1
  )
}
_origin_tag() {  # the commit tag $1 names on origin, or "missing"
  git -C "$cz_up" rev-parse --verify --quiet "refs/tags/$1^{commit}" || print missing
}
_origin_tags() {  # every tag on origin, lowest version first whatever tag.sort says
  print -r -- ${(f)"$(git -C "$cz_up" for-each-ref --sort=version:refname --format='%(refname:short)' refs/tags)"}
}
_seed_rev() { git -C "$cz_seed" rev-parse "$1" }
local cz_out cz_rc

_czt_fixture backfill
cz_out="$(_czt 'git_tag_semver --yes')"; cz_rc=$?
expect "git_tag_semver tags a commitizen repo's versions and pushes them" 0 "$cz_rc"
[[ $cz_rc == 0 ]] || print -r -- "$cz_out" | sed 's/^/       /'
expect "git_tag_semver tags the newest version on the merge that brought it in, not the tip" \
  "$(_seed_rev main~1)" "$(_origin_tag v1.1.1)"
expect "git_tag_semver backfills an older untagged version on its own merge" \
  "$(_seed_rev main~2)" "$(_origin_tag v1.1.0)"
expect "git_tag_semver leaves versions older than the newest tag alone" \
  missing "$(_origin_tag v0.1.0)"
expect "git_tag_semver leaves no globals behind" '' \
  "$(export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
     TESTCWD="$cz_w" _leak_diff 'git_tag_semver --dry-run')"

_czt_fixture one
cz_out="$(_czt "git_tag_semver $(_seed_rev main~2) --yes")"; cz_rc=$?
expect "git_tag_semver given a commit tags the version it brought in" \
  "0 $(_seed_rev main~2) missing" "$cz_rc $(_origin_tag v1.1.0) $(_origin_tag v1.1.1)"
cz_out="$(_czt "git_tag_semver $(_seed_rev main) --yes")"; cz_rc=$?
expect "git_tag_semver refuses a commit that brought in no version" \
  "1 missing" "$cz_rc $(_origin_tag v1.1.1)"

# A single-branch clone of another branch never fetches the default branch,
# whose remote-tracking ref stays wherever the clone left it
_czt_fixture single
_fixture_git -C "$cz_w" config remote.origin.fetch '+refs/heads/feature/*:refs/remotes/origin/feature/*'
cz_out="$(_czt 'git_tag_semver --yes')"; cz_rc=$?
expect "git_tag_semver fetches the default branch that a single-branch clone leaves out" \
  "0 $(_seed_rev main~1)" "$cz_rc $(_origin_tag v1.1.1)"

# An empty origin has no default branch, but major/minor/patch needs none
cz_up="$sandbox/empty/up.git" cz_w="$sandbox/empty/w"
_fixture_git init -q --bare -b main "$cz_up"
_root_repo "$cz_w" 1
_fixture_git -C "$cz_w" remote add origin "$cz_up"
cz_out="$(_czt 'git_tag_semver patch --yes')"; cz_rc=$?
expect "git_tag_semver tags and pushes the first version to an empty origin" \
  "0 $(git -C "$cz_w" rev-parse HEAD)" "$cz_rc $(_origin_tag 0.0.1)"

_czt_fixture side
cz_out="$(_czt "git_tag_semver $(_seed_rev a) --yes")"; cz_rc=$?
expect "git_tag_semver refuses a pull request's bump commit, which is off the first-parent history" \
  "1 missing" "$cz_rc $(_origin_tag v1.1.0)"

# Plain cz bump tags the bump commit, and that tag can reach origin before the
# pull request merges. The merge then brings in a version that is tagged on one
# of its ancestors, which is released, not in conflict.
_czt_fixture bumped
_fixture_git -C "$cz_seed" tag -a v1.1.0 -m v1.1.0 a
_fixture_git -C "$cz_seed" push -q origin v1.1.0
cz_out="$(_czt 'git_tag_semver --yes')"; cz_rc=$?
expect "git_tag_semver tags the next version when the last one is tagged on its bump commit" \
  "0 $(_seed_rev main~1) $(_seed_rev a)" "$cz_rc $(_origin_tag v1.1.1) $(_origin_tag v1.1.0)"
cz_out="$(_czt "git_tag_semver $(_seed_rev main~2) --yes")"; cz_rc=$?
expect "git_tag_semver given a commit says where its version is already tagged" \
  "0 🔵 v1.1.0 is already tagged on ${$(_seed_rev a)[1,7]}." "$cz_rc $cz_out"

# A renamed config names its version for the first time on the renaming commit,
# though the release before it is what brought that version in
_czt_fixture moved
(
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
  set -e
  cd "$cz_seed"
  git tag -a v1.1.1 -m v1.1.1 main~1
  git mv .cz.yaml cz.yaml; git commit -qm "refactor: rename the config"
  sed -i 's/version: 1.1.1/version: 1.2.0/' cz.yaml; git commit -qam "bump: version 1.2.0"
  print d > d.txt; git add -A; git commit -qm "docs: d"
  git push -q origin main v1.1.1
) >>"$setup_log" 2>&1 || _fixture_failed "renamed config"
cz_out="$(_czt 'git_tag_semver --yes')"; cz_rc=$?
expect "git_tag_semver tags the next version after the config was renamed" \
  "0 $(_seed_rev main~1) $(_seed_rev main~4)" "$cz_rc $(_origin_tag v1.2.0) $(_origin_tag v1.1.1)"

# A tag on a commit the merge does not contain is a real conflict
_czt_fixture stray
_fixture_git -C "$cz_seed" checkout -q -b stray main~3
_fixture_git -C "$cz_seed" commit -q --allow-empty -m stray
_fixture_git -C "$cz_seed" tag -a v1.1.0 -m v1.1.0 stray
_fixture_git -C "$cz_seed" push -q origin v1.1.0
cz_out="$(_czt 'git_tag_semver --yes')"; cz_rc=$?
expect "git_tag_semver stops when origin has a version's tag outside that history" \
  "1 $(_seed_rev stray) missing" "$cz_rc $(_origin_tag v1.1.0) $(_origin_tag v1.1.1)"

# The same history with the config in pyproject.toml. The last commit changes
# that file, but not the version commitizen keeps in it.
_czt_fixture pyproject pyproject
_fixture_git -C "$cz_seed" checkout -q main
sed -i 's/9\.9\.9/9.9.10/' "$cz_seed/pyproject.toml"
_fixture_git -C "$cz_seed" commit -qam "build: change another version"
_fixture_git -C "$cz_seed" push -q origin main
cz_out="$(_czt 'git_tag_semver --yes')"; cz_rc=$?
expect "git_tag_semver tags the versions in pyproject.toml's [tool.commitizen], and no others" \
  "0 $(_seed_rev main~3) $(_seed_rev main~2) v1.0.0 v1.1.0 v1.1.1" \
  "$cz_rc $(_origin_tag v1.1.0) $(_origin_tag v1.1.1) $(_origin_tags)"

# uv keeps the version in this same file, but in [project]
_fixture_git -C "$cz_seed" checkout -q main
sed -i 's/^version=.*/&\nversion_provider = "uv"/' "$cz_seed/pyproject.toml"
_fixture_git -C "$cz_seed" commit -qam "build: let uv keep the version"
_fixture_git -C "$cz_seed" push -q origin main
cz_out="$(_czt 'git_tag_semver --yes')"; cz_rc=$?
expect "git_tag_semver refuses a version another provider keeps, naming the table it reads" \
  "1 🔴 git_tag_semver: the version is kept by uv, not in pyproject.toml's [tool.commitizen]" "$cz_rc $cz_out"

# Commitizen reads pyproject.toml only when there is no config file of its own
_czt_fixture both
_fixture_git -C "$cz_seed" checkout -q main
printf '[tool.commitizen]\ntag_format = "$version"\nversion = "5.0.0"\n' > "$cz_seed/pyproject.toml"
_fixture_git -C "$cz_seed" add pyproject.toml
_fixture_git -C "$cz_seed" commit -qm "build: add pyproject.toml"
_fixture_git -C "$cz_seed" push -q origin main
cz_out="$(_czt 'git_tag_semver --yes')"; cz_rc=$?
expect "git_tag_semver reads .cz.yaml rather than pyproject.toml when both have a config" \
  "0 v1.0.0 v1.1.0 v1.1.1" "$cz_rc $(_origin_tags)"
