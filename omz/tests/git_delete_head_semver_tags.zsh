# git_delete_head_semver_tags deletes the local semver tags on HEAD, and takes
# no argument but -h and --help: one it ignored, such as --dry-run, would
# delete a tag the caller meant to keep. Each repo is a fresh chain of commits
# R1, R2, with v1.2.3, 2.0.0 and two tags that are not a version on HEAD, and
# v1.0.0 on the commit before it.
local tags_out tags_flag tags_repo
local tags_all=$'2.0.0\nrelease\nv1.0.0\nv1.2.3\nv1.2.3-rc.1'
integer tags_n=0

_tags_repo() {  # _tags_repo <dir>
  _root_repo "$1" 2
  _fixture_git -C "$1" tag v1.0.0 HEAD~1
  local tag
  for tag in v1.2.3 2.0.0 v1.2.3-rc.1 release; do
    _fixture_git -C "$1" tag "$tag"
  done
}

# An argument it does not know is refused before anything is deleted
_tags_repo "$sandbox/refuse"
tags_out="$(TESTCWD="$sandbox/refuse" _isolated 'git_delete_head_semver_tags --dry-run 2>&1 >/dev/null; print -r -- "status $?"')"
expect "git_delete_head_semver_tags --dry-run gives a usage error on stderr" \
  $'🔴 git_delete_head_semver_tags: unexpected argument: --dry-run\nRun \'git_delete_head_semver_tags --help\' for usage.\nstatus 1' \
  "$tags_out"
expect "git_delete_head_semver_tags --dry-run deletes no tag" \
  "$tags_all" "$(git -C "$sandbox/refuse" tag)"

# With no argument, as czbnt calls it, the semver tags on HEAD go and no other
_tags_repo "$sandbox/delete"
TESTCWD="$sandbox/delete" _isolated 'git_delete_head_semver_tags' >/dev/null 2>&1
expect "git_delete_head_semver_tags succeeds" 0 "$?"
expect "git_delete_head_semver_tags deletes only the semver tags on HEAD" \
  $'release\nv1.0.0\nv1.2.3-rc.1' "$(git -C "$sandbox/delete" tag)"

# --help and -h show the usage and delete nothing. Without TERM, as under cron,
# the help is folded to 80 columns rather than lost.
for tags_flag in --help -h; do
  tags_repo="$sandbox/help$(( ++tags_n ))"
  _tags_repo "$tags_repo"
  tags_out="$(unset TERM; TESTCWD="$tags_repo" _isolated "git_delete_head_semver_tags $tags_flag" 2>&1)"
  expect "git_delete_head_semver_tags $tags_flag shows its usage and succeeds" \
    'Usage: git_delete_head_semver_tags status 0' "${${(@f)tags_out}[1]} status $?"
  expect "git_delete_head_semver_tags $tags_flag deletes no tag" \
    "$tags_all" "$(git -C "$tags_repo" tag)"
done

_tags_repo "$sandbox/leak"
expect "git_delete_head_semver_tags leaves no globals behind" '' \
  "$(TESTCWD="$sandbox/leak" _leak_diff 'git_delete_head_semver_tags')"
