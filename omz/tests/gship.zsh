# covers: git/git-template/hooks/post-merge
#
# gship takes a branch through signing, the bump, the push, its pull request's
# checks and the merge, to its version tag. Each check builds a throwaway clone
# of a bare origin and runs gship there against stand-ins for gh, cz, sleep,
# claude and copilot, so no request leaves the machine and no wait takes time.
# gresign, czbnt and git_tag_semver are the real ones, signing with a throwaway
# SSH key.
#
# gh answers from the files in $GSHIP_GH and logs each call there:
#   pr           what gship's --jq prints for `pr view`. Without a head there, it
#                is the branch's tip on origin; with no such file there is no
#                pull request. Its line from_pull_request, which gship ignores,
#                says how many of the checks a pull request event started
#   pr@<n>       replaces pr once the sleeps add up to n seconds
#   pr@new       is not on GitHub until a session makes it pr
#   checks       what `pr checks --watch` prints, and checks_rc its status
#   watching     an sh script that it runs first
#   failed       what gship's --jq prints for the failed checks
#   error        what `pr view` fails with, whatever the pull request
#   written      when the title and body were written, as created=<time>,
#                edited=<time> and renamed=<time>, one per line
#   pushes       what the branch was pushed to, as "<time> <commit>", newest
#                first. Without these two, it had HEAD when they were written
#   unread       which of those two requests fails: graphql or activity
#   api          the log of `gh api`, which log leaves out
# `pr merge` merges on origin as GitHub does, then switches to main, pulls and
# deletes the branch, as gh does with -d. It refuses a --match-head-commit that
# is not the branch's tip on origin.
#
# cz finds an increment when $GSHIP_CZ/increment exists, and then as the real
# one does: in the commits since the tag of the version in .cz.yaml, or in every
# commit when that has no tag. `cz bump` writes the version and its commits to
# .cz.yaml and CHANGELOG.md, or the changelog_file there, commits them signed, as
# the maintainer's shell would, and tags the version. Like the real one it fails
# when the newest version in the changelog has no tag, which is why a second bump
# cannot go on top of one that czbnt made. A version given as the last argument
# is the one it bumps to, and --version-files-only leaves out the commit and the
# tag, but not the command that .cz.yaml has as pre_bump_hooks. With
# $GSHIP_CZ/unnamed it does not say which tag it makes. With $GSHIP_CZ/error it
# fails with that, and a status that says nothing of an increment.
#
# claude and copilot log how they were started where gh logs its calls, and
# whether they could read from the terminal, then run the sh script
# $GSHIP_GH/session, which does what the session is to do, prints what it is to
# print, for claude a line of JSON each, and gives its status.
local gship_bin="$sandbox/gship-bin" gship_key="$sandbox/gship-key" gship_signers="$sandbox/gship-signers"
local gship_up gship_w gship_gh gship_cz gship_before gship_out gship_tag gship_tool
# The agents that a check has installed: a directory of $gship_bin
local gship_agents=both
local -a gship_tools
mkdir -p "$gship_bin"/{tools,both,copilot,none}
# Every program on PATH but the real agents, so that no check can start one
for gship_tool in ${(k)commands}; do
  [[ $gship_tool == (claude|copilot) ]] || gship_tools+=("$commands[$gship_tool]")
done
ln -s -- "${gship_tools[@]}" "$gship_bin/tools/"
ssh-keygen -q -t ed25519 -N '' -C t@t -f "$gship_key" >>"$setup_log" 2>&1
print -r -- "t@t $(<"$gship_key.pub")" > "$gship_signers"

cat > "$gship_bin/gh" <<'SH'
#!/bin/sh
[ "$1" = api ] && log=api || log=log
echo "gh $*" >> "$GSHIP_GH/$log"
cmd="$1 $2"; shift 2
tip() { git --git-dir="$GSHIP_UP" rev-parse --verify -q refs/heads/feat; }
case "$cmd" in
  'pr view')
    if [ -f "$GSHIP_GH/advance" ]; then
      git -C "$GSHIP_GH/other" push -q origin HEAD:stable || exit 1
      rm "$GSHIP_GH/advance"
    fi
    [ ! -f "$GSHIP_GH/error" ] || { cat "$GSHIP_GH/error" >&2; exit 1; }
    clock=$(cat "$GSHIP_GH/clock" 2>/dev/null || echo 0)
    for later in $(ls "$GSHIP_GH" | sed -n 's/^pr@\([0-9]*\)$/\1/p' | sort -n); do
      [ "$later" -le "$clock" ] && mv "$GSHIP_GH/pr@$later" "$GSHIP_GH/pr"
    done
    [ -f "$GSHIP_GH/pr" ] || { echo 'no pull requests found for branch "feat"' >&2; exit 1; }
    cat "$GSHIP_GH/pr"
    grep -q '^head=' "$GSHIP_GH/pr" || echo "head=$(tip)" ;;
  'pr checks')
    case " $* " in
      *' --json event '*) grep -q '^from_pull_request=[1-9]' "$GSHIP_GH/pr" && echo true || echo false ;;
      *' --json '*) cat "$GSHIP_GH/failed" 2>/dev/null ;;
      *)
        [ ! -f "$GSHIP_GH/watching" ] || . "$GSHIP_GH/watching"
        cat "$GSHIP_GH/checks"; exit "$(cat "$GSHIP_GH/checks_rc" 2>/dev/null || echo 0)" ;;
    esac ;;
  'pr merge')
    match=
    while [ $# -gt 0 ]; do
      [ "$1" = --match-head-commit ] && match=$2
      shift
    done
    if [ "$match" != "$(tip)" ]; then
      echo 'GraphQL: Head branch was modified. Review and try the merge again. (mergePullRequest)' >&2
      exit 1
    fi
    merging=$(mktemp -d)
    (
      set -e
      git clone -q "$GSHIP_UP" "$merging/m"
      cd "$merging/m"
      git config user.email g@h; git config user.name g
      git merge -q --no-ff origin/feat -m 'Merge pull request #7 from o/feat'
      git push -q origin main :feat
    ) >/dev/null 2>&1 || { echo 'stub: the merge on origin failed' >&2; exit 1; }
    rm -rf "$merging"
    sed -i 's/^state=.*/state=MERGED/' "$GSHIP_GH/pr"
    echo '✓ Merged pull request #7'
    git checkout -q main && git pull -q --ff-only origin main && git branch -q -D feat
    echo '✓ Deleted branch feat' ;;
  'api graphql'|'api repos/o/r/activity')
    [ "$(cat "$GSHIP_GH/unread" 2>/dev/null)" != "${cmd##*[ /]}" ] || { echo 'HTTP 502: Bad Gateway' >&2; exit 1; }
    asked=" $* " expr=
    while [ $# -gt 0 ]; do
      [ "$1" = --jq ] && expr=$2
      shift
    done
    long_ago=2026-01-01T00:00:00Z
    case "$cmd$asked" in
      'api graphql '*' url=https://github.com/o/r/pull/7 '*)
        { cat "$GSHIP_GH/written" 2>/dev/null || echo "created=$long_ago"; } | "$GSHIP_JQ" -Rn '
          [inputs | split("=") | {(.[0]): .[1]}] | add
          | {data: {resource: {createdAt: .created, lastEditedAt: .edited, headRefName: "feat",
              headRepository: {nameWithOwner: "o/r"},
              timelineItems: {nodes: [.renamed | values | {createdAt: .}]}}}}' ;;
      'api repos/'*' --method GET '*' ref=refs/heads/feat '*)
        { cat "$GSHIP_GH/pushes" 2>/dev/null || echo "$long_ago $(git rev-parse HEAD)"; } | "$GSHIP_JQ" -Rn '
          [inputs | split(" ") | {ref: "refs/heads/feat", timestamp: .[0], after: .[1]}]' ;;
      *) echo "stub: unexpected gh $cmd$asked" >&2; exit 1 ;;
    esac | "$GSHIP_JQ" -r "$expr" ;;
  *)
    echo "stub: unexpected gh $cmd" >&2; exit 1 ;;
esac
SH
cat > "$gship_bin/cz" <<'SH'
#!/bin/sh
echo "cz $*" >> "$GSHIP_CZ/log"
[ ! -f "$GSHIP_CZ/error" ] || { cat "$GSHIP_CZ/error" >&2; exit 4; }
current=$(sed -n 's/^  version: //p' .cz.yaml)
case "$*" in
  'version --project --tag') echo "v$current"; exit 0 ;;
  'version --project') echo "$current"; exit 0 ;;
esac
tagged() { git rev-parse -q --verify "refs/tags/$1" >/dev/null; }
commits=HEAD
tagged "v$current" && commits="v$current..HEAD"
increment=$(printf '%s' "$*" | sed -n 's/.*--increment \([A-Z]*\).*/\1/p')
for given; do :; done
case $given in
  "$current") increment= ;;
  [0-9]*) increment=GIVEN ;;
esac
if [ -z "$increment" ] && [ "$given" != "$current" ] && [ -f "$GSHIP_CZ/increment" ]; then
  subjects=$(git log --format=%s "$commits")
  [ -n "$subjects" ] || { printf '[NO_COMMITS_FOUND]\nNo new commits found.\n'; exit 3; }
  if printf '%s\n' "$subjects" | grep -q '^feat'; then increment=MINOR
  elif printf '%s\n' "$subjects" | grep -q '^fix'; then increment=PATCH; fi
fi
major=${current%%.*} minor=${current#*.} patch=${current##*.}
minor=${minor%%.*}
case $increment in
  MAJOR) next=$(( major + 1 )).0.0 ;;
  MINOR) next=$major.$(( minor + 1 )).0 ;;
  PATCH) next=$major.$minor.$(( patch + 1 )) ;;
  GIVEN) next=$given ;;
  *)
    printf 'bump: version %s → %s\ntag to create: v%s\n\n' "$current" "$current" "$current"
    printf '[NO_COMMITS_TO_BUMP]\nThe commits found are not eligible to be bumped\n'
    exit 21 ;;
esac
printf 'bump: version %s → %s\n' "$current" "$next"
[ -f "$GSHIP_CZ/unnamed" ] || printf 'tag to create: v%s\n' "$next"
printf 'increment detected: %s\n\n' "$increment"
changes=$(sed -n 's/^  changelog_file: //p' .cz.yaml)
changes=${changes:-CHANGELOG.md}
newest=$(sed -n 's/^## //p' "$changes" 2>/dev/null | head -n 1)
[ -z "$newest" ] || tagged "$newest" || { echo 'No tag found to do an incremental changelog' >&2; exit 16; }
case " $* " in *' --dry-run '*) exit 0 ;; esac
{
  printf '## v%s\n\n' "$next"
  git log --reverse --format='- %s' "$commits" | grep -E '^- (feat|fix)'
  [ ! -f "$changes" ] || { echo; cat "$changes"; }
} > "$GSHIP_CZ/changelog"
cp "$GSHIP_CZ/changelog" "$changes"
sed -i "s/^  version: .*/  version: $next/" .cz.yaml
hook=$(sed -n 's/^  pre_bump_hooks: //p' .cz.yaml)
[ -z "$hook" ] || sh -c "$hook"
case " $* " in *' --version-files-only '*) exit 0 ;; esac
git add "$changes"
git commit -q -S -am "bump: version $current → $next" && git tag "v$next" && printf '\nDone!\n'
SH
cat > "$gship_bin/sleep" <<'SH'
#!/bin/sh
echo "sleep $*" >> "$GSHIP_GH/log"
echo $(( $(cat "$GSHIP_GH/clock" 2>/dev/null || echo 0) + $1 )) > "$GSHIP_GH/clock"
SH
cat > "$gship_bin/both/claude" <<'SH'
#!/bin/sh
{ printf '%s' "${0##*/}"; printf ' [%s]' "$@"; [ ! -t 0 ] || printf ' on the terminal'; echo; } >> "$GSHIP_GH/log"
[ ! -f "$GSHIP_GH/session" ] || . "$GSHIP_GH/session"
SH
cp "$gship_bin/both/claude" "$gship_bin/both/copilot"
cp "$gship_bin/both/claude" "$gship_bin/copilot/copilot"
chmod +x "$gship_bin"/{gh,cz,sleep} "$gship_bin"/{both/claude,both/copilot,copilot/copilot}

