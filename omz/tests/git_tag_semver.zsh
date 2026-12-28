# covers: omz/completions/_git_tag_semver
#
# tests/_git_history.zsh checks the completion.
_fixture_default_branch "$sandbox"
local w="$sandbox/w"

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

# _czt_fixture <name> [pyproject|uv|pep621]: a fresh copy of that history in
# $sandbox/<name>, with the config in .cz.yaml, or in pyproject.toml among tables
# that hold keys of the same names, below values whose lines look like a table's
# header or a key. With uv or pep621, that provider keeps the version there, in
# [project].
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
version_provider = "poetry"
TOML
    }
    _cz_project() {  # _cz_project <version> <provider>
      cat > pyproject.toml <<TOML
[project.scripts]
version = "5.5.5"

[tool.first]
version = "6.6.6"

[project]
name = "demo"
description = """
[tool.commitizen]
version = "7.7.7"
"""
dependencies = [
    "one>=1",
]
version = '$1'  # cz bump writes this

[tool.commitizen]
version_provider = "$2"
version = "8.8.8"
tag_format = "v\$version"

[tool.last]
version = "9.9.9"
version_provider = "poetry"
TOML
    }
    _cz_uv() { _cz_project "$1" uv }
    _cz_pep621() { _cz_project "$1" pep621 }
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

# The same history with the version in [project], where these providers keep it.
# The last commit changes the file, but not that version.
local cz_provider
for cz_provider in uv pep621; do
  _czt_fixture $cz_provider $cz_provider
  _fixture_git -C "$cz_seed" checkout -q main
  sed -i 's/one>=1/one>=2/' "$cz_seed/pyproject.toml"
  _fixture_git -C "$cz_seed" commit -qam "build: update a dependency"
  _fixture_git -C "$cz_seed" push -q origin main
  cz_out="$(_czt 'git_tag_semver --yes')"; cz_rc=$?
  expect "git_tag_semver tags the versions the $cz_provider provider keeps in [project], and no others" \
    "0 $(_seed_rev main~3) $(_seed_rev main~2) v1.0.0 v1.1.0 v1.1.1" \
    "$cz_rc $(_origin_tag v1.1.0) $(_origin_tag v1.1.1) $(_origin_tags)"
  cz_out="$(_czt 'git_tag_semver --float --yes')"; cz_rc=$?
  expect "git_tag_semver --float follows the version the $cz_provider provider keeps in [project]" \
    "0 $(_seed_rev main~2) $(_seed_rev main~2) v1 v1.0.0 v1.1 v1.1.0 v1.1.1" \
    "$cz_rc $(_origin_tag v1) $(_origin_tag v1.1) $(_origin_tags)"
done

# A repo that switches to uv after those merges. Until then [project] holds
# versions that commitizen never wrote, 9.9.9 and then 9.9.10.
_czt_fixture switched pyproject
_fixture_git -C "$cz_seed" checkout -q main
sed -i 's/9\.9\.9/9.9.10/' "$cz_seed/pyproject.toml"
_fixture_git -C "$cz_seed" commit -qam "build: change another version"
sed -i 's/9\.9\.10/1.1.1/; s/^version=.*/version_provider = "uv"/' "$cz_seed/pyproject.toml"
_fixture_git -C "$cz_seed" commit -qam "build: let uv keep the version"
sed -i 's/1\.1\.1/1.2.0/' "$cz_seed/pyproject.toml"
_fixture_git -C "$cz_seed" commit -qam "bump: version 1.2.0"
_fixture_git -C "$cz_seed" push -q origin main
cz_out="$(_czt 'git_tag_semver --yes')"; cz_rc=$?
expect "git_tag_semver reads each commit's version from where its own provider keeps it" \
  "0 $(_seed_rev main~5) $(_seed_rev main~4) $(_seed_rev main) v1.0.0 v1.1.0 v1.1.1 v1.2.0" \
  "$cz_rc $(_origin_tag v1.1.0) $(_origin_tag v1.1.1) $(_origin_tag v1.2.0) $(_origin_tags)"

