# covers: git/git-template/hooks/post-merge git/git-template/hooks/pre-push
#
# repos prints a row for each repository under ~/gitrepos that needs attention,
# from what _repo_state says of it. Every check runs in a throwaway HOME of its
# own, $sandbox/<home>, whose repositories are clones of the bare $up, all of
# whose commits are someone else's. fd is a stand-in, and gh is one too, so that
# no check contacts GitHub.
local up="$sandbox/up.git" repos_bin="$sandbox/bin"
mkdir -p "$repos_bin"
_fd_stub "$repos_bin/fd"
# Answers a query as GitHub does: for each "<alias>: repository(owner: "<owner>",
# name: "<name>")" in it with what $GH_ANSWERS holds for <owner>/<name>, where
# "refused" is an error in its place, or that there is no such repository.
# $GH_LOG gets a line as it starts and as it ends, $GH_WAIT seconds later. With
# $GH_FAILS it only runs that.
cat > "$repos_bin/gh" <<'SH'
#!/bin/sh
echo start >> "$GH_LOG"
[ -z "$GH_FAILS" ] || eval "$GH_FAILS"
for arg; do case $arg in query=*) query=${arg#query=} ;; esac; done
answer=$(jq -nc --arg query "$query" --argjson answers "$GH_ANSWERS" '
  [$query | scan("(\\w+): repository\\(owner: \"([^\"]+)\", name: \"([^\"]+)\"\\)")
    | (.[1] + "/" + .[2]) as $repo | {key: .[0], answer: $answers[$repo]}
    | if .answer == null then
        .error = {type: "NOT_FOUND", message: "Could not resolve to a Repository with the name \u0027\($repo)\u0027."}
      elif .answer.refused then .error = {type: "FORBIDDEN", message: .answer.refused}
      else .value = .answer end]
  | {data: map({key, value}) | from_entries} + ([.[].error // empty] | if . == [] then {} else {errors: .} end)')
sleep "${GH_WAIT:-0}"
printf %s "$answer"
echo end >> "$GH_LOG"
case $answer in *'"errors"'*)
  printf %s "$answer" | jq -r '"gh: " + .errors[0].message' >&2
  exit 1 ;;
esac
SH
chmod +x "$repos_bin/gh"
local gh_log="$sandbox/gh.log" gh_answers='{}'

_repos_commit() {  # _repos_commit <dir> [<git commit option>...]: an empty commit there
  _fixture_git -C "$1" commit -q --allow-empty -m C "${@:2}"
}
_repos_clone() {  # _repos_clone <home>/<repository>: a clone of $up, ready to commit in
  local dir="$sandbox/${1%%/*}/gitrepos/${1#*/}"
  _fixture_git clone -q "$up" "$dir"
  _fixture_identity "$dir"
}
_repos_run() {  # _repos_run <home> [<snippet>]: the output of repos, stderr included
  HOME="$sandbox/$1" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
    PATH="$repos_bin:$PATH" GH_LOG="$gh_log" GH_ANSWERS="$gh_answers" ${repos_isolated:-_isolated} "{ ${2:-repos} } 2>&1"
}

_fixture_git init -q --bare -b main "$up"
_fixture_git init -q -b main "$sandbox/seed"
_fixture_identity "$sandbox/seed"
_repos_commit "$sandbox/seed" --author 'other <other@example.invalid>'
_fixture_git -C "$sandbox/seed" push -q "$up" main

_repos_clone first/dotfiles
_repos_commit "$sandbox/first/gitrepos/dotfiles"
_repos_commit "$sandbox/first/gitrepos/dotfiles" --author 'other <other@example.invalid>'
_repos_clone first/clean
expect "repos counts the commits that no remote has, and which of those are mine and unsigned" \
  $'🔵 dotfiles   main   2 unpushed, 1 unsigned\n✅ 1 repository with nothing to do' \
  "$(_repos_run first)"

# --- Each reason ---
_fixture_git init -q -b main "$sandbox/reasons/gitrepos/tools/scratch"
touch "$sandbox/reasons/gitrepos/tools/scratch"/{a,b}
_repos_clone reasons/files
local files_repo="$sandbox/reasons/gitrepos/files"
print 1 > "$files_repo/staged"
_fixture_git -C "$files_repo" add staged
mkdir "$files_repo/new"
touch "$files_repo/new"/{a,b}
_repos_clone reasons/no-upstream
_fixture_git -C "$sandbox/reasons/gitrepos/no-upstream" switch -qc fix/paths
# As after the pull request is merged and its branch deleted
_repos_clone reasons/gone
_fixture_git -C "$sandbox/reasons/gitrepos/gone" switch -qc topic
_fixture_git -C "$sandbox/reasons/gitrepos/gone" config branch.topic.remote origin
_fixture_git -C "$sandbox/reasons/gitrepos/gone" config branch.topic.merge refs/heads/topic
expect "repos shows the reasons of a repository with no commits, changed files, and a branch with no upstream" \
  $'🔴 tools/scratch   no commits, no remote, 2 files
⚠️ files           main        3 files
⚠️ gone            topic       no upstream
⚠️ no-upstream     fix/paths   no upstream' "$(_repos_run reasons)"

# Behind by a commit that it fetched and did not merge
_repos_clone states/behind
_repos_commit "$sandbox/seed" --author 'other <other@example.invalid>'
_fixture_git -C "$sandbox/seed" push -q "$up" main
_fixture_git -C "$sandbox/states/gitrepos/behind" fetch -q
_repos_clone states/detached
_fixture_git -C "$sandbox/states/gitrepos/detached" switch -q --detach
_repos_clone states/local
_fixture_git -C "$sandbox/states/gitrepos/local" remote remove origin
expect "repos shows a branch that is behind, every reason of a repository that has several, and none for a detached HEAD" \
  $'🔴 local    main   no remote, no upstream, 2 unpushed
⚠️ behind   main   1 behind
✅ 1 repository with nothing to do' "$(_repos_run states)"
_repos_clone detached/work
_fixture_git -C "$sandbox/detached/gitrepos/work" switch -q --detach
_repos_commit "$sandbox/detached/gitrepos/work"
expect "repos counts the commits of a detached HEAD, and names it in place of the branch" \
  '🔵 work   (detached HEAD)   1 unpushed, 1 unsigned' "$(_repos_run detached)"

# --- Commits of other branches ---
_repos_clone branches/leftover
local leftover_repo="$sandbox/branches/gitrepos/leftover"
_fixture_git -C "$leftover_repo" switch -qc fix/old
_repos_commit "$leftover_repo"
_repos_commit "$leftover_repo" --author 'other <other@example.invalid>'
_fixture_git -C "$leftover_repo" switch -q main
expect "repos names the other branch that commits are on, so that they do not read as the checked-out one's" \
  '🔵 leftover   main   2 unpushed on fix/old, 1 unsigned' "$(_repos_run branches)"

# main has a commit of its own, first has two, and second those two and one more.
# done holds only what main has, and old only what the remote has.
_repos_clone shared/work
local shared_repo="$sandbox/shared/gitrepos/work"
_fixture_git -C "$shared_repo" branch old
_repos_commit "$shared_repo" -m 'on main'
_fixture_git -C "$shared_repo" branch done
_fixture_git -C "$shared_repo" switch -qc first origin/main
_repos_commit "$shared_repo"
_repos_commit "$shared_repo"
_fixture_git -C "$shared_repo" switch -qc second
_repos_commit "$shared_repo"
_fixture_git -C "$shared_repo" switch -q main
expect "repos counts the other branches that hold commits, and a commit that several hold once" \
  '🔵 work   main   1 unpushed, 3 unpushed on 2 other branches, 4 unsigned' "$(_repos_run shared)"

# --- Linked worktrees ---
# work has one inside it, with a file and a commit on no branch, and one beside it
_repos_clone worktrees/work
local work_repo="$sandbox/worktrees/gitrepos/work"
_fixture_git -C "$work_repo" worktree add -q --detach "$work_repo/wt/inside"
touch "$work_repo/wt/inside/new"
_fixture_identity "$work_repo/wt/inside"
_repos_commit "$work_repo/wt/inside"
_fixture_git -C "$work_repo" worktree add -q -b topic "$sandbox/worktrees/gitrepos/beside" origin/main
# One whose directory is gone, as after rm -r
_fixture_git -C "$work_repo" worktree add -q -b gone "$sandbox/worktrees/gitrepos/gone"
rm -r "$sandbox/worktrees/gitrepos/gone"
# The main worktree of this one is elsewhere
_repos_clone elsewhere/main
_fixture_git -C "$sandbox/elsewhere/gitrepos/main" worktree add -q "$sandbox/worktrees/gitrepos/visitor"
expect "repos counts linked worktrees, their files and their commits under their repository alone" \
  '⚠️ work   main   1 file, 1 unpushed in a worktree, 1 unsigned, 2 worktrees' "$(_repos_run worktrees)"

# branch has a worktree on a branch of its own. mixed has one too, with another
# at the same commit but on no branch, and two whose commits no branch has.
_repos_clone holders/branch
_fixture_git -C "$sandbox/holders/gitrepos/branch" worktree add -q -b topic "$sandbox/holders/topic"
_repos_commit "$sandbox/holders/topic"
_repos_clone holders/mixed
local mixed_repo="$sandbox/holders/gitrepos/mixed"
_fixture_git -C "$mixed_repo" worktree add -q -b topic "$sandbox/holders/mixed-topic"
_repos_commit "$sandbox/holders/mixed-topic"
_fixture_git -C "$mixed_repo" worktree add -q --detach "$sandbox/holders/mixed-same" topic
for n in 1 2; do
  _fixture_git -C "$mixed_repo" worktree add -q --detach "$sandbox/holders/mixed-$n"
  _repos_commit "$sandbox/holders/mixed-$n" -m "$n"
done
expect "repos names the branch of a worktree, and counts those whose commits are on no branch" \
  $'🔵 branch   main   1 unpushed on topic, 1 unsigned, 1 worktree
🔵 mixed    main   3 unpushed on topic and in 2 worktrees, 3 unsigned, 4 worktrees' "$(_repos_run holders)"

# --- Bare repositories ---
# tracking fetches as any clone does, so what its remote has is known. The main
# of no-remote has the two commits of $up, and topic one more.
_fixture_git clone -q --bare "$up" "$sandbox/bare-commits/gitrepos/tracking.git"
_fixture_git -C "$sandbox/bare-commits/gitrepos/tracking.git" config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
_fixture_git -C "$sandbox/bare-commits/gitrepos/tracking.git" fetch -q
_fixture_git clone -q --bare "$up" "$sandbox/bare-commits/gitrepos/no-remote.git"
_fixture_git -C "$sandbox/bare-commits/gitrepos/no-remote.git" remote remove origin
for n in tracking no-remote; do
  _fixture_identity "$sandbox/bare-commits/gitrepos/$n.git"
  _fixture_git -C "$sandbox/bare-commits/gitrepos/$n.git" worktree add -q -b topic "$sandbox/bare-commits/gitrepos/$n" main
  _repos_commit "$sandbox/bare-commits/gitrepos/$n"
done
expect "repos says which branches of a bare repository commits are on, none of which is checked out there" \
  $'🔴 no-remote.git   (bare)   no remote, 3 unpushed on 2 branches, 1 unsigned, 1 worktree
🔵 tracking.git    (bare)   1 unpushed on topic, 1 unsigned, 1 worktree' "$(_repos_run bare-commits)"

# As it was cloned, a bare clone has no remote-tracking branches
_fixture_git clone -q --bare "$up" "$sandbox/bare/gitrepos/clone/.git"
_fixture_git init -q --bare -b main "$sandbox/bare/gitrepos/empty/.git"
_fixture_git clone -q --bare "$up" "$sandbox/bare/gitrepos/project.git"
_fixture_git -C "$sandbox/bare/gitrepos/project.git" worktree add -q "$sandbox/bare/gitrepos/project" main
touch "$sandbox/bare/gitrepos/project/new"
_fixture_git clone -q --bare "$up" "$sandbox/bare/gitrepos/layout/.bare"
print 'gitdir: ./.bare' > "$sandbox/bare/gitrepos/layout/.git"
_fixture_git -C "$sandbox/bare/gitrepos/layout" worktree add -q main
expect "repos shows a bare repository with its worktrees, and does not guess what its remote has" \
  $'🔴 empty         no commits, no remote
⚠️ project.git   (bare)   1 file, 1 worktree
🔵 layout        (bare)   1 worktree
✅ 1 repository with nothing to do' "$(_repos_run bare)"

# --- A .git that is a symlink ---
# The git directory of one is elsewhere, and that of other is the one of work
_repos_clone symlinks/elsewhere
mv "$sandbox/symlinks/gitrepos/elsewhere/.git" "$sandbox/symlinks/git-dir"
ln -s "$sandbox/symlinks/git-dir" "$sandbox/symlinks/gitrepos/elsewhere/.git"
_repos_clone symlinks/work
touch "$sandbox/symlinks/gitrepos"/{elsewhere,work}/new
mkdir "$sandbox/symlinks/gitrepos"/{a-copy,z-copy}
ln -s ../work/.git "$sandbox/symlinks/gitrepos/a-copy/.git"
ln -s ../work/.git "$sandbox/symlinks/gitrepos/z-copy/.git"
expect "repos shows a repository whose .git is a symlink, and one that several lead to once, at its own path" \
  $'⚠️ elsewhere   main   1 file\n⚠️ work        main   1 file' "$(_repos_run symlinks)"

# --- Versions with no tag ---
# Each holds a version that its default branch, main, brought in as v1.4.0
_repos_version() {  # _repos_version <dir> <version>: commit it there, as someone else
  print -rl -- 'commitizen:' "  version: $2" '  tag_format: v$version' > "$1/.cz.yaml"
  _fixture_git -C "$1" add .cz.yaml
  _fixture_git -C "$1" commit -qm "bump: version $2" --author 'other <other@example.invalid>'
}
# _repos_project <dir> <provider>: commit 2.0.0 in pyproject.toml's [project] the
# same way, in place of .cz.yaml, and push it to origin
_repos_project() {
  _fixture_git -C "$1" rm -q .cz.yaml
  print -rl -- '[tool.commitizen]' "version_provider = \"$2\"" 'version = "8.8.8"' 'tag_format = "v$version"' \
    '[project]' 'version = "2.0.0"' > "$1/pyproject.toml"
  _fixture_git -C "$1" add pyproject.toml
  _fixture_git -C "$1" commit -qm "bump: version 2.0.0" --author 'other <other@example.invalid>'
  _fixture_git -C "$1" push -q origin main
}
_repos_version "$sandbox/seed" 1.4.0
_fixture_git -C "$sandbox/seed" push -q "$up" main
local tags_dir="$sandbox/tags/gitrepos"
_repos_clone tags/forgotten
_repos_clone tags/on-a-branch
_fixture_git -C "$tags_dir/on-a-branch" switch -qc topic
# The tag is still to come once the pull request is merged, so it is not missing
_repos_clone tags/pull-request
_fixture_git -C "$tags_dir/pull-request" tag v1.4.0
_fixture_git -C "$tags_dir/pull-request" switch -qc topic
_repos_version "$tags_dir/pull-request" 1.5.0
_repos_clone tags/tagged
_fixture_git -C "$tags_dir/tagged" tag v1.4.0
# Both fetched the version on another branch: the main of fetched is behind it,
# and no-main has none
for n in fetched no-main; do
  _repos_clone tags/$n
  _fixture_git -C "$tags_dir/$n" switch -qc topic --track origin/main
  _fixture_git -C "$tags_dir/$n" branch -f main origin/main~1
done
_fixture_git -C "$tags_dir/no-main" branch -D main
expect "repos names the version on the default branch that has no tag, whichever branch is checked out" \
  $'⚠️ on-a-branch    topic   no upstream, v1.4.0 not tagged
⚠️ pull-request   topic   no upstream, 1 unpushed
🏷️ fetched        topic   v1.4.0 not tagged
🏷️ forgotten      main    v1.4.0 not tagged
🏷️ no-main        topic   v1.4.0 not tagged
✅ 1 repository with nothing to do' "$(_repos_run tags)"
# A provider that keeps the version in [project], in a repository of its own
for n in uv uv-tagged pep621 poetry; do
  _fixture_git clone -q --bare "$up" "$sandbox/providers/$n.git"
  _fixture_git clone -q "$sandbox/providers/$n.git" "$sandbox/providers/gitrepos/$n"
  _fixture_identity "$sandbox/providers/gitrepos/$n"
  _repos_project "$sandbox/providers/gitrepos/$n" ${n%-tagged}
done
_fixture_git -C "$sandbox/providers/gitrepos/uv-tagged" tag v2.0.0
expect "repos names a version without a tag that uv or pep621 keeps, and none that another provider does" \
  $'🏷️ pep621   main   v2.0.0 not tagged
🏷️ uv       main   v2.0.0 not tagged
✅ 2 repositories with nothing to do' "$(_repos_run providers)"

# --- What it leaves alone ---
# git status would write the index of stale, whose file looks changed and is not,
# and reading the version of partial would fetch it from the remote
_repos_clone untouched/stale
_fixture_git -C "$sandbox/untouched/gitrepos/stale" tag v1.4.0
touch -d '2001-01-01' "$sandbox/untouched/gitrepos/stale/.cz.yaml"
_fixture_git -C "$up" config uploadpack.allowFilter true
_fixture_git clone -q --filter=blob:none --no-checkout "file://$up" "$sandbox/untouched/gitrepos/partial"
_repos_snapshot() { find "$sandbox/untouched" -printf '%p %T@ %s\n' | sort }
local repos_before="$(_repos_snapshot)" repos_out
repos_out="$(_repos_run untouched)"
expect "repos writes nothing in a repository, and fetches nothing that a partial clone lacks" \
  "$repos_before"$'\n⚠️ partial   main   1 file\n✅ 1 repository with nothing to do' \
  "$(_repos_snapshot)"$'\n'"$repos_out"

# --- What waits on GitHub ---
_repos_on_github() {  # _repos_on_github <home>/<repository> <url>: a clone with nothing to do, from that URL
  _repos_clone "$1"
  _fixture_git -C "$sandbox/${1%%/*}/gitrepos/${1#*/}" tag v1.4.0
  _fixture_git -C "$sandbox/${1%%/*}/gitrepos/${1#*/}" remote set-url origin "$2"
}
_repos_answer() {  # _repos_answer <owner>/<name> <permission> <checks> <pull requests> <to triage>
  gh_answers=$(jq -c --arg repo "$1" --arg permission "$2" --arg checks "$3" --argjson prs "$4" --argjson triage "$5" '
    .[$repo] = {viewerPermission: $permission, isArchived: false,
      defaultBranchRef: {target: {statusCheckRollup: (if $checks == "" then null else {state: $checks} end)}},
      pullRequests: {totalCount: $prs}, issues: {totalCount: $triage}}' <<< "$gh_answers")
}
_repos_on_github github/broken https://github.com/me/broken.git
_repos_answer me/broken ADMIN FAILURE 0 0
_repos_on_github github/busy https://github.com/me/busy.git
_repos_answer me/busy WRITE SUCCESS 2 3
touch "$sandbox/github/gitrepos/busy/new"
_repos_on_github github/quiet https://github.com/me/quiet.git
_repos_answer me/quiet ADMIN '' 0 0
expect "repos --github adds failed checks, pull requests and issues to triage to the local reasons" \
  $'🔴 broken   main   checks failed
⚠️ busy     main   1 file, 2 pull requests, 3 to triage
✅ 1 repository with nothing to do' "$(_repos_run github 'repos --github')"

# others/theirs is a clone of someone else's project, others/triaged is of one
# that only lets me label its issues, and GitHub has no others/gone for me
_repos_on_github pushable/theirs https://github.com/others/theirs.git
_repos_answer others/theirs READ FAILURE 40 7
touch "$sandbox/pushable/gitrepos/theirs/new"
_repos_on_github pushable/triaged https://github.com/others/triaged.git
_repos_answer others/triaged TRIAGE FAILURE 40 7
_repos_on_github pushable/archived https://github.com/me/archived.git
_repos_answer me/archived ADMIN FAILURE 1 1
gh_answers=$(jq -c '.["me/archived"].isArchived = true' <<< "$gh_answers")
_repos_on_github pushable/gone https://github.com/others/gone.git
_repos_on_github pushable/team https://github.com/others/team.git
_repos_answer others/team MAINTAIN ERROR 1 1
expect "repos --github leaves out what waits in a repository that I cannot push to" \
  $'🔴 team     main   checks failed, 1 pull request, 1 to triage
⚠️ theirs   main   1 file
✅ 3 repositories with nothing to do\nrc=0' "$(_repos_run pushable 'repos -g; print rc=$?')"

_repos_on_github urls/elsewhere https://gitlab.com/me/app.git
_repos_answer me/app ADMIN FAILURE 1 1
_repos_on_github urls/lookalike https://github.com.example.com/me/app.git
_repos_on_github urls/mirror https://example.com/github.com/me/app.git
_repos_on_github urls/plain https://GitHub.com/Me/Plain
_repos_answer Me/Plain ADMIN '' 1 0
_repos_on_github urls/user https://me@github.com/me/user.git/
_repos_answer me/user ADMIN '' 2 0
_repos_on_github urls/scp git@github.com:me/scp.git
_repos_answer me/scp ADMIN '' 3 0
_repos_on_github urls/ssh ssh://git@github.com/me/ssh.js.git
_repos_answer me/ssh.js ADMIN '' 4 0
_repos_on_github urls/port ssh://git@ssh.github.com:443/me/port.git
_repos_answer me/port ADMIN '' 5 0
_repos_on_github urls/short gh:me/short.git
_repos_answer me/short ADMIN '' 6 0
_fixture_git -C "$sandbox/urls/gitrepos/short" config url.https://github.com/.insteadOf gh:
# My fork of a project that I can push to as well, and a repository that only
# its second remote has on GitHub
_repos_on_github urls/fork https://github.com/me/fork.git
_fixture_git -C "$sandbox/urls/gitrepos/fork" remote add a-parent https://github.com/team/fork.git
_repos_answer me/fork ADMIN '' 7 0
_repos_answer team/fork ADMIN '' 70 0
_repos_on_github urls/second https://gitlab.com/me/second.git
_fixture_git -C "$sandbox/urls/gitrepos/second" remote add github https://github.com/me/second.git
_repos_answer me/second ADMIN '' 8 0
expect "repos --github takes the repository from each form of a GitHub URL, of origin before any other remote" \
  $'🔵 fork     main   7 pull requests
🔵 plain    main   1 pull request
🔵 port     main   5 pull requests
🔵 scp      main   3 pull requests
🔵 second   main   8 pull requests
🔵 short    main   6 pull requests
🔵 ssh      main   4 pull requests
🔵 user     main   2 pull requests
✅ 3 repositories with nothing to do' "$(_repos_run urls 'repos --github')"

# What gh and GitHub say when they give no answer, and the status of gh
_repos_unanswered() {  # _repos_unanswered <shell commands that gh runs>: repos --github, with its status
  GH_FAILS=$1 _repos_run github 'repos --github; print rc=$?'
}
local repos_local=$'⚠️ busy   main   1 file\n✅ 2 repositories with nothing to do\n'
expect "repos --github prints the local table, then says that GitHub cannot be reached" \
  "$repos_local"$'🔴 repos: could not read everything from GitHub: error connecting to api.github.com\nrc=1' \
  "$(_repos_unanswered 'echo "error connecting to api.github.com
check your internet connection or https://githubstatus.com" >&2; exit 1')"
expect "and that gh is not signed in" \
  "$repos_local"$'🔴 repos: could not read everything from GitHub: gh is not signed in, run gh auth login\nrc=1' \
  "$(_repos_unanswered 'echo "To get started with GitHub CLI, please run:  gh auth login" >&2; exit 4')"
expect "and that GitHub refuses its token" \
  "$repos_local"$'🔴 repos: could not read everything from GitHub: Bad credentials (HTTP 401), run gh auth login\nrc=1' \
  "$(_repos_unanswered 'echo "{\"message\": \"Bad credentials\", \"status\": \"401\"}"
echo "gh: Bad credentials (HTTP 401)" >&2; exit 1')"
expect "and that GitHub had a fault of its own" \
  "$repos_local"$'🔴 repos: could not read everything from GitHub: HTTP 502\nrc=1' \
  "$(_repos_unanswered 'echo "<html>502 Bad Gateway</html>"; echo "gh: HTTP 502" >&2; exit 1')"
expect "and that GitHub refused the query" \
  "$repos_local"$'🔴 repos: could not read everything from GitHub: API rate limit exceeded\nrc=1' \
  "$(_repos_unanswered 'echo "{\"errors\":[{\"type\":\"RATE_LIMITED\",\"message\":\"API rate limit exceeded\"}]}"
echo "gh: API rate limit exceeded" >&2; exit 1')"

# GitHub answers about the others when it knows no such repository, or an
# organization wants the token authorized first
_repos_on_github partly/a-gone https://github.com/me/gone.git
_repos_on_github partly/b-refused https://github.com/team/refused.git
gh_answers=$(jq -c '.["team/refused"].refused = "Resource protected by organization SAML enforcement."' <<< "$gh_answers")
_repos_on_github partly/busy https://github.com/me/busy.git
expect "repos --github shows what GitHub did answer before it says what is wrong with the rest" \
  $'🔵 busy   main   2 pull requests, 3 to triage
✅ 2 repositories with nothing to do
🔴 repos: could not read everything from GitHub: Resource protected by organization SAML enforcement.\nrc=1' \
  "$(_repos_run partly 'repos --github; print rc=$?')"
# git remote reads this one, and git status does not
_repos_on_github unreadable/busy https://github.com/me/busy.git
print broken > "$sandbox/unreadable/gitrepos/busy/.git/index"
expect "repos --github says that git cannot read a repository beside what waits in it on GitHub" \
  '🔴 busy   git cannot read it, 2 pull requests, 3 to triage' "$(_repos_run unreadable 'repos --github')"

# Each has as many pull requests as its name says
local -a many=({1..45})
for n in $many; do
  _fixture_git init -q -b main "$sandbox/many/gitrepos/$n"
  _fixture_git -C "$sandbox/many/gitrepos/$n" remote add origin "https://github.com/many/$n.git"
done
gh_answers=$(jq -c 'reduce range(1; 46) as $n (.; .["many/\($n)"] = {viewerPermission: "ADMIN", isArchived: false,
  defaultBranchRef: null, pullRequests: {totalCount: $n}, issues: {totalCount: 0}})' <<< "$gh_answers")
: > "$gh_log"
local many_out="$(GH_WAIT=1 _repos_run many 'repos --github')"
expect "repos --github asks about many repositories at the same time, and mixes none up" \
  $'start\nend\n45' \
  "$(uniq "$gh_log"; print -r -- "$many_out" | awk '$(NF-2) == $2 && $(NF-1) == "pull"' | wc -l)"

expect "repos --github without gh names it, and prints no table" \
  $'🔴 repos: gh is required, but not found.\nrc=1' \
  "$(_repos_run github 'command() { [[ $2 != gh ]] && builtin command "$@" }; repos --github; print rc=$?')"
: > "$gh_log"
expect "repos without --github does not run gh" "$repos_local" "$(_repos_run github)"$'\n'"$(<"$gh_log")"

# --- The table, whatever is in it ---
mkdir -p "$sandbox/none/gitrepos/folder/.git"
expect "repos names no folder that is not in a repository, and says when there is no repository" \
  "🔵 No git repositories under $sandbox/none/gitrepos" "$(_repos_run none)"
# A shell started from a git hook or editor inherits git's GIT_DIR
expect "repos reads each repository, not an inherited GIT_DIR" "$(_repos_run first)" \
  "$(GIT_DIR="$sandbox/seed/.git" _repos_run first)"
_repos_clone broken/work
print 'ref: ' > "$sandbox/broken/gitrepos/work/.git/HEAD"
expect "repos does not count a repository that git cannot read as one with nothing to do" \
  '🔴 work   git cannot read it' "$(_repos_run broken)"
expect "repos refuses an argument it does not know" \
  $'🔴 repos: unknown argument: --fetch\nRun \'repos --help\' for usage.\nrc=1' \
  "$(_repos_run first 'repos --fetch; print rc=$?')"
expect "repos without fd names it, and prints no table" $'🔴 repos: fd is required, but not found.\nrc=1' \
  "$(_repos_run first 'command() { [[ $2 != fd* ]] && builtin command "$@" }; repos; print rc=$?')"
expect "repos --help prints the usage line first" 'Usage: repos [--github]' \
  "${${(f)"$(_repos_run first 'repos --help')"}[1]}"

# With the color variables set, on a terminal and not
_repos_colored() {  # _repos_colored <isolated runner> <home> [<snippet>]: the output of repos, its styles named
  local repos_isolated=$1
  _repos_run "$2" "$with_colours${3:-repos}" | _name_styles
}
expect "repos colors its table on a terminal" \
  $'🔵 <bold>dotfiles<reset>   <cyan>main<reset>   <blue>2 unpushed<reset>, <blue>1 unsigned<reset>
✅ <green>1 repository with nothing to do<reset>' "$(_repos_colored _isolated_terminal first)"
expect "repos colors the line that there is no repository as omz colors any 🔵 line" \
  "<blue>🔵 No git repositories under $sandbox/none/gitrepos<reset>" "$(_repos_colored _isolated_terminal none)"
local repos_plain="$(_repos_run first)"
expect "repos prints the same text without color when it is piped" "$repos_plain" "$(_repos_colored _isolated first)"
expect "and on a terminal with NO_COLOR" "$repos_plain" "$(NO_COLOR=1 _repos_colored _isolated_terminal first)"
expect "and in a dumb terminal" "$repos_plain" "$(_repos_colored _isolated_terminal first 'TERM=dumb repos')"

expect "repos leaves no globals behind" '' \
  "$(HOME="$sandbox/worktrees" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
     PATH="$repos_bin:$PATH" GH_LOG="$gh_log" GH_ANSWERS="$gh_answers" \
     _leak_diff "repos; HOME=${(q)sandbox}/partly repos --github")"
# repos runs this in a process of its own, which hides what it leaves
expect "_repo_github leaves no globals behind" '' \
  "$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null PATH="$repos_bin:$PATH" GH_LOG="$gh_log" \
     GH_ANSWERS="$gh_answers" _leak_diff "_repo_github ${(q)sandbox}/partly/gitrepos/*; GH_FAILS='exit 4' \
       _repo_github ${(q)sandbox}/partly/gitrepos/*")"