# _gship_fixture <name> [cz]: $sandbox/<name>/w on feat, one unsigned commit
# ahead of main, which origin has. feat is on no remote and has no pull request.
# With cz, main holds .cz.yaml at version 1.0.0, tagged v1.0.0.
_gship_fixture() {
  gship_up="$sandbox/$1/up.git" gship_w="$sandbox/$1/w" gship_gh="$sandbox/$1/gh" gship_cz="$sandbox/$1/cz"
  mkdir -p "$gship_gh" "$gship_cz"
  : > "$gship_gh/log"; : > "$gship_gh/api"; : > "$gship_cz/log"
  (
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
    set -e
    git init -q --bare -b main "$gship_up"
    git clone -q "$gship_up" "$gship_w"
    cd "$gship_w"
    git config user.email t@t; git config user.name t; git config commit.gpgsign false
    git config gpg.format ssh; git config user.signingkey "$gship_key"
    git config gpg.ssh.allowedSignersFile "$gship_signers"
    git checkout -q -b main
    if [[ $2 == cz ]]; then
      printf -- '---\ncommitizen:\n  name: cz_conventional_commits\n  tag_format: v$version\n  version: 1.0.0\n' > .cz.yaml
    fi
    print 1 > f; git add -A; git commit -qm "feat: start"
    git push -q -u origin main
    if [[ $2 == cz ]]; then git tag -a v1.0.0 -m v1.0.0; git push -q origin v1.0.0; fi
    git remote set-head origin main
    git checkout -qb feat
    print 2 >> f; git add -A; git commit -qm "feat: add two"
    ln -s "$repo/git/git-template/hooks/post-merge" .git/hooks/post-merge
  ) >>"$setup_log" 2>&1 || _fixture_failed "gship $1"
}
_gship_git() {  # git in the clone, as the fixture's setup runs it
  _fixture_git -C "$gship_w" "$@"
}
_gship_sign() {  # sign every commit of feat
  _gship_git rebase -q --force-rebase --gpg-sign origin/main
}
_gship_pull_request() {  # _gship_pull_request [key=value]...: an open pull request that can merge, changed as given
  # Opened a day ago, unless a check says otherwise
  local -A fields=(number 7 url https://github.com/o/r/pull/7 state OPEN draft false base main
                   merge CLEAN review '' checks 0 age 86400 repo o/r branch feat)
  local field file="$gship_gh/pr"
  # Every check comes from the pull request, unless a check says otherwise
  for field in "$@"; do
    if [[ $field == @* ]]; then file="$gship_gh/pr$field"; continue; fi
    fields[${field%%=*}]=${field#*=}
  done
  : ${fields[from_pull_request]:=$fields[checks]}
  for field in ${(ok)fields}; do
    print -r -- "$field=$fields[$field]"
  done > "$file"
}
_gship_env() {  # _gship_env <command>...: run it in the clone, with the stand-ins and no ambient git config
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null PATH="$gship_bin/$gship_agents:$gship_bin:$gship_bin/tools" \
    GSHIP_GH="$gship_gh" GSHIP_CZ="$gship_cz" GSHIP_UP="$gship_up" GSHIP_JQ="$commands[jq]" TESTCWD="$gship_w" "$@"
}
_gship_run() {  # _gship_run <snippet>: its output, stderr included, then its status
  _gship_env _isolated "{ $1 } 2>&1"'; print -r -- "status $?"'
}
# _gship_terminal <snippet> [<text> <keys>]...: run it as _gship_run does, but on
# a terminal, with colours. Each time the terminal shows a text, the state goes
# to $gship_gh/state-before-keys, what was run so far to log-before-keys beside
# it, and the keys are typed. gship_before_reply simulates a concurrent git
# command while the prompt waits.
local -a gship_before_reply
_gship_terminal() {
  local shown="$gship_gh/shown" keys="$gship_gh/keys" text typed i
  rm -f -- "$keys"
  mkfifo "$keys"
  : > "$shown"
  (
    exec > "$keys"
    for text typed in "${@:2}"; do
      for i in {1..400}; do
        grep -qF -- "$text" "$shown" && break
        sleep 0.05
      done
      (( i < 400 )) || exit 1
      if (( ${#gship_before_reply} )); then
        _gship_git "${gship_before_reply[@]}" || exit 1
      fi
      _gship_state > "$gship_gh/state-before-keys"
      _gship_log > "$gship_gh/log-before-keys"
      print -rn -- "$typed"
      : > "$gship_gh/typed"
    done
  ) &
  TERMINAL_KEYS="$keys" _gship_env _isolated_terminal "$with_colours"'
    TRAPINT() { print; print "status 130"; exit 130 }
    { '"$1"' }; print -r -- "status $?"' > "$shown"
  wait $!
  _name_styles < "$shown" | sed $'s/\a/<bell>/g'
}
_gship_state() {  # the branch, every ref here and on origin, and the changed files
  git -C "$gship_w" symbolic-ref --quiet HEAD || git -C "$gship_w" rev-parse HEAD
  git -C "$gship_w" for-each-ref --format='%(refname) %(objectname)'
  git --git-dir="$gship_up" for-each-ref --format='origin has %(refname) %(objectname)'
  git -C "$gship_w" status --porcelain
}
_gship_calls() {  # the gh, cz and sleep calls so far, in order within each program
  cat -- "$gship_gh/log" "$gship_cz/log"
}
_gship_log() {  # what was run of gh, claude, copilot and sleep, but for the reads of the pull request
  grep -v -e '^gh pr view ' -e '^gh pr checks --json event ' "$gship_gh/log"
}
_gship_merged_log() {  # what the log holds after a run to the merge that waited for no checks to appear
  print -r -- "gh pr checks --watch --fail-fast
gh pr merge -d -s --match-head-commit $(git --git-dir="$gship_up" rev-parse main^2)"
}

# --- The history Commitizen sees, also in standalone czbnt -------------------
# Leave origin/HEAD pointing at main in the clone, and advance only the live
# default branch. No local branch, not even main, has the fix.
_gship_behind() {
  _gship_fixture "$1" cz
  _gship_git reset -q --hard main
  : > "$gship_cz/increment"
  _fixture_git clone -q "$gship_up" "$gship_gh/other"
  _fixture_identity "$gship_gh/other"
  _fixture_git -C "$gship_gh/other" commit -q --allow-empty -m 'fix: dependency'
  _fixture_git -C "$gship_gh/other" push -q origin HEAD:stable
  _fixture_git --git-dir="$gship_up" symbolic-ref HEAD refs/heads/stable
}
_gship_behind fresh-czbnt
gship_out="$(_gship_run 'czbnt --yes')"
expect "czbnt --yes fast-forwards only feat to the live default and bumps its patch" \
  $'status 0\nfeat none\nbump: version 1.0.0 → 1.0.1\nfix: dependency' \
  "${gship_out##*$'\n'}
$(git -C "$gship_w" branch --show-current) $(_upstreams "$gship_w" feat)
$(git -C "$gship_w" log --format=%s main..HEAD)"

_gship_release_state() {
  git -C "$gship_w" rev-parse HEAD main
  git -C "$gship_w" status --porcelain --untracked-files=all
  git -C "$gship_w" diff HEAD
  git -C "$gship_w" tag
  git --git-dir="$gship_up" for-each-ref --format='%(refname) %(objectname)'
}
_gship_blocked() {  # command, reason, optional terminal reply
  local before="$(_gship_release_state)" out
  if (( $# == 3 )); then
    out="$(_gship_terminal "$1" 'Fast-forward feat' "$3")"
  else
    out="$(_gship_run "$1")"
  fi
  [[ $out == *"$2"*'status 1' && $out != *'🚢 Ship'* ]] || fail "$1 expected $2, got $out"
  expect "$1 ($2) leaves history and files alone and calls neither gh nor cz" \
    "$before" "$(_gship_release_state)$(_gship_calls)"
}
_gship_behind unsafe
_gship_git push -qu origin feat
_gship_blocked czbnt 'git merge --ff-only origin/stable'
_gship_blocked czbnt 'declined' $'n\n'
_gship_blocked 'czbnt --yes --dry-run' 'dry run'
print new > "$gship_w/extra"
_gship_git config status.showUntrackedFiles no
_gship_blocked 'czbnt --yes' 'untracked'
_gship_git add extra
_gship_blocked 'czbnt --yes' 'uncommitted'
_gship_git reset -q --hard
_gship_git bisect start
_gship_blocked 'czbnt --yes' 'in progress'
_gship_git bisect reset
_gship_git checkout -q --detach
_gship_blocked 'czbnt --yes' 'detached'
_gship_git checkout -q feat
gship_out="$(_gship_terminal 'czbnt' 'Fast-forward feat' $'yes\n')"
expect "czbnt accepts interactive consent despite an up-to-date feature upstream and keeps it" \
  'bump: version 1.0.0 → 1.0.1 refs/remotes/origin/feat' \
  "$(git -C "$gship_w" log -1 --format=%s) $(_upstreams "$gship_w" feat)"

_gship_behind fresh-ship
# Only stable still uses Commitizen. The clone's origin/HEAD names main.
_gship_git checkout -q main
_gship_git rm -q .cz.yaml
_gship_git commit -qm 'build: drop Commitizen on main'
_gship_git push -q origin main
_gship_git checkout -q feat
_gship_blocked 'gship -m --dry-run --yes' 'dry run'
_gship_blocked 'gship -m' 'declined' $'n\n'
gship_out="$(_gship_terminal 'gship -m' 'Fast-forward feat' $'y\n' 'Proceed?' $'n\n')"
expect "gship replans after consent, leaving the fetched patch outside the signing scope" \
  $'  ⏭️ Sign and fold  all signed\n  📈 Bump           czbnt: v1.0.1\nfix: dependency none' \
  "$(print -r -- "$gship_out" | sed 's/<[^>]*>//g' | grep -E '^  .* (Sign and fold|Bump) ')
$(git -C "$gship_w" log -1 --format=%s) $(_upstreams "$gship_w" feat)"

_gship_behind diverged
_gship_git commit -q --allow-empty -m 'feat: local'
_gship_blocked 'gship -m --yes' 'feat is 1 ahead and 1 behind origin/stable'
_gship_blocked 'czbnt --yes' 'git rebase origin/stable'
_gship_git checkout -q --orphan unrelated
_gship_git commit -qm 'feat: unrelated'
_gship_blocked 'czbnt --yes' 'common ancestor'
_gship_git remote set-url origin "$gship_gh/missing"
expect "help stays offline with an unreachable origin" $'status 0\nstatus 0' \
  "$(_gship_run 'czbnt --yes --help' | tail -1; _gship_run 'gship -m --help' | tail -1)"
_gship_blocked 'czbnt --yes' 'cannot discover'
_gship_blocked 'gship -m --yes' 'cannot discover'
_gship_git remote rename origin elsewhere
_gship_blocked 'czbnt --yes' 'missing origin'
_gship_blocked 'gship -m --yes' 'missing origin'

_gship_behind fresh-noop
_gship_git reset -q --hard main
_fixture_git --git-dir="$gship_up" symbolic-ref HEAD refs/heads/main
expect "gship reports a genuine no-op at the latest tag" '  ⏭️ Bump           cz bump finds no increment' \
  "$(_gship_run 'gship -m --dry-run' | grep ' Bump ')"
_gship_git commit -q --allow-empty -m 'docs: explain'
expect "czbnt preserves Commitizen's no-increment status when ahead" 'status 21' \
  "$(_gship_run 'czbnt --yes' | tail -1)"

_gship_behind fresh-terminal
gship_out="$(_gship_terminal 'czbnt --yes')"
expect "explicit --yes also accepts the initial fast-forward in a terminal" \
  'bump: version 1.0.0 → 1.0.1' "$(git -C "$gship_w" log -1 --format=%s)"

_gship_consent_race() {
  _gship_behind "consent-$1"
  local -a gship_before_reply=("${@:2}")
  local out="$(_gship_terminal 'czbnt' 'Fast-forward feat' $'y\n')"
  [[ $out == *'rerun czbnt'*'status 1' ]] || fail "expected refusal after $1, got $out"
  expect "czbnt leaves the checkout alone after $1 while awaiting consent" \
    "$(<"$gship_gh/state-before-keys")" "$(_gship_state)$(_gship_calls)"
}
_gship_consent_race switch checkout -qb other
_gship_consent_race detach checkout -q --detach
_gship_consent_race move reset -q --hard origin/stable

_gship_race() {
  _fixture_git -C "$gship_gh/other" commit -q --allow-empty -m 'fix: late'
  : > "$gship_gh/advance"
  : > "$gship_cz/log"
  local before="$(git -C "$gship_w" rev-parse HEAD)" out
  out="$(_gship_run 'gship -m --yes')"
  [[ $out == *'rerun gship'*'status 1' ]] || fail "expected stale plan refusal, got $out"
  expect "gship --yes stops before $1 if origin moves during planning" \
    "$before" "$(git -C "$gship_w" rev-parse HEAD)$(git -C "$gship_w" status --porcelain)$(_gship_log)$(grep '^cz bump --yes$' "$gship_cz/log")"
}
_gship_behind race-bump
_gship_git fetch -q origin stable
_gship_git reset -q --hard origin/stable
_gship_race bump
_gship_behind race-rebump
_gship_env _isolated 'czbnt --yes' >>"$setup_log" 2>&1
_gship_git commit -q --allow-empty -m 'fix: local'
_gship_race rebump

# --- The merge method -------------------------------------------------------
_gship_fixture method
_gship_pull_request
gship_before="$(_gship_state)"
expect "gship without a merge method fails and points to its help" \
  $'🔴 gship: a merge method is required: -m, -s or -r\nRun \'gship --help\' for usage.\nstatus 1' \
  "$(_gship_run 'gship --yes')"
expect "gship without a merge method reads nothing from gh or cz" '' "$(_gship_calls)"
expect "gship without a merge method changes nothing" "$gship_before" "$(_gship_state)"
expect "gship refuses two merge methods" \
  $'🔴 gship: more than one merge method given: -s and -m\nRun \'gship --help\' for usage.\nstatus 1' \
  "$(_gship_run 'gship --squash -m')"
expect "gship refuses an argument it does not know" \
  $'🔴 gship: unknown argument: 42\nRun \'gship --help\' for usage.\nstatus 1' "$(_gship_run 'gship -s 42')"

# --- Refusals ---------------------------------------------------------------
# _gship_refused <label> <line>: gship -s --yes prints that line and fails,
# reads nothing from gh or cz and changes nothing
_gship_refused() {
  gship_before="$(_gship_state)"
  expect "gship refuses $1" "$2"$'\nstatus 1' "$(_gship_run 'gship -s --yes')"
  expect "gship reads nothing from gh or cz $1" '' "$(_gship_calls)"
  expect "gship changes nothing $1" "$gship_before" "$(_gship_state)"
}
_gship_git checkout -q main
_gship_refused "on the default branch" '🔴 gship: main is the default branch; ship a feature branch'
_gship_git checkout -q -b production feat
_gship_refused "on another trunk branch" '🔴 gship: production is a trunk branch; ship a feature branch'
_gship_git checkout -q --detach feat
_gship_refused "with a detached HEAD" '🔴 gship: HEAD is detached; check out the branch to ship first'
# cz bump commits with -a, so a change to a tracked file would be merged with
# the bump. No step picks up a file that git does not track.
_gship_git checkout -q feat
print changed >> "$gship_w/f"
_gship_refused "with an unstaged change to a tracked file" \
  '🔴 gship: tracked files have uncommitted changes; commit or stash them first'
_gship_git add f
_gship_refused "with a staged change to a tracked file" \
  '🔴 gship: tracked files have uncommitted changes; commit or stash them first'
expect "gship --dry-run refuses uncommitted changes to tracked files too" \
  $'🔴 gship: tracked files have uncommitted changes; commit or stash them first\nstatus 1' \
  "$(_gship_run 'gship -s --dry-run')"
_gship_git reset -q --hard
print new > "$gship_w/untracked"
expect "gship does not refuse a file that git does not track" \
  $'🚢 Ship feat with a squash merge\nstatus 0' \
  "$(_gship_run 'gship -s --dry-run' | sed -n '1p;$p')"
rm -f -- "$gship_w/untracked"
: > "$gship_gh/log"
# main changes the line that feat changes, so the rebase stops on the conflict
_gship_git checkout -q main
print other > "$gship_w/f"
_gship_git commit -qam "feat: other"
_gship_git checkout -q feat
_gship_git rebase main
_gship_refused "in the middle of a rebase" \
  '🔴 gship: a rebase is in progress; finish it with git rebase --continue, or git rebase --abort'
# A commitizen config that git_tag_semver refuses: the tag step would fail after
# the merge
_gship_fixture toml
_gship_git checkout -q main
print -r -- '[tool.commitizen]' > "$gship_w/.cz.toml"
_gship_git add .cz.toml
_gship_git commit -qm "build: configure commitizen"
_gship_git push -q origin main
_gship_git checkout -q feat
_gship_pull_request
_gship_refused "with a commitizen config that git_tag_semver does not read" \
  '🔴 gship: .cz.toml is the commitizen config here, which git_tag_semver cannot read to tag the version: only .cz.yaml, cz.yaml and pyproject.toml are read'

# --- The plan ---------------------------------------------------------------
# _gship_plan <label> <rows>: gship -s --dry-run prints those rows as its plan
# and succeeds, and changes nothing
_gship_plan() {
  gship_before="$(_gship_state)"
  expect "gship --dry-run prints the plan $1" \
    $'🚢 Ship feat with a squash merge\n\n'"$2"$'\n\n🔵 Dry run: nothing changed.\nstatus 0' \
    "$(_gship_run 'gship -s --dry-run')"
  expect "gship --dry-run changes nothing $1" "$gship_before" "$(_gship_state)"
}

# Without commitizen: nothing is signed or pushed yet, and there is no pull request
_gship_fixture plain
_gship_plan "of a branch that was never pushed" \
'  🔏 Sign and fold  gresign: 1 unsigned commit after origin/main
  ⏭️ Bump           not a commitizen repo
  🚀 Push           to origin/feat, once the steps above have changed HEAD
  🔴 Pull request   no pull request for feat: create one with the pr skill, then run gship again
  🧪 Checks         not reached
  🔀 Merge          not reached
  🏷️ Tag            not reached'
expect "gship --dry-run asks gh only for the pull request" \
  'gh pr view --json number,url,state,isDraft,headRefOid,baseRefName,mergeStateStatus,reviewDecision,statusCheckRollup,createdAt,headRepositoryOwner,headRepository,headRefName --jq "number=\(.number)", "url=\(.url)", "state=\(.state)", "draft=\(.isDraft)", "head=\(.headRefOid)", "base=\(.baseRefName)", "merge=\(.mergeStateStatus)", "review=\(.reviewDecision)", "checks=\(.statusCheckRollup | length)", "age=\(now - (.createdAt | fromdateiso8601) | floor)", "repo=\(.headRepositoryOwner.login)/\(.headRepository.name)", "branch=\(.headRefName)"' \
  "$(_gship_calls)"
# The same branch signed and pushed, with a pull request that has no checks
_gship_sign
_gship_git push -q origin feat
_gship_pull_request
_gship_plan "of a signed and pushed branch without commitizen, with each skipped step's reason" \
'  ⏭️ Sign and fold  all signed
  ⏭️ Bump           not a commitizen repo
  ⏭️ Push           origin/feat has HEAD
  📝 Pull request   #7 https://github.com/o/r/pull/7
  ⏭️ Checks         no checks
  🔀 Merge          gh pr merge -d -s
  ⏭️ Tag            not a commitizen repo'

# In a commitizen repo: an unsigned commit and its fixup, pushed before the
# fixup was made, with commits that call for a new version
_gship_fixture cz cz
_gship_git push -q origin feat
print 3 >> "$gship_w/f"
_gship_git commit -qa --fixup HEAD
: > "$gship_cz/increment"
_gship_pull_request checks=2
_gship_plan "of an unsigned branch in a commitizen repo, with the version of the bump" \
'  🔏 Sign and fold  gresign: 2 unsigned commits and 1 fixup after origin/main
  📈 Bump           czbnt: v1.1.0
  🚀 Push           to origin/feat, once the steps above have changed HEAD
  📝 Pull request   #7 https://github.com/o/r/pull/7
  🧪 Checks         the checks of the pushed commit, if any appear within a minute
  🔀 Merge          gh pr merge -d -s, if GitHub then says it can merge
  🏷️ Tag            czt: v1.1.0'
expect "gship --dry-run asks cz only what it would bump" 'cz bump --dry-run --yes' "$(cat -- "$gship_cz/log")"
# Signed and pushed, with a bump commit of its own
_gship_git reset -q --hard HEAD~1
sed -i 's/version: 1.0.0/version: 1.1.0/' "$gship_w/.cz.yaml"
_gship_git commit -qam "bump: version 1.0.0 → 1.1.0"
_gship_sign
_gship_git push -q --force origin feat
: > "$gship_cz/log"
_gship_plan "of a branch that has its bump commit" \
"  ⏭️ Sign and fold  all signed
  ⏭️ Bump           the branch already has a bump commit ($(git -C "$gship_w" rev-parse --short HEAD))
  ⏭️ Push           origin/feat has HEAD
  📝 Pull request   #7 https://github.com/o/r/pull/7
  🧪 Checks         gh pr checks --watch: 2 checks
  🔀 Merge          gh pr merge -d -s
  🏷️ Tag            czt: the version the merge brings in"
expect "gship --dry-run does not ask cz about a branch that has its bump commit" '' "$(cat -- "$gship_cz/log")"
# Commits that call for no new version
_gship_fixture cz-none cz
_gship_sign
_gship_git push -q origin feat
_gship_pull_request checks=1
_gship_plan "of a branch that needs no bump" \
'  ⏭️ Sign and fold  all signed
  ⏭️ Bump           cz bump finds no increment
  ⏭️ Push           origin/feat has HEAD
  📝 Pull request   #7 https://github.com/o/r/pull/7
  🧪 Checks         gh pr checks --watch: 1 check
  🔀 Merge          gh pr merge -d -s
  ⏭️ Tag            no version without a tag'

# Where uv keeps the version, in pyproject.toml's [project]: the one on main was
# never tagged, and the branch has the bump commit for the next
_gship_fixture uv
_gship_git checkout -q main
print -rl -- '[project]' 'version = "1.0.0"' '[tool.commitizen]' 'version_provider = "uv"' \
  'tag_format = "v$version"' > "$gship_w/pyproject.toml"
_gship_git add pyproject.toml
_gship_git commit -qm "build: configure commitizen"
_gship_git push -q origin main
_gship_git checkout -q feat
_gship_sign
sed -i 's/1\.0\.0/1.1.0/' "$gship_w/pyproject.toml"
_gship_git commit -q --gpg-sign -am "bump: version 1.0.0 → 1.1.0"
_gship_git push -q origin feat
_gship_pull_request checks=1
_gship_plan "of a branch in a repo where uv keeps the version" \
"  ⏭️ Sign and fold  all signed
  ⏭️ Bump           the branch already has a bump commit ($(git -C "$gship_w" rev-parse --short HEAD))
  ⏭️ Push           origin/feat has HEAD
  📝 Pull request   #7 https://github.com/o/r/pull/7
  🧪 Checks         gh pr checks --watch: 1 check
  🔀 Merge          gh pr merge -d -s
  🏷️ Tag            czt: v1.0.0, the version the merge brings in"

# gresign --dry-run decides whether a run may start: a fixup with no target
# among the commits does not fold
_gship_fixture unfolded
_gship_git commit -q --allow-empty -m "fixup! no such commit"
_gship_pull_request
gship_before="$(_gship_state)"
gship_out="$(_gship_run 'gship -s --yes')"
expect "gship stops before its plan when gresign --dry-run fails" \
  $'🔴 gship: gresign --dry-run failed, so the branch cannot be signed as it is; nothing changed\nstatus 1' \
  "$(print -r -- "$gship_out" | tail -n 2)"
expect "gship shows what gresign --dry-run said" 1 \
  "$(print -r -- "$gship_out" | grep -c '^🔴 gresign: fixup! no such commit (.*) has no target among the commits before it after origin/main')"
expect "gship changes nothing when gresign --dry-run fails" "$gship_before" "$(_gship_state)"
# With nothing to sign either: gresign refuses a merge commit, which its rebase
# would flatten, whether it is signed or not
_gship_fixture merged
_gship_sign
_gship_git checkout -q -b side
_gship_git commit -q -S --allow-empty -m "feat: on the side"
_gship_git checkout -q feat
_gship_git merge -q -S --no-ff -m "Merge branch 'side' into feat" side
_gship_git branch -q -D side
_gship_git push -q origin feat
_gship_pull_request
gship_before="$(_gship_state)"
gship_out="$(_gship_run 'gship -s --yes')"
expect "gship stops before its plan when gresign --dry-run fails on a branch that is all signed" \
  $'🔴 gresign: 1 merge commit(s) after origin/main; a rebase would flatten them\n🔴 gship: gresign --dry-run failed, so the branch cannot be signed as it is; nothing changed\nstatus 1' \
  "$gship_out"
expect "gship merges nothing when gresign --dry-run fails on a branch that is all signed" \
  "$gship_before 0" "$(_gship_state) $(grep -c '^gh pr merge' "$gship_gh/log")"

# In a terminal, what the run leaves out is dimmed. Anywhere else, and with
# NO_COLOR, the plan and the question hold no escape sequence.
_gship_fixture colours
_gship_git push -q origin feat
_gship_pull_request
gship_before='🚢 Ship feat with a squash merge

  🔏 Sign and fold  gresign: 1 unsigned commit after origin/main
  ⏭️ Bump           not a commitizen repo
  🚀 Push           to origin/feat, once the steps above have changed HEAD
  📝 Pull request   #7 https://github.com/o/r/pull/7
  🧪 Checks         the checks of the pushed commit, if any appear within a minute
  🔀 Merge          gh pr merge -d -s, if GitHub then says it can merge
  ⏭️ Tag            not a commitizen repo
'
expect "gship dims the skipped steps in a terminal" \
"<cyan><bold>🚢 Ship feat with a squash merge<reset>

  🔏 Sign and fold  gresign: 1 unsigned commit after origin/main
<dim>  ⏭️ Bump           not a commitizen repo<reset>
  🚀 Push           to origin/feat, once the steps above have changed HEAD
  📝 Pull request   #7 https://github.com/o/r/pull/7
  🧪 Checks         the checks of the pushed commit, if any appear within a minute
  🔀 Merge          gh pr merge -d -s, if GitHub then says it can merge
<dim>  ⏭️ Tag            not a commitizen repo<reset>

<yellow>Proceed? [y/N]:<reset> n
<yellow>⏭️ Aborted.<reset>
status 1" "$(_gship_terminal 'gship -s' 'Proceed?' $'n\n')"
expect "gship prints no escape sequence in a terminal with NO_COLOR" \
  "$gship_before"$'\nProceed? [y/N]: n\n⏭️ Aborted.\nstatus 1' \
  "$(NO_COLOR=1 _gship_terminal 'gship -s' 'Proceed?' $'n\n')"
expect "gship prints no escape sequence in a pipe" \
  "$gship_before"$'\nProceed? [y/N]: ⏭️ Aborted.\nstatus 1' "$(_gship_run "$with_colours gship -s" | _name_styles)"

# --- A run ------------------------------------------------------------------
_gship_lines() {  # _gship_lines <output>: the lines gship prints for its steps, and how it ended
  print -r -- "${1//<bell>/}" | grep -E '^(🔏|📈|🚀|📝|🧪|🔀|🏷️|⏭️|✅|🔴) (Sign and fold|Bump|Push|Pull request|Checks|Merge|Tag|Aborted|Shipped|gship)[.: ]|^status '
}
_gship_origin() {  # what origin has: its branches, then the subjects on main, newest first
  git --git-dir="$gship_up" for-each-ref --format='%(refname:short)' refs/heads | paste -sd ' '
  git --git-dir="$gship_up" -c gpg.ssh.allowedSignersFile="$gship_signers" log --topo-order --format='%G? %s' main
}

# Unsigned and never pushed, with a pull request whose checks GitHub reports
# ten seconds after the push
_gship_fixture run
_gship_pull_request
_gship_pull_request @10 checks=2
print -r -- '✓ lint  1m2s  https://github.com/o/r/actions/runs/1/job/2' > "$gship_gh/checks"
gship_before="$(_gship_state)"
gship_out="$(_gship_run 'gship -s')"
expect "gship asks before it runs its plan, and stops at any answer but yes" \
  $'Proceed? [y/N]: ⏭️ Aborted.\nstatus 1' "$(print -r -- "$gship_out" | tail -n 2)"
expect "gship changes nothing when the plan is declined" "$gship_before" "$(_gship_state)"
: > "$gship_gh/log"
gship_out="$(_gship_run 'print y | gship -s')"
local gship_head="$(git --git-dir="$gship_up" rev-parse main^2)"
expect "gship runs each step of its plan in turn, and waits for the checks of the commit it pushed" \
"🔏 Sign and fold: gresign: 1 unsigned commit after origin/main
⏭️ Bump: not a commitizen repo
🚀 Push: to origin/feat, a new branch
📝 Pull request: #7 https://github.com/o/r/pull/7
🧪 Checks: waiting up to a minute for the checks of ${gship_head[1,7]} to appear
🧪 Checks: gh pr checks --watch: 2 checks
🔀 Merge: gh pr merge -d -s
⏭️ Tag: not a commitizen repo
✅ Shipped feat
status 0" "$(_gship_lines "$gship_out")"
expect "gship asks once" 1 "$(print -r -- "$gship_out" | grep -c 'Proceed?')"
expect "gship shows the checks as gh shows them" 1 \
  "$(print -r -- "$gship_out" | grep -c '^✓ lint  1m2s  https://github.com/o/r/actions/runs/1/job/2$')"
expect "gship merges the signed commit and deletes the branch, as gh pr merge -d does" \
  $'main\nN Merge pull request #7 from o/feat\nG feat: add two\nN feat: start' "$(_gship_origin)"
expect "gship waits for the checks before it merges the commit it pushed" \
"sleep 5
sleep 5
gh pr checks --watch --fail-fast
gh pr merge -d -s --match-head-commit $gship_head" "$(grep -v '^gh pr view ' "$gship_gh/log")"

# In a commitizen repo, signed and pushed, with commits that call for a new
# version: the bump is made and pushed, and its version tagged on the merge
_gship_fixture run-cz cz
_gship_sign
_gship_git push -q origin feat
: > "$gship_cz/increment"
_gship_pull_request checks=1
print -r -- '✓ lint' > "$gship_gh/checks"
gship_out="$(_gship_run 'print y | gship -m')"
expect "gship bumps, pushes the bump, merges and tags the version, after the one question" \
'⏭️ Sign and fold: all signed
📈 Bump: czbnt: v1.1.0
🚀 Push: to origin/feat, 1 ahead
📝 Pull request: #7 https://github.com/o/r/pull/7
🧪 Checks: gh pr checks --watch: 1 check
🔀 Merge: gh pr merge -d -m
🏷️ Tag: czt: v1.1.0
✅ Shipped feat
status 0' "$(_gship_lines "$gship_out")"
expect "gship asks once, and the tag step does not ask again" 1 "$(print -r -- "$gship_out" | grep -c 'Proceed?')"
expect "gship leaves the bump commit without the tag that cz bump made, for the merge to have it" \
  "$(git --git-dir="$gship_up" rev-parse main) Merge pull request #7 from o/feat" \
  "$(git --git-dir="$gship_up" log -1 --format='%H %s' 'v1.1.0^{commit}')"
expect "gship has cz ask nothing" $'cz bump --dry-run --yes\ncz bump --dry-run --yes\ncz bump --yes' "$(cat -- "$gship_cz/log")"
expect "gship does not leave the post-merge hook's reminder to run czt in a run that tags" 0 \
  "$(print -r -- "$gship_out" | grep -c 'run czt')"

# A clone that does not know origin's default branch, as one made with git init
# and git remote add, where origin's main has a version that was never tagged.
# git_tag_semver asks origin, and the tag step decides as it does.
_gship_fixture no-head cz
_gship_git remote set-head origin -d
_gship_git push -q origin :refs/tags/v1.0.0
_gship_git tag -d v1.0.0
_gship_sign
_gship_git push -q origin feat
_gship_pull_request checks=1
print -r -- '✓ lint' > "$gship_gh/checks"
_gship_plan "with the version that origin has no tag for, in a clone without origin/HEAD" \
'  ⏭️ Sign and fold  all signed
  ⏭️ Bump           cz bump finds no increment
  ⏭️ Push           origin/feat has HEAD
  📝 Pull request   #7 https://github.com/o/r/pull/7
  🧪 Checks         gh pr checks --watch: 1 check
  🔀 Merge          gh pr merge -d -s
  🏷️ Tag            czt: v1.0.0'
: > "$gship_cz/increment"
gship_out="$(_gship_run 'gship -m --yes')"
expect "gship tags every version without a tag in a clone without origin/HEAD" \
'⏭️ Sign and fold: all signed
📈 Bump: czbnt: v1.1.0
🚀 Push: to origin/feat, 1 ahead
📝 Pull request: #7 https://github.com/o/r/pull/7
🧪 Checks: gh pr checks --watch: 1 check
🔀 Merge: gh pr merge -d -m
🏷️ Tag: czt: v1.0.0, v1.1.0
✅ Shipped feat
status 0' "$(_gship_lines "$gship_out")"
expect "gship leaves origin with a tag for each version" \
  $'v1.0.0 feat: start\nv1.1.0 Merge pull request #7 from o/feat' \
  "$(for gship_tag in v1.0.0 v1.1.0; do
       print -r -- "$gship_tag $(git --git-dir="$gship_up" log -1 --format=%s "$gship_tag^{commit}" 2>&1)"
     done)"

# --- The bump commit stays last ----------------------------------------------
# An ssh-keygen that logs the last line of each commit and tag it signs, which is
# the subject in these checks
cat > "$gship_bin/signer" <<'SH'
#!/bin/sh
for file; do :; done
case " $* " in *' -Y sign '*) echo "signed $(tail -n 1 "$file")" >> "$GSHIP_GH/signed" ;; esac
exec ssh-keygen "$@"
SH
chmod +x "$gship_bin/signer"
_gship_add() {  # _gship_add <subject> [<file>]: a signed commit that adds a line to the file, or to one of its own
  print -r -- "$1" >> "$gship_w/${2:-${1//[^a-z]/-}}"
  _gship_git add -A
  _gship_git commit -q -S -m "$1"
}
# _gship_czbnt [<cz bump argument>]...: the bump commit that czbnt makes, of an
# earlier date, as the one that gship makes in the same second would be the same
_gship_czbnt() {
  GIT_COMMITTER_DATE='2026-01-01T00:00:00Z' _gship_env _isolated 'czbnt --yes "$@"' "$@" >>"$setup_log" 2>&1
}
_gship_short() {  # _gship_short <commit>: its short hash
  git -C "$gship_w" rev-parse --short "$1"
}
# _gship_bumped <name>: feat signed, with a feat commit that calls for v1.1.0,
# and a pull request. commit.gpgsign is on, as in the Shared Git config.
_gship_bumped() {
  _gship_fixture "$1" cz
  _gship_sign
  _gship_git config commit.gpgsign true
  _gship_git config gpg.ssh.program "$gship_bin/signer"
  : > "$gship_cz/increment"
  _gship_pull_request
}
_gship_push() {  # push feat, and forget what was logged so far
  _gship_git push -q --force origin feat
  : > "$gship_gh/signed"; : > "$gship_cz/log"
}
# The commits that the merge brought in, oldest first, then the version and the
# changelog on origin's main
_gship_shipped() {
  git --git-dir="$gship_up" -c gpg.ssh.allowedSignersFile="$gship_signers" log --reverse --format='%G? %s' 'main^1..main^2'
  git --git-dir="$gship_up" show main:.cz.yaml | grep '^  version'
  git --git-dir="$gship_up" show main:CHANGELOG.md
}

# A fix after the bump commit, as after a check that failed
_gship_bumped rebump
_gship_czbnt
local gship_bump="$(_gship_short HEAD)"
_gship_add "fix: three"
_gship_push
_gship_plan "of a branch with a commit after its bump commit" \
"  🔏 Sign and fold  drops the bump commit $gship_bump, then gresign: 1 unsigned commit after origin/main
  📈 Bump           czbnt: v1.1.0, in place of the bump commit $gship_bump, which is not the last commit
  🚀 Push           to origin/feat, once the steps above have changed HEAD
  📝 Pull request   #7 https://github.com/o/r/pull/7
  🧪 Checks         the checks of the pushed commit, if any appear within a minute
  🔀 Merge          gh pr merge -d -s, if GitHub then says it can merge
  🏷️ Tag            czt: v1.1.0"
gship_out="$(_gship_run 'gship -m --yes')"
expect "gship drops a bump commit that is not the last one, and bumps again" \
"🔏 Sign and fold: drops the bump commit $gship_bump, then gresign: 1 unsigned commit after origin/main
📈 Bump: czbnt: v1.1.0
🚀 Push: to origin/feat, 2 ahead and 2 behind, with --force-with-lease" "$(_gship_lines "$gship_out" | head -n 3)"
expect "gship ships one bump commit, the last one, whose changelog has every commit" \
'G feat: add two
G fix: three
G bump: version 1.0.0 → 1.1.0
  version: 1.1.0
## v1.1.0

- feat: add two
- fix: three' "$(_gship_shipped)"

expect "gship signs each commit once when it redoes the bump of a branch without fixups" \
  $'signed fix: three\nsigned bump: version 1.0.0 → 1.1.0\nsigned v1.1.0' "$(cat -- "$gship_gh/signed")"

# The merge waits for a review, so the run stops between the new bump commit and
# the tag step
_gship_bumped rebump-untagged
_gship_czbnt
_gship_add "fix: three"
_gship_push
_gship_pull_request merge=BLOCKED review=REVIEW_REQUIRED
_gship_run 'gship -m --yes' >>"$setup_log" 2>&1
expect "gship leaves the bump commit that it makes again without a tag until the merge" \
  $'bump: version 1.0.0 → 1.1.0\nfix: three\nfeat: add two\ntags: v1.0.0, on origin v1.0.0' \
  "$(git --git-dir="$gship_up" log --format=%s main..feat)
tags: $(git -C "$gship_w" tag | paste -sd ' '), on origin $(git --git-dir="$gship_up" tag | paste -sd ' ')"

# A bump commit that cannot be redone: the run stops before its plan
_gship_not_redone() {  # _gship_not_redone <label> <line>: gship -s --yes prints it last and fails, and changes nothing
  gship_before="$(_gship_state)"
  expect "gship stops at a bump commit $1" "$2"$'\nstatus 1' "$(_gship_run 'gship -s --yes')"
  expect "gship --dry-run stops at a bump commit $1" "$2"$'\nstatus 1' "$(_gship_run 'gship -s --dry-run')"
  expect "gship changes nothing at a bump commit $1" "$gship_before" "$(_gship_state)"
}
_gship_bumped rebump-conflict
_gship_czbnt
gship_bump="$(_gship_short HEAD)"
_gship_add "docs: word the changelog" CHANGELOG.md
_gship_add "fix: three"
_gship_push
_gship_not_redone "that a later commit builds on" \
"🔴 gship: cannot drop the bump commit $gship_bump, which is not the last commit: docs: word the changelog ($(_gship_short HEAD~1)) then conflicts in CHANGELOG.md; nothing changed
  Take that out with git rebase -i $gship_bump^, then run gship again."

_gship_fixup() {  # _gship_fixup <commit> <file>: a signed fixup of the commit that adds a line to the file
  print more >> "$gship_w/$2"
  _gship_git commit -q -S -a --fixup "$1"
}
# What cz bump would not write again, were the bump commit dropped
_gship_lost() {  # _gship_lost <label> <bump commit> <what is lost>: gship stops rather than drop that commit
  _gship_push
  _gship_not_redone "$1" \
"🔴 gship: cannot drop the bump commit $2, which is not the last commit: this would lose changes that cz bump does not make again, to $3; nothing changed
  Take that out with git rebase -i $2^, with what has to stay in another commit, then run gship again."
}
_gship_bumped rebump-fixup-lost
_gship_czbnt
_gship_fixup HEAD f
_gship_add "fix: three"
_gship_lost "whose fixup changes a file that cz bump does not write" "$(_gship_short HEAD~2)" \
  "f in fixup! bump: version 1.0.0 → 1.1.0 ($(_gship_short HEAD~1))"
_gship_bumped rebump-renamed-lost
_gship_czbnt
_gship_fixup HEAD f
_gship_git mv f g
_gship_git commit -q -S -m "fix: rename f"
_gship_lost "whose fixup changes a file that a later commit renames" "$(_gship_short HEAD~2)" g
# A line of the config that is not the version
_gship_bumped rebump-config-lost
_gship_czbnt
sed -i 's/cz_conventional_commits/cz_customize/' "$gship_w/.cz.yaml"
_gship_git commit -q -S --amend -a --no-edit
_gship_add "fix: three"
_gship_lost "that changes more than the version in a file that cz bump writes" "$(_gship_short HEAD~1)" \
  ".cz.yaml in bump: version 1.0.0 → 1.1.0 ($(_gship_short HEAD~1))"
# Made by hand, with a subject that starts like a bump commit's
_gship_bumped rebump-by-hand
_gship_add "bump: requests to 2.32" requirements.txt
_gship_add "fix: three"
_gship_lost "that was made by hand" "$(_gship_short HEAD~1)" \
  "requirements.txt in bump: requests to 2.32 ($(_gship_short HEAD~1))"
_gship_bumped rebump-by-hand-docs
_gship_git commit -q -S --amend -m "docs: add two"
_gship_add "bump: requests to 2.32" requirements.txt
_gship_add "docs: note"
_gship_lost "that was made by hand where no commit calls for a version" "$(_gship_short HEAD~1)" \
  "requirements.txt in bump: requests to 2.32 ($(_gship_short HEAD~1))"

# A bump commit that is the last one once the fixups after it are folded stays
_gship_kept() {  # _gship_kept <label>: gship -m keeps the one bump commit of the branch, last, and asks cz nothing
  _gship_push
  gship_out="$(_gship_run 'gship -m --yes')"
  expect "gship keeps a bump commit $1" \
    $'⏭️ Bump: the branch already has a bump commit\n✅ Shipped feat\nG feat: add two\nG bump: version 1.0.0 → 1.1.0' \
    "$(_gship_lines "$gship_out" | grep -E '^(📈|⏭️) Bump|^✅' | sed 's/ (.*//'; _gship_shipped | sed '/^  version/,$d'; cat -- "$gship_cz/log")"
}
_gship_bumped rebump-fixups
_gship_czbnt
_gship_fixup HEAD~1 f
_gship_fixup HEAD~1 CHANGELOG.md
_gship_kept "that only fixups follow"

# The fixups move the line that the last commit adds into the first commit, which
# leaves the last one empty, and the fold drops it
_gship_bumped rebump-vanishes
_gship_czbnt
_gship_add "docs: add three" f
sed -i '$d' "$gship_w/f"
_gship_git commit -q -S -a --fixup HEAD~2
print -r -- "docs: add three" >> "$gship_w/f"
_gship_git commit -q -S -a --fixup HEAD~3
_gship_kept "that is the last one once the fold has dropped the commit after it"

# The fixups fold before cz reads the commits, here one that rewords a fix to a
# feat, and a fixup of the old bump commit goes with it
_gship_bumped rebump-reword
_gship_git commit -q -S --amend -m "fix: add two"
_gship_czbnt
gship_bump="$(_gship_short HEAD)"
_gship_fixup HEAD CHANGELOG.md
local gship_fixup="$(_gship_short HEAD)"
_gship_add "docs: note"
_gship_git commit -q -S --allow-empty -m $'amend! fix: add two\n\nfeat: add two'
_gship_push
gship_out="$(_gship_run 'gship -m --yes')"
expect "gship shows the version that the commits call for once their fixups are folded, and a fixup that goes with the bump commit" \
"  🔏 Sign and fold  drops the bump commit $gship_bump and its fixup $gship_fixup with the changes to CHANGELOG.md, then gresign: 2 unsigned commits and 1 fixup after origin/main
  📈 Bump           czbnt: v1.1.0, in place of the bump commit $gship_bump, which is not the last commit" \
  "$(print -r -- "$gship_out" | grep -E '^  (🔏|📈)')"
expect "gship drops a fixup of the old bump commit with it" \
'G feat: add two
G docs: note
G bump: version 1.0.0 → 1.1.0
  version: 1.1.0
## v1.1.0

- feat: add two' "$(_gship_shipped)"
# Dropping the bump commit signs nothing. gresign signs each commit that it
# rewrites once, but for the target of a fixup: git signs that before the fold,
# and again with each fixup that it folds in.
expect "gship signs each commit once when it redoes the bump, and the target of a fixup once more as git folds that in" \
'signed fix: add two
signed feat: add two
signed docs: note
signed bump: version 1.0.0 → 1.1.0
signed v1.1.0' "$(cat -- "$gship_gh/signed")"

# A version that the commits do not call for, as cz bump --increment makes one
_gship_bumped rebump-forced
_gship_git commit -q -S --amend -m "docs: add two"
_gship_czbnt --increment PATCH
gship_bump="$(_gship_short HEAD)"
_gship_add "docs: note"
_gship_push
_gship_not_redone "whose version no commit calls for" \
"🔴 gship: cannot redo the bump commit $gship_bump, which is not the last commit: the version was v1.0.1, but the commits call for no new one; nothing changed
  Take that out with git rebase -i $gship_bump^, run czbnt with the option for the version you want, such as --increment, then run gship again."
_gship_bumped rebump-forced-higher
_gship_czbnt --increment MAJOR
gship_bump="$(_gship_short HEAD)"
_gship_add "fix: three"
_gship_push
_gship_not_redone "whose version is higher than the commits call for" \
"🔴 gship: cannot redo the bump commit $gship_bump, which is not the last commit: the version was v2.0.0, but the commits call for v1.1.0; nothing changed
  Take that out with git rebase -i $gship_bump^, run czbnt with the option for the version you want, such as --increment, then run gship again."

# As plain cz bump leaves it. cz makes the tag after its commit, too late to fail.
_gship_bumped rebump-tagged
_gship_env _isolated 'cz bump --yes' >>"$setup_log" 2>&1
gship_bump="$(_gship_short HEAD)"
_gship_add "fix: three"
_gship_push
_gship_not_redone "that still has the tag of its version" \
"🔴 gship: cannot redo the bump commit $gship_bump, which is not the last commit: there is a tag v1.1.0 here already, so cz bump would fail to make it; nothing changed
  Delete it with git tag -d v1.1.0, then run gship again."
# What cz does not say
_gship_bumped rebump-unnamed
: > "$gship_cz/unnamed"
expect "gship shows a bump whose version cz does not name" '  📈 Bump           czbnt: a new version' \
  "$(_gship_run 'gship -s --dry-run' | grep '^  📈')"
_gship_czbnt
gship_bump="$(_gship_short HEAD)"
_gship_add "fix: three"
_gship_push
_gship_not_redone "when cz does not name the new version" \
"🔴 gship: cannot redo the bump commit $gship_bump, which is not the last commit: the version was v1.1.0, but the commits call for one that cz bump does not name; nothing changed
  Take that out with git rebase -i $gship_bump^, run czbnt with the option for the version you want, such as --increment, then run gship again."
_gship_bumped rebump-cz-error
_gship_czbnt
gship_bump="$(_gship_short HEAD)"
_gship_add "fix: three"
_gship_push
print -r -- 'InvalidConfigurationError: version_scheme' > "$gship_cz/error"
_gship_not_redone "when cz fails" \
"InvalidConfigurationError: version_scheme
🔴 gship: cz bump --version-files-only failed with status 4, so there is no telling what dropping the bump commit $gship_bump would lose; nothing changed"
_gship_bumped rebump-changelog-file
print -r -- '  changelog_file: CHANGES.md' >> "$gship_w/.cz.yaml"
_gship_git commit -q -S --amend -a --no-edit
_gship_czbnt
gship_bump="$(_gship_short HEAD)"
_gship_add "fix: three"
_gship_push
expect "gship redoes a bump commit with the changelog that the config names" \
  "  📈 Bump           czbnt: v1.1.0, in place of the bump commit $gship_bump, which is not the last commit CHANGES.md" \
  "$(_gship_run 'gship -s --dry-run' | grep '^  📈') $(git -C "$gship_w" ls-files 'CHANGE*')"
# The commands that the config has cz run before a bump
_gship_bumped rebump-hooks
print -r -- '  pre_bump_hooks: echo hook >> "$GSHIP_CZ/hooked"' >> "$gship_w/.cz.yaml"
_gship_git commit -q -S --amend -a --no-edit
_gship_czbnt
_gship_add "fix: three"
_gship_push
_gship_run 'gship -s --dry-run' >/dev/null
expect "gship --dry-run runs no hook of cz when it redoes the bump" hook "$(<"$gship_cz/hooked")"
_gship_run 'gship -m --yes' >/dev/null
expect "gship ships the hooks of cz as they are, and has them run at the bump" \
  $'  pre_bump_hooks: echo hook >> "$GSHIP_CZ/hooked"\nhook\nhook' \
  "$(git --git-dir="$gship_up" show main:.cz.yaml | grep hooks; cat -- "$gship_cz/hooked")"

# More than one, also when the last commit is one
_gship_bumped rebump-several
_gship_git commit -q -S --amend -m "fix: add two"
_gship_czbnt
gship_bump="$(_gship_short HEAD)"
_gship_add "feat: three"
sed -i 's/version: 1.0.1/version: 1.1.0/' "$gship_w/.cz.yaml"
_gship_git commit -q -S -am "bump: version 1.0.1 → 1.1.0"
gship_bump+=" and $(_gship_short HEAD)"
_gship_push
gship_out="$(_gship_run 'gship -m --yes')"
expect "gship says that it drops every bump commit of a branch with more than one" \
"  🔏 Sign and fold  drops the 2 bump commits $gship_bump, then gresign: 1 unsigned commit after origin/main
  📈 Bump           czbnt: v1.1.0, in place of the 2 bump commits $gship_bump" \
  "$(print -r -- "$gship_out" | grep -E '^  (🔏|📈)')"
expect "gship ships one bump commit in place of several" \
'G fix: add two
G feat: three
G bump: version 1.0.0 → 1.1.0
  version: 1.1.0
## v1.1.0

- fix: add two
- feat: three' "$(_gship_shipped)"
_gship_bumped rebump-twice
_gship_czbnt
gship_bump="$(_gship_short HEAD)"
_gship_git commit -q -S --allow-empty -m "bump: version 1.1.0 → 1.1.0"
gship_bump+=" and $(_gship_short HEAD)"
_gship_push
expect "gship drops the bump commits where every other commit is signed" \
"  🔏 Sign and fold  drops the 2 bump commits $gship_bump, all others signed
  📈 Bump           czbnt: v1.1.0, in place of the 2 bump commits $gship_bump" \
  "$(_gship_run 'gship -m --dry-run' | grep -E '^  (🔏|📈)')"
_gship_run 'gship -m --yes' >/dev/null
expect "gship ships one bump commit where every other commit was signed, and signs only that" \
  $'G feat: add two\nG bump: version 1.0.0 → 1.1.0\nsigned bump: version 1.0.0 → 1.1.0\nsigned v1.1.0' \
  "$(_gship_shipped | grep '^[A-Z] '; cat -- "$gship_gh/signed")"

# A merge commit made while gship waits for the answer: gresign refuses it, which
# has to be known before the bump commit is dropped, as that rebase flattens it
_gship_bumped rebump-merge
_gship_czbnt
_gship_add "fix: three"
_gship_git checkout -q -b side HEAD~1
_gship_add "docs: aside"
_gship_git checkout -q feat
gship_out="$(_gship_run "{
  until grep -q 'Proceed?' \"\$GSHIP_GH/plan\"; do $commands[sleep] 0.05; done 2>/dev/null
  git merge -q -m \"Merge branch 'side' into feat\" side
  print y
} | gship -s > \"\$GSHIP_GH/plan\"")"
expect "gship drops no bump commit once gresign would refuse the branch" \
  $'🔴 gresign: 1 merge commit(s) after origin/main; a rebase would flatten them\n🔴 gship: gresign --dry-run failed, so the branch cannot be signed as it is; nothing changed\nstatus 1\nMerge branch \'side\' into feat' \
  "$(print -r -- "$gship_out" | tail -n 3; git -C "$gship_w" log -1 --format=%s)"
# A merge driver that only this clone has, so that the rehearsal in the throwaway
# clone cannot know: it fails to merge the config, which the bump commit and the
# commit after it both change
_gship_bumped rebump-real-conflict
_gship_czbnt
gship_bump="$(_gship_short HEAD)"
sed -i '1i # commitizen' "$gship_w/.cz.yaml"
_gship_git commit -q -S -a -m "docs: explain the config"
_gship_push
_gship_git config merge.broken.driver false
print -r -- '.cz.yaml merge=broken' > "$gship_w/.git/info/attributes"
gship_before="$(_gship_state)"
gship_out="$(_gship_run 'gship -m --yes')"
expect "gship stops when the bump commit does not come out in the run, though it did in the rehearsal" \
"🔏 Sign and fold: drops the bump commit $gship_bump, then gresign: 1 unsigned commit after origin/main
🔴 gship: cannot drop the bump commit $gship_bump, which is not the last commit: docs: explain the config ($(_gship_short HEAD)) then conflicts in .cz.yaml; nothing changed
status 1" "$(_gship_lines "$gship_out")"
expect "gship leaves the branch as it was when the bump commit does not come out in the run" \
  "$gship_before" "$(_gship_state)"
# A branch stacked in the commits that are rewritten moves with them, as it does
# when gresign rewrites them
_gship_bumped rebump-stacked
_gship_git config rebase.updateRefs true
_gship_czbnt
_gship_add "fix: three"
_gship_git branch lower
_gship_add "docs: note"
_gship_push
_gship_pull_request merge=BLOCKED review=REVIEW_REQUIRED
_gship_run 'gship -m --yes' >/dev/null
expect "gship moves a branch stacked on a dropped bump commit with its commits" \
  "$(git -C "$gship_w" rev-parse feat~2) G fix: three" "$(git -C "$gship_w" log -1 --format='%H %G? %s' lower)"
# That run stopped for a review, and nothing has changed since
gship_before="$(_gship_state)"
_gship_pull_request checks=1 merge=BLOCKED review=REVIEW_REQUIRED
expect "gship run again keeps the bump commit that it made, and pushes nothing" \
"⏭️ Sign and fold: all signed
⏭️ Bump: the branch already has a bump commit ($(_gship_short feat))
⏭️ Push: origin/feat has HEAD
$gship_before" \
  "$(print -r -- '✓ lint' > "$gship_gh/checks"; _gship_lines "$(_gship_run 'gship -m --yes')" | head -n 3; _gship_state)"

# Outside commitizen, a commit named like a bump commit is a commit like any other
_gship_fixture rebump-plain
_gship_sign
_gship_add "bump: version 1.0.0 → 1.1.0"
_gship_add "fix: three"
_gship_push
_gship_pull_request
expect "gship drops no commit outside a commitizen repo" \
  $'⏭️ Sign and fold: all signed\n⏭️ Bump: not a commitizen repo\n⏭️ Push: origin/feat has HEAD' \
  "$(_gship_lines "$(_gship_run 'gship -m --yes')" | head -n 3)"

# --- The session that opens a missing pull request ---------------------------
# How claude and copilot are started, as they log that. Neither gets the terminal
# or a way to ask, and neither may do what is gship's to do.
local gship_claude_with='[--model] [haiku] [--effort] [xhigh] [--permission-mode] [auto] [--permission-prompts] [none] [--output-format] [stream-json] [--verbose] [--disallowedTools] [Bash(gh event *)] [Bash(gh pr merge *)] [Bash(git push *)] [Bash(git commit *)] [Monitor]'
local gship_copilot_with='[--model] [claude-haiku-5.5] [--reasoning-effort] [xhigh] [--assisted-approval] [--no-ask-user] [--deny-tool=shell(gh event)] [--deny-tool=shell(git push)] [--deny-tool=shell(git commit)]'
local gship_told='The branch is already pushed. gship, the script that started you, waits for the checks and merges the pull request. Stop once the pull request is'
local gship_told_last='and leave out whatever this repository asks for after that, such as waiting for the merge.'
local gship_claude="claude [-p] [/jtr:pr Open a pull request for the current branch. $gship_told open, $gship_told_last] $gship_claude_with"
local gship_claude_update="claude [-p] [/jtr:pr Pull request #7 of the current branch is already open. Bring its title and body up to date. $gship_told up to date, $gship_told_last] $gship_claude_with"
local gship_copilot="copilot [-p] [Open a pull request for the current branch with the pr skill. $gship_told open, $gship_told_last] $gship_copilot_with"
local gship_copilot_update="copilot [-p] [Pull request #7 of the current branch is already open. Bring its title and body up to date with the pr skill. $gship_told up to date, $gship_told_last] $gship_copilot_with"
local gship_opens='mv "$GSHIP_GH/pr@new" "$GSHIP_GH/pr"'
# What gship asks once a session has ended
local gship_goes_on='Go on to the checks and the merge? [Y/n]:'
_gship_session() {  # _gship_session <sh command>...: what the agent's session does
  print -rl -- "$@" > "$gship_gh/session"
}
_gship_says() {  # _gship_says <json>...: sh commands that print those lines of claude's stream
  local line
  for line in "$@"; do print -r -- "printf '%s\n' ${(qq)line}"; done
}
_gship_fixture session cz
: > "$gship_cz/increment"
_gship_sign
_gship_git push -q origin feat
sed -i 's/version: 1.0.0/version: 1.1.0/' "$gship_w/.cz.yaml"
_gship_git commit -q -S -am "bump: version 1.0.0 → 1.1.0"
_gship_git push -q origin feat
gship_before="$(_gship_state)"
expect "gship --dry-run names the agent that would open the pull request, and predicts the steps after it" \
"🚢 Ship feat with a squash merge

  ⏭️ Sign and fold  all signed
  ⏭️ Bump           the branch already has a bump commit ($(git -C "$gship_w" rev-parse --short HEAD))
  ⏭️ Push           origin/feat has HEAD
  📝 Pull request   none yet: claude opens it with /jtr:pr
  🧪 Checks         the checks of the new pull request, if any appear within a minute
  🔀 Merge          gh pr merge -d -s, if GitHub then says it can merge
  🏷️ Tag            czt: the version the merge brings in, after you press Enter

🔵 Dry run: nothing changed.
status 0" "$(NO_COLOR=1 _gship_terminal 'gship -s --dry-run')"
expect "gship --dry-run starts no session and changes nothing" "$gship_before" "$(_gship_log; _gship_state)"
# Without commitizen, so that no tag waits for Enter. Signed and pushed, so that
# this run pushes nothing. The checks of the new pull request appear ten seconds
# after the session.
_gship_fixture session-run
_gship_sign
_gship_git push -q origin feat
_gship_pull_request @new
_gship_pull_request @10 checks=2
_gship_session "$gship_opens"
print -r -- '✓ lint' > "$gship_gh/checks"
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s' 'Proceed?' $'y\n' "$gship_goes_on" $'\n')"
gship_head="$(git --git-dir="$gship_up" rev-parse main^2)"
expect "gship has claude open a missing pull request, and at an Enter goes on to its checks and the merge" \
"⏭️ Sign and fold: all signed
⏭️ Bump: not a commitizen repo
⏭️ Push: origin/feat has HEAD
📝 Pull request: none yet: claude opens it with /jtr:pr
📝 Pull request: #7 https://github.com/o/r/pull/7
🧪 Checks: waiting up to a minute for the checks of ${gship_head[1,7]} to appear
🧪 Checks: gh pr checks --watch: 2 checks
🔀 Merge: gh pr merge -d -s
⏭️ Tag: not a commitizen repo
✅ Shipped feat
status 0" "$(_gship_lines "$gship_out")"
expect "gship starts claude one-shot with /jtr:pr, and waits for the checks of a pull request it opened without a push" \
"$gship_claude
sleep 5
sleep 5
gh pr checks --watch --fail-fast
gh pr merge -d -s --match-head-commit $gship_head" "$(_gship_log)"
expect "gship rings the bell once the session has ended, shows the link and asks" \
"<bell>📝 Pull request: #7 https://github.com/o/r/pull/7
$gship_goes_on " "$(print -r -- "$gship_out" | grep -A 1 '<bell>')"
expect "gship runs nothing before the answer" "$gship_claude" "$(<"$gship_gh/log-before-keys")"
# The branch has a check of the push before this run, which says nothing of those
# that the new pull request starts
_gship_fixture session-push-checks
_gship_sign
_gship_git push -q origin feat
_gship_pull_request @new checks=1 from_pull_request=0
_gship_pull_request @10 checks=3 from_pull_request=2
_gship_session "$gship_opens"
print -r -- '✓ lint' > "$gship_gh/checks"
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s --yes')"
expect "gship waits for the checks that the new pull request starts, though the branch has one of a push" \
"$gship_claude
sleep 5
sleep 5
gh pr checks --watch --fail-fast
gh pr merge -d -s --match-head-commit $(git --git-dir="$gship_up" rev-parse main^2)" "$(_gship_log)"
expect "gship counts every check of the new pull request" '🧪 Checks: gh pr checks --watch: 3 checks' \
  "$(_gship_lines "$gship_out" | grep -e '--watch')"
# A repository whose workflows all run on a push
_gship_fixture session-only-push-checks
_gship_sign
_gship_git push -q origin feat
_gship_pull_request @new checks=1 from_pull_request=0
_gship_session "$gship_opens"
print -r -- '✓ lint' > "$gship_gh/checks"
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s --yes')"
expect "gship goes on with the checks there are when the new pull request starts none within a minute" \
  $'60\n🧪 Checks: gh pr checks --watch: 1 check\n✅ Shipped feat' \
  "$(cat -- "$gship_gh/clock"; _gship_lines "$gship_out" | grep -e '--watch' -e '^✅')"

# A no leaves the pull request open, and the next run goes on from there
_gship_ready() {  # _gship_ready <name>: a signed and pushed branch, for which a session opens a pull request with a check
  _gship_fixture "$1"
  _gship_sign
  _gship_git push -q origin feat
  _gship_pull_request @new checks=1
  _gship_session "$gship_opens"
  print -r -- '✓ lint' > "$gship_gh/checks"
}
_gship_ready session-no
gship_before="$(_gship_state)"
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s' 'Proceed?' $'y\n' "$gship_goes_on" $'n\n')"
expect "gship stops before the checks at a no after the session" \
"$gship_goes_on n
⏭️ Stopped before the checks: #7 stays open. Run gship again to go on.
status 1
$gship_claude" "$(print -r -- "$gship_out" | tail -n 3; _gship_log)"
expect "gship changes nothing at a no after the session" "$gship_before" "$(_gship_state)"
: > "$gship_gh/log"
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s' 'Proceed?' $'y\n')"
expect "gship run again after a no goes on at the checks, and asks only about its plan" \
"$(_gship_merged_log)
status 0
0" "$(_gship_log; print -r -- "$gship_out" | tail -n 1; print -r -- "$gship_out" | grep -c -e '\[Y/n\]' -e '<bell>')"
_gship_ready session-closed-terminal
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s' 'Proceed?' $'y\n' "$gship_goes_on" $'\x04')"
expect "gship takes the end of its input for a no after the session" \
"⏭️ Stopped before the checks: #7 stays open. Run gship again to go on.
status 1
$gship_claude" "$(print -r -- "$gship_out" | tail -n 2; _gship_log)"
# An Enter pressed while the agent works, which lasts until it is typed
_gship_ready session-typed-ahead
_gship_session "$gship_opens" 'rm -f "$GSHIP_GH/typed"' "$(_gship_says \
    '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Bash","input":{"description":"Open it"}}]}}')" \
  "until [ -f \"\$GSHIP_GH/typed\" ]; do $commands[sleep] 0.05; done; $commands[sleep] 0.2"
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s' 'Proceed?' $'y\n' '· Open it' $'\n' "$gship_goes_on" $'n\n')"
expect "gship takes no Enter typed while the agent worked for an answer" \
"⏭️ Stopped before the checks: #7 stays open. Run gship again to go on.
status 1
$gship_claude" "$(print -r -- "$gship_out" | tail -n 2; _gship_log)"
# --yes leaves nothing to wait for
_gship_ready session-flag
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s --yes')"
expect "gship --yes shows the link after the session, and neither rings nor asks" \
"📝 Pull request: #7 https://github.com/o/r/pull/7
status 0
0" "$(print -r -- "$gship_out" | grep '^📝 Pull request: #7'; print -r -- "$gship_out" | tail -n 1; print -r -- "$gship_out" | grep -c -e '\[Y/n\]' -e '<bell>')"