# poetry keeps the version in a table of its own
_czt_fixture poetry pyproject
_fixture_git -C "$cz_seed" checkout -q main
sed -i 's/^version=.*/&\nversion_provider = "poetry"/' "$cz_seed/pyproject.toml"
_fixture_git -C "$cz_seed" commit -qam "build: let poetry keep the version"
_fixture_git -C "$cz_seed" push -q origin main
cz_out="$(_czt 'git_tag_semver --yes')"; cz_rc=$?
expect "git_tag_semver refuses a version another provider keeps, naming it and those it reads" \
  "1 🔴 git_tag_semver: the version is kept by poetry; in pyproject.toml, only one that commitizen, uv or pep621 keeps is read" \
  "$cz_rc $cz_out"
# The same repo moves on from poetry to uv. What the file's other tables had as
# the version under poetry was never one, and the switch brings in uv's.
sed -i 's/9\.9\.9/0.9.0/; s/1\.1\.1/3.3.3/' "$cz_seed/pyproject.toml"
_fixture_git -C "$cz_seed" commit -qam "build: change versions poetry does not keep"
sed -i 's/version_provider = "poetry"/version_provider = "uv"/' "$cz_seed/pyproject.toml"
_fixture_git -C "$cz_seed" commit -qam "build: let uv keep the version"
_fixture_git -C "$cz_seed" push -q origin main
cz_out="$(_czt 'git_tag_semver --yes')"; cz_rc=$?
expect "git_tag_semver tags the version a switch brings in, though it is lower, and none from under a provider it does not read" \
  "0 $(_seed_rev main) v0.9.0 v1.0.0 v1.1.0 v1.1.1" "$cz_rc $(_origin_tag v0.9.0) $(_origin_tags)"

# In a file of its own, commitizen has no [project] to read
_czt_fixture yaml-uv
_fixture_git -C "$cz_seed" checkout -q main
print '  version_provider: uv' >> "$cz_seed/.cz.yaml"
_fixture_git -C "$cz_seed" commit -qam "build: let uv keep the version"
_fixture_git -C "$cz_seed" push -q origin main
cz_out="$(_czt 'git_tag_semver --yes')"; cz_rc=$?
expect "git_tag_semver refuses a .cz.yaml that names uv" \
  "1 🔴 git_tag_semver: the version is kept by uv, not in .cz.yaml" "$cz_rc $cz_out"
# Only the tip's provider decides that. The version in a .cz.yaml is read whatever
# provider an older commit names there, so each is tagged on its own commit, and
# the one that goes back to commitizen's own provider brings in none.
_czt_fixture yaml-switched
_fixture_git -C "$cz_seed" checkout -q main
sed -i 's/1\.1\.1/1.2.0/; $a\  version_provider: uv' "$cz_seed/.cz.yaml"
_fixture_git -C "$cz_seed" commit -qam "build: let uv keep the version"
sed -i 's/1\.2\.0/1.3.0/; s/uv$/npm/' "$cz_seed/.cz.yaml"
_fixture_git -C "$cz_seed" commit -qam "build: let npm keep the version"
sed -i '/version_provider/d' "$cz_seed/.cz.yaml"
_fixture_git -C "$cz_seed" commit -qam "build: let commitizen keep the version"
_fixture_git -C "$cz_seed" push -q origin main
cz_out="$(_czt "git_tag_semver $(_seed_rev main) --dry-run")"; cz_rc=$?
expect "git_tag_semver refuses a commit that only drops another provider from .cz.yaml" \
  "1 🔴 git_tag_semver: ${$(_seed_rev main)[1,7]} brought in no new version in .cz.yaml" "$cz_rc $cz_out"
cz_out="$(_czt 'git_tag_semver --yes')"; cz_rc=$?
expect "git_tag_semver tags a version in .cz.yaml on its own commit, whatever provider that commit names" \
  "0 $(_seed_rev main~2) $(_seed_rev main~1) v1.0.0 v1.1.0 v1.1.1 v1.2.0 v1.3.0" \
  "$cz_rc $(_origin_tag v1.2.0) $(_origin_tag v1.3.0) $(_origin_tags)"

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