# What claude says while it works: a line for each tool as it starts to use it,
# which the session waits to see on the terminal, then its closing answer
_gship_fixture session-says
_gship_sign
_gship_git push -q origin feat
_gship_pull_request @new
_gship_session "$(_gship_says \
    '{"type":"system","subtype":"init","model":"claude-haiku-5-5","permissionMode":"auto"}' \
    '{"type":"assistant","message":{"content":[{"type":"thinking","thinking":"Hm."}]},"parent_tool_use_id":null}' \
    '{"type":"assistant","message":{"content":[{"type":"text","text":"I read the branch first."}]},"parent_tool_use_id":null}' \
    '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Bash","input":{"command":"git log","description":"Show the commits\nof the branch"}}]},"parent_tool_use_id":null}')" \
  "for i in \$(seq 100); do grep -q 'of the branch' \"\$GSHIP_GH/shown\" && echo seen >> \"\$GSHIP_GH/log\" && break; $commands[sleep] 0.05; done" \
  "$gship_opens" \
  "$(_gship_says \
    '{"type":"user","message":{"role":"user","content":[{"type":"tool_result","content":"feat: add two","is_error":false}]}}' \
    '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Read","input":{"file_path":"/f"}}]},"parent_tool_use_id":null}' \
    'no JSON' \
    '{"type":"result","subtype":"success","is_error":false,"result":"Opened #7.\n\nIt has no checks."}')"
gship_out="$(_gship_terminal 'gship -s --yes')"
expect "gship prints a line for each tool that claude uses, then its closing answer and the link" \
"<blue>📝 Pull request: none yet: claude opens it with /jtr:pr<reset>
<dim>  · Show the commits of the branch<reset>
<dim>  · Read<reset>

Opened #7.

It has no checks.

<blue>📝 Pull request: #7 https://github.com/o/r/pull/7<reset>" \
  "$(print -r -- "$gship_out" | sed -n '/^<blue>📝/,/^<blue>📝/p')"
expect "gship prints the line of a tool while claude works" seen "$(_gship_log | sed -n 2p)"
# An error of claude's own has no answer
_gship_fixture session-error
_gship_sign
_gship_git push -q origin feat
_gship_session "$(_gship_says \
  '{"type":"result","subtype":"error_during_execution","is_error":true,"errors":["The connection was lost."]}')" 'exit 1'
expect "gship shows what claude failed with when it leaves no pull request" \
"The connection was lost.

🔴 gship: claude left no open pull request for feat: create one with the pr skill, then run gship again
status 1" "$(NO_COLOR=1 _gship_terminal 'gship -s --yes' | tail -n 4)"

# copilot, without claude, on a branch that this run pushes first
_gship_fixture session-copilot
_gship_pull_request @new
_gship_session 'git --git-dir="$GSHIP_UP" log -1 --format="origin has %s" feat >> "$GSHIP_GH/log"' \
  "$gship_opens"
gship_agents=copilot
expect "gship --dry-run names copilot and its skill when claude is not installed" 1 \
  "$(NO_COLOR=1 _gship_terminal 'gship -s --dry-run' | grep -c '^  📝 Pull request   none yet: copilot opens it with the pr skill$')"
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s --yes')"
expect "gship has copilot open the pull request after the push, and waits a minute for its checks" \
'🔏 Sign and fold: gresign: 1 unsigned commit after origin/main
⏭️ Bump: not a commitizen repo
🚀 Push: to origin/feat, a new branch
📝 Pull request: none yet: copilot opens it with the pr skill
📝 Pull request: #7 https://github.com/o/r/pull/7
status 0' "$(_gship_lines "$gship_out" | sed -n '1,5p;$p')"
# copilot has a built-in /pr, which works on a pull request that there is
expect "gship asks copilot for the pr skill in words" \
  "$gship_copilot"$'\norigin has feat: add two' \
  "$(_gship_log | head -n 2)"
gship_agents=both

# What the session may leave that stops the run before the checks
_gship_after_session() {  # _gship_after_session <label> <what the run stops for> <what the session does>...
  _gship_fixture "session-stop-$(( ++gship_stops ))"
  _gship_sign
  _gship_git push -q origin feat
  _gship_pull_request @new checks=1
  _gship_session "${@:3}"
  gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s --yes')"
  expect "gship stops before the checks when the session $1" "🔴 gship: $2"$'\nstatus 1' \
    "$(_gship_lines "$gship_out" | tail -n 2)"
  expect "gship runs nothing after a session that $1" "$gship_claude" "$(_gship_log)"
}
integer gship_stops=0
_gship_after_session "leaves no pull request" \
  'claude left no open pull request for feat: create one with the pr skill, then run gship again' :
_gship_after_session "leaves a closed pull request" \
  'claude left no open pull request for feat: create one with the pr skill, then run gship again' \
  "$gship_opens" 'sed -i s/OPEN/CLOSED/ "$GSHIP_GH/pr"'
_gship_after_session "fails" \
  'claude left no open pull request for feat: create one with the pr skill, then run gship again' 'exit 1'
_gship_after_session "makes a commit" \
  'HEAD has moved during the claude session, so the pull request may lack a commit: run gship again' \
  "$gship_opens" 'git commit -q --allow-empty -m "fix: more"'
_gship_after_session "checks out another branch" \
  'HEAD has moved during the claude session, so the pull request may lack a commit: run gship again' \
  "$gship_opens" 'git checkout -q -b other'
_gship_after_session "changes a tracked file" \
  'tracked files have uncommitted changes after the claude session: commit or stash them, then run gship again' \
  "$gship_opens" 'echo more >> f'
_gship_after_session "stages a new file" \
  'tracked files have uncommitted changes after the claude session: commit or stash them, then run gship again' \
  "$gship_opens" 'echo new > new; git add new'
_gship_after_session "changes a tracked file and leaves no pull request" \
  'tracked files have uncommitted changes after the claude session: commit or stash them, then run gship again' 'echo more >> f'
# In an interactive shell Ctrl-C ends the session only, with this status, also when
# the pull request is open already
_gship_after_session "is interrupted" \
  'the claude session was interrupted, so nothing was merged: run gship again to go on' \
  "$gship_opens" 'exit 130'
# A session that fails with its pull request open, by its status or by what claude
# says of it. --yes asks nothing, so that ends the run.
_gship_after_session "fails with the pull request open" \
  'the claude session failed, so nothing was merged: check #7, then run gship again' "$gship_opens" 'exit 1'
_gship_after_session "reports an error, though its status is 0" \
  'the claude session failed, so nothing was merged: check #7, then run gship again' "$gship_opens" \
  "$(_gship_says '{"type":"result","subtype":"success","is_error":true,"result":"You have hit your usage limit."}')"
_gship_ready session-fails-copilot
_gship_session "$gship_opens" 'exit 1'
gship_agents=copilot
expect "gship --yes stops before the checks when the session of copilot fails" \
"🔴 gship: the copilot session failed, so nothing was merged: check #7, then run gship again
status 1
$gship_copilot" "$(NO_COLOR=1 _gship_terminal 'gship -s --yes' | tail -n 2; _gship_log)"
gship_agents=both
# The question after it is there to say no to, and Enter still means yes
_gship_ready session-fails-asked
_gship_session "$gship_opens" 'exit 1'
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s' 'Proceed?' $'y\n' "$gship_goes_on" $'\n')"
expect "gship says that the session failed before it asks whether to go on" \
"<bell>📝 Pull request: #7 https://github.com/o/r/pull/7
⚠️ The claude session failed: check #7 before you go on.
$gship_goes_on " "$(print -r -- "$gship_out" | grep -A 2 '<bell>')"
expect "gship goes on at an Enter after a session that failed" "$gship_claude
$(_gship_merged_log)
status 0" "$(_gship_log; print -r -- "$gship_out" | tail -n 1)"
# A change that was there when the session began, which here a hook makes during
# the push, stops the run too
_gship_fixture session-changed-before
print -r -- $'#!/bin/sh\necho more >> f' > "$gship_w/.git/hooks/pre-push"
chmod +x "$gship_w/.git/hooks/pre-push"
_gship_pull_request @new checks=1
_gship_session "$gship_opens"
expect "gship stops before the checks when a tracked file was changed before the session" \
  $'🔴 gship: tracked files have uncommitted changes after the claude session: commit or stash them, then run gship again\nstatus 1' \
  "$(_gship_lines "$(NO_COLOR=1 _gship_terminal 'gship -s --yes')" | tail -n 2)"
expect "gship runs nothing after a session that began with a changed tracked file" "$gship_claude" "$(_gship_log)"
# A file that git does not track is no change that the merge could lose
_gship_fixture session-untracked
_gship_sign
_gship_git push -q origin feat
_gship_pull_request @new
_gship_session "$gship_opens" 'echo body > body.md'
expect "gship goes on after a session that leaves an untracked file" $'✅ Shipped feat\nstatus 0' \
  "$(_gship_lines "$(NO_COLOR=1 _gship_terminal 'gship -s --yes')" | tail -n 2)"
# origin has a commit that this branch lacks, and so nothing is pushed: the new
# pull request has origin's commit as its head
_gship_fixture session-behind
_gship_sign
_gship_git commit -q -S --allow-empty -m "feat: newer"
_gship_git push -q origin feat
_gship_git reset -q --hard HEAD~1
_gship_pull_request @new checks=1
_gship_session "$gship_opens"
print -r -- '✓ lint' > "$gship_gh/checks"
gship_head="$(git --git-dir="$gship_up" rev-parse feat)"
expect "gship waits for the checks of the commit on origin when that is ahead of HEAD" \
  "$gship_claude
gh pr checks --watch --fail-fast
gh pr merge -d -s --match-head-commit $gship_head" \
  "$(NO_COLOR=1 _gship_terminal 'gship -s --yes' >/dev/null; _gship_log)"

# What starts no session, with a terminal too
_gship_no_session() {  # _gship_no_session <label> <what the run stops for>
  expect "gship stops at $1 and starts no session" "🔴 gship: $2: create one with the pr skill, then run gship again"$'\nstatus 1' \
    "$(_gship_lines "$(NO_COLOR=1 _gship_terminal 'gship -s --yes')" | tail -n 2)$(_gship_log)"
}
_gship_fixture session-none
_gship_sign
_gship_git push -q origin feat
gship_agents=none
_gship_no_session "a missing pull request with neither claude nor copilot" 'no pull request for feat'
gship_agents=both
_gship_pull_request state=CLOSED
_gship_no_session "a closed pull request" 'no open pull request for feat (#7 is closed)'
_gship_pull_request state=MERGED
_gship_no_session "a merged pull request" 'no open pull request for feat (#7 is merged)'

# --- The session that updates a pull request the branch has outgrown ----------
_gship_pushed() {  # _gship_pushed <time> [<commit>]: feat was pushed then, to what origin has unless a commit is given
  local commit=${2:-$(git --git-dir="$gship_up" rev-parse feat)}
  print -rl -- "$1 $commit" ${(f)"$(cat -- "$gship_gh/pushes" 2>/dev/null)"} > "$gship_gh/pushes.new"
  mv -f -- "$gship_gh/pushes.new" "$gship_gh/pushes"
}
# _gship_written_fixture <name> [cz]: feat is signed, pushed at 10:00 and has a
# pull request made at 10:01, which can merge and has no checks
_gship_written_fixture() {
  _gship_fixture "$@"
  _gship_sign
  _gship_git push -q origin feat
  _gship_pushed 2026-01-01T10:00:00Z
  print created=2026-01-01T10:01:00Z > "$gship_gh/written"
  _gship_pull_request
}
_gship_commit() {  # _gship_commit <git commit argument>...: a signed commit that adds a line to f
  print more >> "$gship_w/f"
  _gship_git commit -q -S -a "$@"
}
local gship_changed='changed since its title and body were written'
# _gship_row <label> <what follows the link>: the pull request's row in the plan
_gship_row() {
  expect "gship's plan $1" "  📝 Pull request   #7 https://github.com/o/r/pull/7$2" \
    "$(NO_COLOR=1 _gship_terminal 'gship -s --dry-run' | grep '^  📝')"
}
_gship_written_fixture outgrown
_gship_row "says nothing of a branch that is as it was when its title and body were written" ''
_gship_commit -m "fix: add more"
_gship_row "shows that the branch changed since its title and body were written" ", $gship_changed"
# Each of the three times counts, and only the newest of them
_gship_git push -q origin feat
_gship_pushed 2026-01-01T11:00:00Z
_gship_row "shows a change that was pushed after its title and body were written" ", $gship_changed"
print edited=2026-01-01T11:00:00Z >> "$gship_gh/written"
_gship_row "says nothing of a change that was pushed before the body was edited" ''
_gship_commit -m "fix: add yet more"
_gship_git push -q origin feat
_gship_pushed 2026-01-01T12:00:00Z
_gship_row "shows a change that was pushed after the body was edited" ", $gship_changed"
print renamed=2026-01-01T12:05:00Z >> "$gship_gh/written"
_gship_row "says nothing of a change that was pushed before the title was edited" ''

# What is no change: the signatures and dates that gresign writes, a fold and
# the bump commit, also one that moved. A commit message is one, and an amend!
# that is yet to fold rewords its target as the fold will.
_gship_written_fixture reworded
_gship_git commit -q --amend -S --date=2026-02-02T00:00:00Z --no-edit
_gship_row "says nothing of a commit that only has a new signature and date" ''
_gship_git commit -q --amend -S -m "fix: add two"
_gship_row "shows a commit message that changed, with the same files" ", $gship_changed"

_gship_written_fixture moved
print -rl -- 2 1 > "$gship_w/f"
_gship_git commit -q -S -a --amend --no-edit
_gship_row "shows a line that is added at another place in its file" ", $gship_changed"

_gship_written_fixture folded
_gship_fixup HEAD f
_gship_row "shows a fixup that changes a file" ", $gship_changed"
_gship_git push -q origin feat
_gship_pushed 2026-01-01T10:00:30Z
_gship_row "says nothing of a fixup that was there when its title and body were written" ''
_gship_run 'gresign' >>"$setup_log" 2>&1
expect "gresign folded the fixup" 1 "$(git -C "$gship_w" rev-list --count origin/main..HEAD)"
_gship_row "says nothing of that fixup once it is folded" ''

_gship_written_fixture amended
_gship_git commit -q -S --allow-empty -m $'amend! feat: add two\n\nfix: add two\n\nCloses #5'
_gship_row "shows an amend! that rewords a commit" ", $gship_changed"
_gship_git push -q origin feat
_gship_pushed 2026-01-01T10:00:30Z
_gship_row "says nothing of an amend! that was there when its title and body were written" ''
_gship_run 'gresign' >>"$setup_log" 2>&1
expect "gresign reworded the commit" $'fix: add two\n\nCloses #5' "$(git -C "$gship_w" log --format=%B origin/main..HEAD)"
_gship_row "says nothing of that amend! once it is folded" ''
_gship_git commit -q -S --allow-empty -m $'squash! fix: add two\n\nCloses #6'
_gship_row "shows a squash! that adds to a commit's message" ", $gship_changed"
_gship_git push -q --force origin feat
_gship_pushed 2026-01-01T10:00:40Z
GIT_EDITOR=true _gship_run 'gresign' >>"$setup_log" 2>&1
expect "gresign added to the commit's message" $'fix: add two\n\nCloses #5\n\nCloses #6' \
  "$(git -C "$gship_w" log --format=%B origin/main..HEAD)"
_gship_row "says nothing of that squash! once it is folded" ''

_gship_bump() {  # _gship_bump <version>: a bump commit, which writes .cz.yaml and CHANGELOG.md
  sed -i "s/version: .*/version: $1/" "$gship_w/.cz.yaml"
  print -r -- "## $1" >> "$gship_w/CHANGELOG.md"
  _gship_git add .cz.yaml CHANGELOG.md
  _gship_git commit -q -S -m "bump: version 1.0.0 → $1"
}
_gship_written_fixture bumped cz
_gship_bump 1.1.0
_gship_row "says nothing of a new bump commit" ''
_gship_git push -q origin feat
_gship_pushed 2026-01-01T10:00:30Z
_gship_git reset -q --hard HEAD~1
_gship_row "says nothing of a bump commit that is gone" ''
_gship_git reset -q --hard origin/main
: > "$gship_cz/increment"
_gship_bump 1.0.1
_gship_git cherry-pick -S origin/feat~1 >>"$setup_log" 2>&1
_gship_row "says nothing of a bump commit that was made again at another place" ''
_gship_commit -m "feat: add more"
_gship_row "shows a change besides the bump commit" ", $gship_changed"

# The bump commit that gship makes again, before that and after
_gship_written_fixture redone cz
: > "$gship_cz/increment"
_gship_czbnt
_gship_add "fix: three"
_gship_git push -q origin feat
_gship_pushed 2026-01-01T10:00:30Z
_gship_pull_request merge=BLOCKED review=REVIEW_REQUIRED
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s --yes')"
expect "gship starts no session where the bump commit that it makes again is all that is new" \
  $'📈 Bump: czbnt: v1.1.0\n📝 Pull request: #7 https://github.com/o/r/pull/7' \
  "$(_gship_lines "$gship_out" | grep -E '^(📈|📝)'; _gship_log | grep claude)"
_gship_pushed 2026-01-01T11:00:00Z
_gship_row "says nothing of a bump commit that gship made again" ''

# main moved on, and the branch with it
_gship_main_moves() {  # _gship_main_moves <sh command>: what a commit on main does in the clone, then feat is rebased onto it
  _gship_git checkout -q main
  (cd -- "$gship_w" && sh -c "$1")
  _gship_git add -A
  _gship_git commit -q -m "feat: something else"
  _gship_git push -q origin main
  _gship_git checkout -q feat
  _gship_git rebase -q --gpg-sign main
}
_gship_written_fixture rebased
_gship_main_moves 'sed -i "1i zero" f; echo new > new'
_gship_row "says nothing of a rebase onto a newer main" ''
sed -i 's/^2/  2/' "$gship_w/f"
_gship_git commit -q -S -a --amend --no-edit
_gship_row "shows a line that is only indented differently" ", $gship_changed"
print -rl -- zero 2 1 > "$gship_w/f"
_gship_git commit -q -S -a --amend --no-edit
_gship_row "shows a line that is added at another place after a rebase" ", $gship_changed"
_gship_written_fixture rebased-taken
print g > "$gship_w/g"
_gship_git add g
_gship_git commit -q -S --amend --no-edit
_gship_git push -q --force origin feat
_gship_pushed 2026-01-01T10:00:30Z
_gship_main_moves 'echo g > g'
_gship_row "shows a rebase onto a main that has taken in a part of the change" ", $gship_changed"
_gship_written_fixture rebased-conflict
_gship_main_moves 'echo theirs >> f'
print -rl -- 1 theirs 2 > "$gship_w/f"
_gship_git add f
GIT_EDITOR=true _gship_git rebase --continue
_gship_row "shows a rebase that stopped on a conflict" ", $gship_changed"
# main has released a version of its own, in the files that the bump commit writes
_gship_written_fixture rebased-bump cz
_gship_bump 1.1.0
_gship_git push -q origin feat
_gship_pushed 2026-01-01T10:00:30Z
_gship_git reset -q --hard HEAD~1
_gship_main_moves 'sed -i "s/version: .*/version: 1.0.1/" .cz.yaml; echo "## 1.0.1" > CHANGELOG.md'
_gship_bump 1.1.0
_gship_row "says nothing of a bump commit made again after a rebase onto a newer version" ''

# The commit that GitHub had is one that this clone never saw, or lacks since a
# force push: it comes from origin, and leaves no ref behind
_gship_forget() {  # drop every commit that no ref of the clone has
  _gship_git reflog expire --expire=now --all
  _gship_git gc -q --prune=now
}
_gship_written_fixture replaced
gship_head="$(git -C "$gship_w" rev-parse HEAD)"
_gship_git commit -q --amend -S --date=2026-02-02T00:00:00Z --no-edit
_gship_git push -q --force origin feat
_gship_pushed 2026-01-01T11:00:00Z
_gship_forget
gship_before="$(_gship_state)"
expect "the clone lacks the commit that GitHub had" 1 \
  "$(git -C "$gship_w" cat-file -e "$gship_head" 2>/dev/null; print $?)"
_gship_row "compares with a commit that only origin still has" ''
expect "gship fetches that commit without a ref for it" "commit $gship_before" \
  "$(git -C "$gship_w" cat-file -t "$gship_head" 2>&1) $(_gship_state)"

# What cannot be read counts as a change
local gship_unknown='could not check whether it changed since its title and body were written'
_gship_written_fixture unread
print graphql > "$gship_gh/unread"
_gship_row "says that GitHub does not give the times" ", $gship_unknown"
print activity > "$gship_gh/unread"
_gship_row "says that GitHub does not give what was pushed" ", $gship_unknown"
rm -f -- "$gship_gh/unread"
print created=2026-01-01T09:00:00Z > "$gship_gh/written"
_gship_row "says that GitHub knows of no push before the title and body were written" ", $gship_unknown"
print edited=2026-01-01T12:00:00Z >> "$gship_gh/written"
_gship_pushed 2026-01-01T11:00:00Z 0000000000000000000000000000000000000000
_gship_row "leaves out the push that deleted the branch" ''
_gship_pushed 2026-01-01T11:30:00Z 1234567890123456789012345678901234567890
_gship_row "says that the commit GitHub had is not to be fetched" ", $gship_unknown"
# A git without merge-tree --merge-base, as before 2.40
_gship_written_fixture rebased-old-git
print -r -- "#!/bin/sh
case \"\$*\" in merge-tree*--merge-base*) echo 'error: unknown option' >&2; exit 129 ;; esac
exec $commands[git] \"\$@\"" > "$gship_bin/git"
chmod +x "$gship_bin/git"
_gship_row "says nothing of an unchanged branch with an older git" ''
_gship_main_moves 'echo new > new'
_gship_row "says that an older git cannot compare a branch after a rebase" ", $gship_unknown"
rm -f -- "$gship_bin/git"

# --dry-run asks nothing. Enter means yes, and the session that follows the push
# edits nothing here, which stops nothing.
_gship_outgrown_fixture() {  # _gship_outgrown_fixture <name>: as _gship_written_fixture, then a commit that is not pushed
  _gship_written_fixture "$1"
  _gship_commit -m "fix: add more"
}
local gship_asks='Update the title and body of #7 with claude? [Y/n]:'
_gship_outgrown_fixture update
gship_before="$(_gship_state)"
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s --dry-run')"
expect "gship --dry-run asks nothing about a pull request that the branch has outgrown" \
  $'  ⏭️ Tag            not a commitizen repo\n\n🔵 Dry run: nothing changed.\nstatus 0' \
  "$(print -r -- "$gship_out" | tail -n 4)"
expect "gship --dry-run starts no session for it and changes nothing" "$gship_before" "$(_gship_log; _gship_state)"
_gship_pull_request @10 checks=2
_gship_session 'git --git-dir="$GSHIP_UP" log -1 --format="origin has %s" feat >> "$GSHIP_GH/log"'
print -r -- '✓ lint' > "$gship_gh/checks"
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s' "$gship_asks" $'\n' 'Proceed?' $'y\n' "$gship_goes_on" $'\n')"
gship_head="$(git --git-dir="$gship_up" rev-parse main^2)"
expect "gship asks after its plan whether to update the title and body, then whether to proceed" \
  "  ⏭️ Tag            not a commitizen repo

$gship_asks "$'\nProceed? [y/N]: y' "$(print -r -- "$gship_out" | grep -B 3 '^Proceed')"
expect "gship has claude update the pull request, and goes on when the session edited nothing" \
"⏭️ Sign and fold: all signed
⏭️ Bump: not a commitizen repo
🚀 Push: to origin/feat, 1 ahead
📝 Pull request: #7 https://github.com/o/r/pull/7, $gship_changed: claude updates them with /jtr:pr
📝 Pull request: #7 https://github.com/o/r/pull/7
🧪 Checks: waiting up to a minute for the checks of ${gship_head[1,7]} to appear
🧪 Checks: gh pr checks --watch: 2 checks
🔀 Merge: gh pr merge -d -s
⏭️ Tag: not a commitizen repo
✅ Shipped feat
status 0" "$(_gship_lines "$gship_out")"
expect "gship rings the bell once an update session has ended, shows the link and asks" \
"<bell>📝 Pull request: #7 https://github.com/o/r/pull/7
$gship_goes_on " "$(print -r -- "$gship_out" | grep -A 1 '<bell>')"
expect "gship runs the session after the push and before the checks" \
"$gship_claude_update
origin has fix: add more
sleep 5
sleep 5
gh pr checks --watch --fail-fast
gh pr merge -d -s --match-head-commit $gship_head" "$(_gship_log)"

# A fix after the bump commit: that is made again before the push, and the session
# comes after it
_gship_written_fixture update-redone cz
: > "$gship_cz/increment"
_gship_czbnt
_gship_git push -q origin feat
_gship_pushed 2026-01-01T10:00:30Z
_gship_add "fix: three"
_gship_pull_request merge=BLOCKED review=REVIEW_REQUIRED
_gship_session 'git --git-dir="$GSHIP_UP" log -3 --format="origin has %s" feat >> "$GSHIP_GH/log"'
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s --yes')"
expect "gship makes the bump commit again before the session that updates the pull request" \
"$gship_claude_update
origin has bump: version 1.0.0 → 1.1.0
origin has fix: three
origin has feat: add two" "$(_gship_log | grep -v '^sleep ')"

# The answers. In each run the branch is pushed already, and the one check comes
# from no pull request event, so that a wait as for a new pull request would show
# in the log.
_gship_answer_fixture() {  # _gship_answer_fixture <name> [pull request field]...
  _gship_outgrown_fixture "$1"
  _gship_git push -q origin feat
  _gship_pushed 2026-01-01T11:00:00Z
  _gship_pull_request checks=1 from_pull_request=0 "${@:2}"
  print -r -- '✓ lint' > "$gship_gh/checks"
}
_gship_answer_fixture update-yes
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s' "$gship_asks" $'y\n' 'Proceed?' $'y\n' "$gship_goes_on" $'\n')"
expect "gship starts one session at a yes, and waits for no new checks without a push" \
  "$gship_claude_update"$'\n'"$(_gship_merged_log)" "$(_gship_log)"
_gship_answer_fixture update-flag
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s --yes')"
expect "gship --yes starts one session" \
  "$gship_claude_update"$'\n'"$(_gship_merged_log)" "$(_gship_log)"
expect "gship --yes asks nothing about the title and body" 0 "$(print -r -- "$gship_out" | grep -c -e '\[Y/n\]' -e 'Proceed')"
_gship_answer_fixture update-no
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s' "$gship_asks" $'n\n' 'Proceed?' $'y\n')"
expect "gship goes on without a session at a no" "$(_gship_merged_log)" "$(_gship_log)"
expect "gship says that it keeps the title and body after a no, and warns of nothing" \
  $'📝 Pull request: #7 https://github.com/o/r/pull/7, title and body kept as they are\n0' \
  "$(_gship_lines "$gship_out" | grep '^📝'; print -r -- "$gship_out" | grep -c '^⚠️')"
_gship_answer_fixture update-declined
gship_before="$(_gship_state)"
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s' "$gship_asks" $'\n' 'Proceed?' $'\n')"
expect "gship starts no session when the plan is declined, whose default stays no" \
  $'⏭️ Aborted.\nstatus 1\n'"$gship_before" "$(print -r -- "$gship_out" | tail -n 2; _gship_log; _gship_state)"

# A merge that waits for a review does not keep the session from running. With
# nothing else to run, a no leaves the stop and no plan to confirm.
_gship_answer_fixture update-review merge=BLOCKED review=REVIEW_REQUIRED checks=0
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s' "$gship_asks" $'n\n')"
expect "gship stops after a no when nothing else is left to run" \
  $'🔴 gship: #7 waits for a review: run gship again once it is approved\nstatus 1' \
  "$(print -r -- "$gship_out" | sed '1,/\[Y\/n\]/d')"
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s' "$gship_asks" $'\n' 'Proceed?' $'y\n' "$gship_goes_on" $'\n')"
expect "gship asks again in the next run, and starts the session of a pull request that waits for a review" \
  "🔴 gship: #7 waits for a review: run gship again once it is approved
status 1
$gship_claude_update" "$(print -r -- "$gship_out" | tail -n 2; _gship_log)"

# With GitHub's history unread, the question is the same
_gship_answer_fixture update-unread
print activity > "$gship_gh/unread"
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s' "$gship_asks" $'\n' 'Proceed?' $'y\n' "$gship_goes_on" $'\n')"
expect "gship asks and starts the session when it could not check for changes" \
  "📝 Pull request: #7 https://github.com/o/r/pull/7, $gship_unknown: claude updates them with /jtr:pr
$gship_claude_update" \
  "$(_gship_lines "$gship_out" | grep -m 1 '^📝'; _gship_log | head -n 1)"

_gship_answer_fixture update-copilot
gship_agents=copilot
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s' 'Update the title and body of #7 with copilot? [Y/n]:' $'\n' 'Proceed?' $'y\n' "$gship_goes_on" $'\n')"
expect "gship asks copilot for the pr skill in words to update the pull request" \
  "$gship_copilot_update"$'\n'"$(_gship_merged_log)" \
  "$(_gship_log)"
gship_agents=both

# claude's session is read through jq, which a machine can lack. copilot's is not,
# and neither is a run without a session.
_gship_without_jq() {  # _gship_without_jq <label> [<text> <keys>]...: gship -s says so, starts no session and changes nothing
  gship_before="$(_gship_state)"
  expect "gship stops before it changes anything when it has no jq for a session that $1" \
    $'🔴 gship: jq is required, but not found.\nstatus 1\n'"$gship_before" \
    "$(NO_COLOR=1 _gship_terminal 'gship -s' "${@:2}" | tail -n 2; _gship_log; _gship_state)"
}
rm -f -- "$gship_bin/tools/jq"
_gship_fixture no-jq-open
_gship_pull_request @new
_gship_session "$gship_opens"
_gship_without_jq "opens a pull request"
gship_agents=copilot
expect "gship has copilot open a pull request without jq" $'✅ Shipped feat\nstatus 0' \
  "$(_gship_lines "$(NO_COLOR=1 _gship_terminal 'gship -s --yes')" | tail -n 2)"
gship_agents=both
_gship_outgrown_fixture no-jq-update
_gship_without_jq "updates one" "$gship_asks" $'\n'
gship_before="$(_gship_state)"
expect "gship --yes stops before it changes anything when it has no jq for a session that updates a pull request" \
  $'🔴 gship: jq is required, but not found.\nstatus 1\n'"$gship_before" \
  "$(NO_COLOR=1 _gship_terminal 'gship -s --yes' | tail -n 2; _gship_log; _gship_state)"
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s' "$gship_asks" $'n\n' 'Proceed?' $'y\n')"
expect "gship goes on without a session at a no where it has no jq" $'✅ Shipped feat\nstatus 0' \
  "$(_gship_lines "$gship_out" | tail -n 2)"
ln -s -- "$commands[jq]" "$gship_bin/tools/"

# With nobody to ask, or nobody to have the session
local gship_warning='⚠️ The title and body of #7 may be out of date: update them with the pr skill'
_gship_answer_fixture update-no-agent
gship_agents=none
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s' 'Proceed?' $'y\n')"
gship_agents=both
expect "gship warns and goes on with neither claude nor copilot" \
  "$gship_warning"$'\nstatus 0\n'"$(_gship_merged_log)" \
  "$(print -r -- "$gship_out" | grep '^⚠️'; print -r -- "$gship_out" | tail -n 1; _gship_log)"
_gship_answer_fixture update-no-terminal
gship_out="$(_gship_run 'print y | gship -s')"
expect "gship warns and goes on without a terminal" \
  "$gship_warning"$'\nstatus 0\n'"$(_gship_merged_log)" \
  "$(print -r -- "$gship_out" | grep '^⚠️'; print -r -- "$gship_out" | tail -n 1; _gship_log)"
_gship_answer_fixture update-no-terminal-review merge=BLOCKED review=REVIEW_REQUIRED checks=0
expect "gship warns without a terminal too when nothing is left to run" \
  "$gship_warning"$'\n🔴 gship: #7 waits for a review: run gship again once it is approved\nstatus 1' \
  "$(_gship_run 'gship -s' | tail -n 3)"

# What stops the run after a session that opened a pull request stops it here too
_gship_after_update() {  # _gship_after_update <label> <what the run stops for> <what the session does>...
  _gship_answer_fixture "update-stop-$(( ++gship_stops ))"
  _gship_session "${@:3}"
  gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s --yes')"
  expect "gship stops before the checks when an update session $1" \
    "🔴 gship: $2"$'\nstatus 1\n'"$gship_claude_update" \
    "$(_gship_lines "$gship_out" | tail -n 2; _gship_log)"
}
_gship_after_update "makes a commit" \
  'HEAD has moved during the claude session, so the pull request may lack a commit: run gship again' \
  'git commit -q --allow-empty -m "fix: more"'
_gship_after_update "changes a tracked file" \
  'tracked files have uncommitted changes after the claude session: commit or stash them, then run gship again' \
  'echo more >> f'
_gship_after_update "fails" \
  'the claude session failed, so nothing was merged: check #7, then run gship again' 'exit 1'
_gship_after_update "closes the pull request" \
  'claude left no open pull request for feat: create one with the pr skill, then run gship again' \
  'sed -i s/OPEN/CLOSED/ "$GSHIP_GH/pr"'

# --- The wait before the tag ------------------------------------------------
_gship_untagged_pull_request() {  # _gship_untagged_pull_request <name>: one whose merge brings in v1.1.0
  _gship_fixture "$1" cz
  : > "$gship_cz/increment"
  _gship_sign
  _gship_git push -q origin feat
  _gship_pull_request checks=1
  print -r -- '✓ lint' > "$gship_gh/checks"
}
_gship_tagged() {  # the tags on origin
  git --git-dir="$gship_up" tag | paste -sd ' '
}
_gship_untagged_pull_request wait
gship_out="$(_gship_terminal 'gship -s --yes' 'Press Enter to' $'\n')"
expect "gship rings the bell once and waits for Enter before it tags, also with --yes" \
"<blue>🏷️ Tag: czt: v1.1.0, after you press Enter<reset>
<bell><blue>🏷️ Merged, and waiting for a tag: v1.1.0. Ctrl-C leaves it untagged, and czt tags it later.<reset>
<yellow>Press Enter to sign the tag and push it:<reset> " "$(print -r -- "$gship_out" | grep -A 2 '^<blue>🏷️ Tag')"
expect "gship tags nothing before Enter" '0 1' \
  "$(grep -c 'refs/tags/v1.1.0' "$gship_gh/state-before-keys") $(grep -c 'origin has refs/tags/v1.0.0' "$gship_gh/state-before-keys")"
expect "gship tags the version after Enter" $'v1.0.0 v1.1.0\n<green>✅ Shipped feat<reset>\nstatus 0' \
  "$(_gship_tagged; print -r -- "$gship_out" | tail -n 2)"
expect "gship rings no second time" 1 "$(print -r -- "$gship_out" | grep -o '<bell>' | grep -c .)"
# A pipe takes the lines, but the wait is for somebody at the terminal
_gship_untagged_pull_request piped
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s --yes | tee "$GSHIP_GH/piped"' 'Press Enter to' $'\n')"
expect "gship rings the bell on the terminal when its output goes to a pipe, and not in the pipe" '1 0 1' \
  "$(print -r -- "$gship_out" | grep -c '^<bell>') $(grep -c $'\a' "$gship_gh/piped") $(grep -c 'Press Enter to' "$gship_gh/piped")"
# An Enter pressed during the wait for the checks, which last until it is typed,
# is no hand on the key
_gship_untagged_pull_request typed-ahead
print -r -- "until [ -f \"\$GSHIP_GH/typed\" ]; do $commands[sleep] 0.05; done; $commands[sleep] 0.2" > "$gship_gh/watching"
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s --yes' 'gh pr checks --watch' $'\n' 'Press Enter to' $'\n')"
expect "gship tags nothing for an Enter pressed before it waits for one" 0 \
  "$(grep -c 'refs/tags/v1.1.0' "$gship_gh/state-before-keys")"
expect "gship tags the version after an Enter pressed while it waits" 'v1.0.0 v1.1.0' "$(_gship_tagged)"
_gship_untagged_pull_request interrupted
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s --yes' 'Press Enter to' $'\x03')"
expect "gship leaves the version untagged at Ctrl-C" 'v1.0.0 status 130' \
  "$(_gship_tagged) $(print -r -- "$gship_out" | tail -n 1)"
_gship_untagged_pull_request closed-terminal
gship_out="$(NO_COLOR=1 _gship_terminal 'gship -s --yes' 'Press Enter to' $'\x04')"
expect "gship leaves the version untagged when its input ends" \
  $'v1.0.0\n🔴 gship: #7 is merged, but its version is not tagged: run czt\nstatus 1' \
  "$(_gship_tagged; print -r -- "$gship_out" | tail -n 2)"
expect "gship says in its plan that the tag waits for Enter, where there is a terminal" 1 \
  "$(print -r -- "$gship_out" | grep -c '^  🏷️ Tag            czt: v1.1.0, after you press Enter$')"
# No version to tag
_gship_fixture no-wait cz
_gship_sign
_gship_git push -q origin feat
_gship_pull_request
gship_out="$(_gship_terminal 'gship -s --yes')"
expect "gship neither rings nor waits without a version to tag" \
  $'<dim>⏭️ Tag: no version without a tag<reset>\n<green>✅ Shipped feat<reset>\nstatus 0' \
  "$(print -r -- "$gship_out" | tail -n 3; print -r -- "$gship_out" | grep -e '<bell>' -e 'Press Enter to')"

# --- Stops, and the run after one -------------------------------------------
# No pull request, and no terminal for a session that opens one: the branch is
# signed and pushed, and the run stops there
_gship_fixture no-pr
gship_out="$(_gship_run 'gship -s --yes')"
expect "gship stops at a branch with no pull request and names the pr skill" \
'🔏 Sign and fold: gresign: 1 unsigned commit after origin/main
⏭️ Bump: not a commitizen repo
🚀 Push: to origin/feat, a new branch
🔴 gship: no pull request for feat: create one with the pr skill, then run gship again
status 1' "$(_gship_lines "$gship_out")"
expect "gship starts no session without a terminal, and merges nothing without a pull request" '' "$(_gship_log)"
expect "gship --yes asks nothing" 0 "$(print -r -- "$gship_out" | grep -c 'Proceed?')"
# With nothing left to do before it, the stop needs no answer
gship_before="$(_gship_state)"
gship_out="$(_gship_run 'gship -s')"
expect "gship does not ask when its plan stops before any step runs" \
'  ⏭️ Sign and fold  all signed
  ⏭️ Bump           not a commitizen repo
  ⏭️ Push           origin/feat has HEAD
  🔴 Pull request   no pull request for feat: create one with the pr skill, then run gship again
  🧪 Checks         not reached
  🔀 Merge          not reached
  🏷️ Tag            not reached

🔴 gship: no pull request for feat: create one with the pr skill, then run gship again
status 1' "$(print -r -- "$gship_out" | tail -n +3)"
expect "gship changes nothing when its plan stops before any step runs" "$gship_before" "$(_gship_state)"
# A pull request that is closed is not an open one
_gship_pull_request state=CLOSED
expect "gship stops at a closed pull request" \
  $'🔴 gship: no open pull request for feat (#7 is closed): create one with the pr skill, then run gship again\nstatus 1' \
  "$(_gship_lines "$(_gship_run 'gship -s --yes')")"

# A check that fails: the run stops before the merge and names it
_gship_pull_request checks=2
print -r -- $'✓ lint\nX smoke' > "$gship_gh/checks"
print 1 > "$gship_gh/checks_rc"
print -r -- $'smoke\thttps://github.com/o/r/actions/runs/1/job/3\nlater\thttps://github.com/o/r/actions/runs/1/job/4' > "$gship_gh/failed"
: > "$gship_gh/log"
gship_out="$(_gship_run 'gship -s --yes')"
expect "gship stops at the first check that fails, and names it with its link" \
'⏭️ Sign and fold: all signed
⏭️ Bump: not a commitizen repo
⏭️ Push: origin/feat has HEAD
📝 Pull request: #7 https://github.com/o/r/pull/7
🧪 Checks: gh pr checks --watch: 2 checks
🔴 gship: the check smoke failed, so #7 was not merged: https://github.com/o/r/actions/runs/1/job/3
status 1' "$(_gship_lines "$gship_out")"
expect "gship does not merge after a failed check" 0 "$(grep -c '^gh pr merge' "$gship_gh/log")"
print -r -- $'smoke\thttps://github.com/o/r/actions/runs/1/job/3' > "$gship_gh/failed"
expect "gship names the only check that fails with its link" \
  $'🔴 gship: the check smoke failed, so #7 was not merged: https://github.com/o/r/actions/runs/1/job/3\nstatus 1' \
  "$(_gship_lines "$(_gship_run 'gship -s --yes')" | tail -n 2)"

# The checks pass, and the pull request waits for a review: the run stops at the
# merge, and the run after the review goes on from there
print 0 > "$gship_gh/checks_rc"
_gship_pull_request checks=2 merge=BLOCKED review=REVIEW_REQUIRED
gship_out="$(_gship_run 'gship -s --yes')"
expect "gship stops at the merge of a pull request that waits for a review" \
'⏭️ Sign and fold: all signed
⏭️ Bump: not a commitizen repo
⏭️ Push: origin/feat has HEAD
📝 Pull request: #7 https://github.com/o/r/pull/7
🧪 Checks: gh pr checks --watch: 2 checks
🔴 gship: #7 waits for a review: run gship again once it is approved
status 1' "$(_gship_lines "$gship_out")"
expect "gship shows the stop in its plan" 1 \
  "$(print -r -- "$gship_out" | grep -c '^  🔴 Merge          #7 waits for a review: run gship again once it is approved$')"
_gship_pull_request checks=2 review=APPROVED
gship_out="$(_gship_run 'gship -s --yes')"
expect "gship run again after the review goes on at the merge" \
'⏭️ Sign and fold: all signed
⏭️ Bump: not a commitizen repo
⏭️ Push: origin/feat has HEAD
📝 Pull request: #7 https://github.com/o/r/pull/7
🧪 Checks: gh pr checks --watch: 2 checks
🔀 Merge: gh pr merge -d -s
⏭️ Tag: not a commitizen repo
✅ Shipped feat
status 0' "$(_gship_lines "$gship_out")"
expect "gship merged what the first run signed and pushed" \
  $'main\nN Merge pull request #7 from o/feat\nG feat: add two\nN feat: start' "$(_gship_origin)"

# --- What GitHub has yet to say ---------------------------------------------
# No checks appear after the push: a minute later the pull request has none
_gship_fixture no-checks
_gship_pull_request
gship_out="$(_gship_run 'gship -r --yes')"
expect "gship treats a pull request as having no checks a minute after its push" \
"🔏 Sign and fold: gresign: 1 unsigned commit after origin/main
⏭️ Bump: not a commitizen repo
🚀 Push: to origin/feat, a new branch
📝 Pull request: #7 https://github.com/o/r/pull/7
🧪 Checks: waiting up to a minute for the checks of $(git --git-dir="$gship_up" rev-parse --short=7 main^2) to appear
⏭️ Checks: no checks appeared within a minute
🔀 Merge: gh pr merge -d -r
⏭️ Tag: not a commitizen repo
✅ Shipped feat
status 0" "$(_gship_lines "$gship_out")"
expect "gship waits a minute for checks after its push" 60 "$(<"$gship_gh/clock")"
# Without a push of its own, no checks means none at once, and GitHub is given
# time to say whether the pull request can merge
_gship_fixture unknown
_gship_sign
_gship_git push -q origin feat
_gship_pull_request merge=UNKNOWN
_gship_pull_request @10 merge=CLEAN
gship_out="$(_gship_run 'gship -s --yes')"
expect "gship skips the checks at once without a push of its own, and waits for GitHub to say that the pull request can merge" \
'⏭️ Sign and fold: all signed
⏭️ Bump: not a commitizen repo
⏭️ Push: origin/feat has HEAD
📝 Pull request: #7 https://github.com/o/r/pull/7
⏭️ Checks: no checks
🔀 Merge: gh pr merge -d -s
⏭️ Tag: not a commitizen repo
✅ Shipped feat
status 0' "$(_gship_lines "$gship_out")"
expect "gship waits only for the merge state" 10 "$(<"$gship_gh/clock")"
# A run that comes right after another one, which pushed or opened the pull
# request and then stopped, as at a no after the session: GitHub shows no checks
# yet, or only those from before
_gship_just_pushed() {  # _gship_just_pushed <name> [pull request field]...: feat was pushed just now, by another run
  _gship_fixture "$1"
  _gship_sign
  _gship_git push -q origin feat
  _gship_pushed "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  _gship_pull_request "${@:2}"
  print -r -- '✓ lint' > "$gship_gh/checks"
}
_gship_checks_row() {  # _gship_checks_row <label> <detail>: the row of the checks in the plan, which waits for nothing
  expect "gship's plan $1" "$2 " \
    "$(_gship_run 'gship -s --dry-run' | sed -n 's/^  [^ ]* Checks  *//p') $(cat -- "$gship_gh/clock" 2>/dev/null)"
}
_gship_just_pushed again-pushed
_gship_pull_request @10 checks=2
_gship_checks_row "has the checks of a commit that the run before pushed" \
  'the checks of the pushed commit, if any appear within a minute'
gship_out="$(_gship_run 'gship -s --yes')"
expect "gship waits for the checks of a commit that the run before pushed" \
"🧪 Checks: waiting up to a minute for the checks of $(git --git-dir="$gship_up" rev-parse --short=7 main^2) to appear
🧪 Checks: gh pr checks --watch: 2 checks
sleep 5
sleep 5
$(_gship_merged_log)" "$(_gship_lines "$gship_out" | grep ' Checks: '; _gship_log)"
_gship_just_pushed again-old-head checks=1 head=$(git --git-dir="$gship_up" rev-parse main)
_gship_pull_request @10 checks=1
_gship_run 'gship -s --yes' >/dev/null
expect "gship takes the checks of the commit before for none of a commit that the run before pushed" \
  $'sleep 5\nsleep 5\n'"$(_gship_merged_log)" "$(_gship_log)"
_gship_just_pushed again-opened checks=1 from_pull_request=0 age=20
_gship_pull_request @10 checks=3 from_pull_request=2
_gship_run 'gship -s --yes' >/dev/null
expect "gship waits for the checks that a pull request starts which the run before opened" \
  $'sleep 5\nsleep 5\n'"$(_gship_merged_log)" "$(_gship_log)"
_gship_just_pushed again-opened-none age=20
_gship_checks_row "has the checks of a pull request that the run before opened" \
  'the checks of the new pull request, if any appear within a minute'
# Not a minute after the push or the opening alone, as clocks differ
_gship_just_pushed again-later age=180
print -r -- "$(date -u -d '3 minutes ago' +%Y-%m-%dT%H:%M:%SZ) $(git -C "$gship_w" rev-parse feat)" > "$gship_gh/pushes"
_gship_checks_row "has no checks three minutes after the run before" 'no checks'
_gship_run 'gship -s --yes' >/dev/null
expect "gship skips the checks at once three minutes after the run before" \
  "$(_gship_merged_log | tail -n 1)" "$(_gship_log)"
# Better a minute too long than a merge without its checks
_gship_just_pushed again-unread
print activity > "$gship_gh/unread"
gship_out="$(_gship_run 'gship -s --yes')"
expect "gship waits a minute when GitHub does not say when the commit was pushed" \
  $'60\n⏭️ Checks: no checks appeared within a minute' \
  "$(cat -- "$gship_gh/clock" 2>&1; _gship_lines "$gship_out" | grep '^⏭️ Checks')"
# Each state that GitHub gives for a pull request that cannot merge
_gship_fixture states
_gship_sign
_gship_git push -q origin feat
_gship_stops() {  # _gship_stops <label> <what the run stops for> [pull request field]...
  _gship_pull_request "${@:3}"
  expect "gship stops at a pull request that $1" "🔴 gship: #7 $2"$'\nstatus 1' \
    "$(_gship_lines "$(_gship_run 'gship -s --yes')" | tail -n 2)"
}
_gship_stops "is a draft" 'is a draft: mark it ready for review, then run gship again' merge=DRAFT draft=true
_gship_stops "has changes requested" 'waits for the changes a review requested: run gship again once it is approved' \
  merge=BLOCKED review=CHANGES_REQUESTED
_gship_stops "conflicts" 'conflicts with main: resolve that, then run gship again' merge=DIRTY
_gship_stops "is behind" 'waits for feat to be brought up to date with main: do that, then run gship again' merge=BEHIND
_gship_stops "a rule blocks" \
  'waits for something that the rules of main require, such as a check: see https://github.com/o/r/pull/7, then run gship again' \
  merge=BLOCKED review=APPROVED
_gship_stops "GitHub says nothing of" 'has no answer from GitHub yet on whether it can merge: run gship again' merge=UNKNOWN
expect "gship merged none of them" 0 "$(grep -c '^gh pr merge' "$gship_gh/log")"

# --- The upstream -----------------------------------------------------------
# The merge deletes the branch, so each of these runs stops at a check that fails
_gship_fixture upstream
_gship_pull_request checks=1
: > "$gship_gh/checks"
print 1 > "$gship_gh/checks_rc"
# _gship_tracks <label> <push line> <upstream>: gship -s --yes prints that line
# for its push step, and feat has that upstream afterwards
_gship_tracks() {
  gship_out="$(_gship_run 'gship -s --yes')"
  expect "gship $1" "$2"$'\n'"$3" "$(_gship_lines "$gship_out" | grep ' Push: '; _upstreams "$gship_w" feat)"
}
gship_out="$(_gship_run 'gship -s --dry-run')"
expect "gship --dry-run leaves a branch without an upstream" none "$(_upstreams "$gship_w" feat)"
_gship_tracks "has a branch without an upstream track the branch it was pushed to" \
  '🚀 Push: to origin/feat, a new branch' refs/remotes/origin/feat
_gship_git branch -q --unset-upstream feat
_gship_tracks "sets no upstream when it skips the push" '⏭️ Push: origin/feat has HEAD' none
_gship_git branch -q --set-upstream-to=origin/main feat
_gship_add "feat: three"
_gship_tracks "has a branch whose upstream is a trunk branch track the branch it was pushed to" \
  '🚀 Push: to origin/feat, 1 ahead' refs/remotes/origin/feat
_gship_git branch -q --set-upstream-to=main feat
_gship_add "feat: four"
_gship_tracks "leaves a local upstream as it was" '🚀 Push: to origin/feat, 1 ahead' refs/heads/main
# The stand-in for gh knows only of feat, so this run stops before the checks
_gship_git push -q origin feat:feat-pr
_gship_git branch -q --set-upstream-to=origin/feat-pr feat
_gship_add "feat: five"
_gship_tracks "leaves an upstream on origin that is not a trunk branch as it was" \
  '🚀 Push: to origin/feat-pr, 1 ahead' refs/remotes/origin/feat-pr
expect "gship reports no new upstream for a branch that has one to push to" 0 \
  "$(print -r -- "$gship_out" | grep -c 'set up to track')"

# --- Failures ---------------------------------------------------------------
# Origin has a commit on feat that this clone never fetched, so git refuses to
# replace the branch there
_gship_fixture refused
_gship_git push -q origin feat
(
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
  set -e
  git clone -q -b feat "$gship_up" "$sandbox/refused/other"
  cd "$sandbox/refused/other"
  git config user.email o@o; git config user.name o
  print theirs > theirs; git add -A; git commit -qm "feat: theirs"
  git push -q origin feat
) >>"$setup_log" 2>&1 || _fixture_failed "gship refused"
_gship_git branch -q --set-upstream-to=origin/main feat
_gship_pull_request
gship_out="$(_gship_run 'gship -s --yes')"
expect "gship stops at a push that origin refuses" \
'🔏 Sign and fold: gresign: 1 unsigned commit after origin/main
⏭️ Bump: not a commitizen repo
🚀 Push: to origin/feat, 1 ahead and 1 behind, with --force-with-lease
🔴 gship: the push to origin/feat failed, so nothing was merged
status 1' "$(_gship_lines "$gship_out")"
expect "gship leaves the commit on origin that it never fetched, and merges nothing" \
  "feat: theirs 0" "$(git --git-dir="$gship_up" log -1 --format=%s feat) $(grep -c '^gh pr merge' "$gship_gh/log")"
expect "gship leaves the upstream as it was when the push is refused" refs/remotes/origin/main "$(_upstreams "$gship_w" feat)"

# gh fails for another reason than a branch without a pull request
_gship_fixture gh-error
print -r -- 'HTTP 401: Bad credentials (https://api.github.com/graphql)' > "$gship_gh/error"
gship_before="$(_gship_state)"
expect "gship fails with what gh said when it cannot read the pull request" \
  $'🔴 gship: could not read the pull request of this branch; gh says:\nHTTP 401: Bad credentials (https://api.github.com/graphql)\nstatus 1' \
  "$(_gship_run 'gship -s --yes')"
expect "gship changes nothing when it cannot read the pull request" "$gship_before" "$(_gship_state)"

# cz fails without saying whether there is an increment
_gship_fixture cz-error cz
print -r -- 'InvalidConfigurationError: version_scheme' > "$gship_cz/error"
gship_before="$(_gship_state)"
expect "gship fails with what cz said when cz bump --dry-run fails" \
  $'InvalidConfigurationError: version_scheme\n🔴 gship: cz bump --dry-run failed with status 4, so there is no telling whether to bump; nothing changed\nstatus 1' \
  "$(_gship_run 'gship -s --yes')"
expect "gship changes nothing when cz bump --dry-run fails" "$gship_before" "$(_gship_state)"

# Origin has the tag of the new version on a commit that the merge does not
# bring in, so git_tag_semver refuses to tag: the run does not end as shipped
_gship_fixture tag-taken cz
_gship_sign
_gship_git push -q origin feat
_gship_git checkout -q -b stray main
_gship_git commit -q --allow-empty -m "feat: stray"
_gship_git tag v1.1.0
_gship_git push -q origin v1.1.0
_gship_git checkout -q feat
_gship_git branch -q -D stray
_gship_git tag -d v1.1.0
: > "$gship_cz/increment"
_gship_pull_request
gship_out="$(_gship_run 'gship -m --yes')"
expect "gship does not report a branch as shipped when its version cannot be tagged, and names czt" \
'🔀 Merge: gh pr merge -d -m
🔴 gship: git_tag_semver --dry-run failed, so #7 is merged, but its version may not be tagged: run czt
status 1' "$(_gship_lines "$gship_out" | tail -n 3)"
expect "gship shows why git_tag_semver would not tag" 1 \
  "$(print -r -- "$gship_out" | grep -c '^🔴 git_tag_semver: origin has v1.1.0 on .* changing nothing$')"

# --- Help, and what a run leaves behind -------------------------------------
_gship_fixture help
_gship_pull_request
gship_before="$(_gship_state)"
: > "$gship_gh/log"
expect "gship --help after another argument shows its usage" \
  'Usage: gship (-m | -s | -r) [--dry-run] [--yes]' "${${(f)"$(_gship_run 'gship -s --yes --help')"}[1]}"
expect "gship -h shows its usage without a merge method" \
  'Usage: gship (-m | -s | -r) [--dry-run] [--yes]' "${${(f)"$(_gship_run 'gship -h')"}[1]}"
expect "gship --help reads nothing from gh or cz" '' "$(_gship_calls)"
expect "gship --help changes nothing" "$gship_before" "$(_gship_state)"
expect "gship --dry-run leaves no globals behind" '' "$(_gship_env _leak_diff 'gship -s --dry-run')"
expect "gship leaves no globals behind after a run" '' "$(_gship_env _leak_diff 'gship -s --yes')"
expect "gship ran to the merge for that" 1 "$(grep -c '^gh pr merge' "$gship_gh/log")"
_gship_bumped help-rebump
_gship_czbnt
_gship_add "docs: note" note
_gship_fixup HEAD note
_gship_push
expect "gship leaves no globals behind when it redoes the bump" '' "$(_gship_env _leak_diff 'gship -s --yes')"
expect "gship redid the bump for that" 1 "$(grep -c '^signed bump: ' "$gship_gh/signed")"
