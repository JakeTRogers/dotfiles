# repopull fetches the repositories under a directory and fast-forwards their
# default branches. Every check runs in a throwaway HOME of its own,
# $sandbox/<home>, whose repositories are clones of the bare $up as it was at
# its first commit, "one", so that each is two commits behind it. fd is a
# stand-in, and so is fzf, where a check opens the window.
local up="$sandbox/up.git" pull_bin="$sandbox/bin" fzf_log="$sandbox/fzf"
mkdir -p "$pull_bin" "$fzf_log"
_fd_stub "$pull_bin/fd"
# Marks rows as the options say, every one with load:select-all, unmarks those
# that match $FZF_UNMARK, and gives the marked ones to Enter, or cancels with
# $FZF_ESC. It runs $FZF_WHILE first, as what happens while the window is open,
# and logs the rows as it shows them and the preview of the first one.
cat > "$pull_bin/fzf-stub" <<'SH'
#!/bin/sh
rows=$(cat) marked=
for arg; do
  case $arg in
    --bind=load:select-all) marked=1 ;;
    --preview=*) preview=${arg#--preview=} ;;
  esac
done
printf '%s\n' "$rows" | cut -f 3- > "$FZF_LOG/rows"
field() { printf '%s\n' "$rows" | head -n 1 | cut -f "$1"; }
sh -c "$(printf '%s' "$preview" | sed "s|{1}|'$(field 1)'|g; s|{2}|'$(field 2)'|g")" > "$FZF_LOG/preview" 2>&1
eval "${FZF_WHILE:-:}"
[ -z "$FZF_ESC" ] && [ -n "$marked" ] || exit 130
printf '%s\n' "$rows" | grep -v -e "${FZF_UNMARK:-^$}"
SH
chmod +x "$pull_bin/fzf-stub"

_pull_seed() {  # _pull_seed <message> [<file>]: a commit on main, pushed to $up
  [[ -z $2 ]] || { print -r -- "$1" > "$sandbox/seed/$2"; _fixture_git -C "$sandbox/seed" add -- "$2" }
  _fixture_git -C "$sandbox/seed" commit -q --allow-empty -m "$1"
  _fixture_git -C "$sandbox/seed" push -q "$up" main
}
_fixture_git init -q --bare -b main "$up"
_fixture_git init -q -b main "$sandbox/seed"
_fixture_identity "$sandbox/seed"
_pull_seed one file
_fixture_git clone -q --bare "$up" "$sandbox/old.git"
_pull_seed two file
_pull_seed three added

_pull_clone() {  # _pull_clone <home>/<repository>...: clones that are two commits behind
  local dir
  for dir in "$@"; do
    dir="$sandbox/${dir%%/*}/gitrepos/${dir#*/}"
    _fixture_git clone -q "$sandbox/old.git" "$dir"
    _fixture_git -C "$dir" remote set-url origin "$up"
    _fixture_identity "$dir"
  done
}
_pull_run() {  # _pull_run <home> <directory> [<argument>...]: its output and its status, without the line that says it fetches
  TESTCWD="$2" HOME="$sandbox/$1" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null PATH="$pull_bin:$PATH" \
    ${pull_isolated:-_isolated} "$pull_before"'{ repopull "$@" } 2>&1; print -r -- "rc=$?"' "${@:3}" |
    sed $'s/\r$//; /^🔄 /d'
}
_pull_window() {  # _pull_window <home> <directory> [<argument>...]: as _pull_run, in a terminal with the stand-in fzf
  FZF_LOG="$fzf_log" NO_COLOR=1 pull_isolated=_isolated_terminal pull_before='fzf() { fzf-stub "$@" }; ' _pull_run "$@"
}
_pull_at() {  # _pull_at <home>/<repository> [<ref>...]: the commit at each ref, main by default
  local dir="$sandbox/${1%%/*}/gitrepos/${1#*/}" ref
  for ref in "${@:2}" ${${2-main}:#$2}; do
    print -rn -- "$(git -C "$dir" log -1 --format=%s "$ref" --) "
  done
}

# --- The range ---
_pull_clone range/go/{a,b/deep} range/k8s/c
local range="$sandbox/range/gitrepos"
expect "repopull covers the repositories under the current directory, at any depth, and only those" \
  $'🔵 a        main   2 commits\n🔵 b/deep   main   2 commits\n🔵 Dry run: nothing was moved.\nrc=0' \
  "$(_pull_run range "$range/go" --dry-run)"
expect "repopull contacts nothing outside the range" 'three three one ' \
  "$(_pull_at range/go/a origin/main; _pull_at range/go/b/deep origin/main; _pull_at range/k8s/c origin/main)"
expect "repopull covers the directory it is given" \
  $'🔵 c   main   2 commits\n🔵 Dry run: nothing was moved.\nrc=0' \
  "$(_pull_run range "$range/go" --dry-run ../k8s)"
expect "repopull --all covers everything under ~/gitrepos from anywhere" \
  $'🔵 go/a        main   2 commits\n🔵 go/b/deep   main   2 commits\n🔵 k8s/c       main   2 commits\n🔵 Dry run: nothing was moved.\nrc=0' \
  "$(_pull_run range "$sandbox" --all --dry-run)"
expect "repopull --dry-run moves nothing" 'one one one ' \
  "$(_pull_at range/go/a; _pull_at range/go/b/deep; _pull_at range/k8s/c)"

_pull_clone outside/work outside/other
mv "$sandbox/outside/gitrepos/other" "$sandbox/outside/plugin"
expect "repopull outside ~/gitrepos asks for a range" \
  $'🔴 repopull: ~ is not under ~/gitrepos: name a directory, such as . for this one, or use --all for ~/gitrepos\nrc=1' \
  "$(_pull_run outside "$sandbox/outside" --yes)"
expect "repopull outside ~/gitrepos contacts nothing" one \
  "$(git -C "$sandbox/outside/plugin" log -1 --format=%s origin/main)"
expect "repopull covers a directory outside ~/gitrepos that is named" \
  $'✅ ~/plugin   main   2 commits\nrc=0' "$(_pull_run outside "$sandbox/outside/plugin" .)"

_pull_clone inside/work inside/beside
mkdir "$sandbox/inside/gitrepos/work/docs"
_fixture_git -C "$sandbox/inside/gitrepos/work" worktree add -q -b topic "$sandbox/inside/gitrepos/linked"
# Without a terminal, as in every check that does not open the window
expect "repopull inside a repository moves that one alone, without the window" \
  $'✅ work   main   2 commits\nrc=0' "$(_pull_run inside "$sandbox/inside/gitrepos/work/docs")"
expect "repopull inside a linked worktree covers its repository" \
  $'✅ 1 repository already up to date\nrc=0' "$(_pull_run inside "$sandbox/inside/gitrepos/linked")"
expect "repopull inside a repository leaves the one beside it alone" 'one ' "$(_pull_at inside/beside origin/main)"

mkdir -p "$sandbox/bare-home/gitrepos/empty"
expect "repopull says when there is no repository in the range" \
  $'🔵 No git repositories under ~/gitrepos/empty\nrc=0' \
  "$(_pull_run bare-home "$sandbox/bare-home/gitrepos/empty" --yes)"
_fixture_git init -q -b main "$sandbox/bare-home"
expect "repopull does not take a home directory that is a repository for the one it is in" \
  $'🔵 No git repositories under ~/gitrepos/empty\nrc=0' \
  "$(_pull_run bare-home "$sandbox/bare-home/gitrepos/empty" --yes)"

# --- What moves ---
# On a topic branch that is behind its upstream, with a staged and an unstaged change
_pull_clone moves/busy
local busy="$sandbox/moves/gitrepos/busy"
_fixture_git -C "$sandbox/seed" push -q "$up" main:refs/heads/topic
_fixture_git -C "$busy" switch -q -c topic
_fixture_git -C "$busy" config branch.topic.remote origin
_fixture_git -C "$busy" config branch.topic.merge refs/heads/topic
_fixture_git -C "$busy" commit -q --allow-empty -m mine
_fixture_git -C "$busy" branch behind HEAD~1
_fixture_git -C "$busy" config branch.behind.remote origin
_fixture_git -C "$busy" config branch.behind.merge refs/heads/topic
print staged > "$busy/staged"
_fixture_git -C "$busy" add staged
print unstaged > "$busy/file"
local busy_before="$(git -C "$busy" status --porcelain)"
expect "repopull moves the default branch while another one is checked out with changes" \
  $'✅ busy   main   2 commits (on topic)\nrc=0' "$(_pull_run moves "$sandbox/moves/gitrepos" --yes)"
expect "repopull moves no branch but the default one, also when it is behind its upstream" \
  'three mine one ' "$(_pull_at moves/busy main topic behind)"
expect "repopull leaves the checked-out branch's index and files as they were" "$busy_before unstaged" \
  "$(git -C "$busy" status --porcelain) $(_logged "$busy/file")"

_pull_clone others/{merged,parked,tagged,tree}
local others="$sandbox/others/gitrepos"
_fixture_git -C "$others/merged" switch -q -c fix/done
_fixture_git -C "$others/parked" switch -q --detach
_fixture_git -C "$others/tagged" tag v1
_fixture_git -C "$others/tagged" switch -q --detach v1
_fixture_git -C "$others/tree" switch -q -c work
_fixture_git -C "$others/tree" worktree add -q "$sandbox/others/tree-main" main
expect "repopull says which other branch is checked out, and that it has nothing the default one lacks" \
  "✅ merged   main   2 commits (on fix/done, which has nothing main lacks)
✅ parked   main   2 commits (detached at $(git -C "$others/parked" rev-parse --short HEAD))
✅ tagged   main   2 commits (detached at v1)
✅ tree     main   2 commits (on work, which has nothing main lacks)
rc=0" "$(_pull_run others "$others" --yes)"
expect "repopull switches no branch" fix/done "$(git -C "$others/merged" branch --show-current)"
expect "repopull moves a default branch in the linked worktree that has it checked out, files included" \
  'three ' "$(_logged "$sandbox/others/tree-main/added") $(git -C "$sandbox/others/tree-main" status --porcelain)"

# --- What stays ---
_pull_clone stays/{changed,diverged,untracked}
local stays="$sandbox/stays/gitrepos"
print change > "$stays/changed/file"
_fixture_git -C "$stays/diverged" commit -q --allow-empty -m mine
touch "$stays/untracked/mine"
expect "repopull leaves a branch with changed tracked files or commits of its own, which is no failure" \
  $'✅ untracked   main   2 commits
⚠️ changed     main   2 behind, not moved: 1 changed file
⚠️ diverged    main   2 behind, not moved: 1 commit of its own\nrc=0' "$(_pull_run stays "$stays" --yes)"
expect "repopull moves neither of them" 'one mine ' "$(_pull_at stays/changed; _pull_at stays/diverged)"

_pull_clone quiet/{current,ahead,no-main,no-origin,renamed}
local quiet="$sandbox/quiet/gitrepos"
_fixture_git -C "$quiet/current" pull -q --ff-only
_fixture_git -C "$quiet/ahead" pull -q --ff-only
_fixture_git -C "$quiet/ahead" commit -q --allow-empty -m mine
_fixture_git -C "$quiet/no-main" switch -q -c only
_fixture_git -C "$quiet/no-main" branch -q -D main
_fixture_git -C "$quiet/no-origin" remote rename origin elsewhere
# As when origin renames its default branch and the fetch prunes the old name
_fixture_git -C "$quiet/renamed" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/master
expect "repopull counts the repositories with nothing to move, and says when origin's default branch is not known" \
  $'⚠️ renamed   origin/HEAD names no branch that origin has: run git remote set-head origin --auto
✅ 3 repositories already up to date, 1 without an origin\nrc=0' "$(_pull_run quiet "$quiet" --yes)"
expect "repopull does not create a default branch that has no local copy" only \
  "$(git -C "$quiet/no-main" for-each-ref --format='%(refname:short)' refs/heads)"

# --- What fails ---
_pull_clone fails/{blocked,fine,unreachable}
local fails="$sandbox/fails/gitrepos"
print mine > "$fails/blocked/added"
_fixture_git -C "$fails/unreachable" remote set-url origin "$sandbox/nowhere.git"
expect "repopull goes on after a repository that fails, and returns 1" \
  "✅ fine          main   2 commits
🔴 blocked       main   could not move: The following untracked working tree files would be overwritten by merge: added
🔴 unreachable   could not fetch: '$sandbox/nowhere.git' does not appear to be a git repository
rc=1" "$(_pull_run fails "$fails" --yes)"
expect "repopull moves the others and keeps an untracked file that is in the way" 'three one mine' \
  "$(_pull_at fails/fine; _pull_at fails/blocked)$(_logged "$fails/blocked/added")"

# A stand-in ssh, which fails after a warning, as a real one does that cannot ask
_pull_clone ssh/work
print -r -- '#!/bin/sh
echo "** WARNING: an old key exchange" >&2
case " $* " in *" BatchMode=yes "*) echo "ssh: Permission denied (publickey)." ;; *) echo "ssh: asked" ;; esac >&2
exit 255' > "$sandbox/ssh/ssh"
chmod +x "$sandbox/ssh/ssh"
_fixture_git -C "$sandbox/ssh/gitrepos/work" remote set-url origin git@host.invalid:work.git
_fixture_git -C "$sandbox/ssh/gitrepos/work" config core.sshCommand "$sandbox/ssh/ssh"
expect "repopull lets ssh ask nothing, and gives its error rather than a warning before it" \
  $'🔴 work   could not fetch: ssh: Permission denied (publickey).\nrc=1' "$(_pull_run ssh "$sandbox/ssh/gitrepos" --yes)"
expect "repopull says that a fetch took too long" $'🔴 work   could not fetch: timed out after 30 seconds\nrc=1' \
  "$(pull_before='timeout() { return 124 }; ' _pull_run ssh "$sandbox/ssh/gitrepos" --yes)"

# --- The window ---
_pull_clone window/{first,second,third}
local window="$sandbox/window/gitrepos"
_fixture_git -C "$window/second" switch -q -c fix
_fixture_git -C "$window/third" pull -q --ff-only
expect "repopull without a terminal names what works without one" \
  $'🔴 repopull: the window needs a terminal: use --yes to move every branch that can move, or --dry-run to list them\nrc=1' \
  "$(_pull_run window "$window")"
expect "repopull without a terminal fetches nothing" 'one ' "$(_pull_at window/first origin/main)"
expect "repopull left with Esc says so" \
  $'✅ 1 repository already up to date, 2 not chosen\n⏭️ Aborted.\nrc=1' "$(FZF_ESC=1 _pull_window window "$window")"
expect "repopull left with Esc moves nothing and keeps what it fetched" 'one one three ' \
  "$(_pull_at window/first; _pull_at window/second; _pull_at window/first origin/main)"
expect "repopull's window lists only what can move" \
  $'first    main   2 commits\nsecond   main   2 commits (on fix, which has nothing main lacks)' "$(_logged "$fzf_log/rows")"
expect "repopull's preview shows the commits that would come in" $'three\ntwo' \
  "$(sed 's/ (.*//; s/.* //' "$fzf_log/preview")"
expect "repopull moves the rows left marked, which all are at first" \
  $'✅ first   main   2 commits\n✅ 1 repository already up to date, 1 not chosen\nrc=0' \
  "$(FZF_UNMARK=second _pull_window window "$window")"
expect "repopull leaves an unmarked one where it was" 'three one ' "$(_pull_at window/first; _pull_at window/second)"

_pull_clone meanwhile/{edited,switched}
local meanwhile="$sandbox/meanwhile/gitrepos"
expect "repopull looks again before it moves a branch, as the window can be open for long" \
  $'✅ switched   main   2 commits (on new, which has nothing main lacks)
⚠️ edited     main   2 behind, not moved: 1 changed file\nrc=0' \
  "$(FZF_WHILE="echo change > '$meanwhile/edited/file'; git -C '$meanwhile/switched' switch -q -c new" \
     _pull_window meanwhile "$meanwhile")"
expect "repopull does not move the branch that was checked out meanwhile" 'three one ' "$(_pull_at meanwhile/switched main new)"

_pull_clone settled/work
_fixture_git -C "$sandbox/settled/gitrepos/work" pull -q --ff-only
rm -f "$fzf_log/rows"
expect "repopull opens no window when nothing can move" $'✅ 1 repository already up to date\nrc=0 nothing' \
  "$(_pull_window settled "$sandbox/settled/gitrepos") $(_logged "$fzf_log/rows")"

# --- The Checkout ---
# It runs from the Checkout's own functions, which its move replaces: "aa" is
# first by name. The commit times are too coarse to tell the order, so a hook
# that each merge runs writes it down.
_pull_clone checkout/{aa,zz}
local aa="$sandbox/checkout/gitrepos/aa" hook
mkdir -p "$aa/omz"
cp -r "$functions_dir" "$aa/omz/functions"
for hook in "$aa" "$sandbox/checkout/gitrepos/zz"; do
  mkdir -p "$hook/.git/hooks"
  print -r -- "#!/bin/sh
echo ${hook:t} >> '$sandbox/order'" > "$hook/.git/hooks/post-merge"
  chmod +x "$hook/.git/hooks/post-merge"
done
functions_dir="$aa/omz/functions" _pull_run checkout "$sandbox/checkout/gitrepos" --yes >/dev/null
expect "repopull moves the Checkout that it runs from last" $'zz\naa' "$(_logged "$sandbox/order")"

# --- Arguments ---
expect "repopull refuses an unknown option" \
  $'🔴 repopull: unknown option: --force\nRun \'repopull --help\' for usage.\nrc=1' "$(_pull_run range "$range" --force)"
expect "repopull refuses --all with a directory" \
  $'🔴 repopull: more than one range: name one directory, or --all\nRun \'repopull --help\' for usage.\nrc=1' \
  "$(_pull_run range "$range" --all go)"
expect "repopull refuses a directory that is not there" $'🔴 repopull: no such directory: gone\nrc=1' \
  "$(_pull_run range "$range" gone)"

# --- Without anything left behind ---
expect "repopull leaves no globals behind" '' \
  "$(TESTCWD="$range" HOME="$sandbox/range" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null PATH="$pull_bin:$PATH" \
     _leak_diff 'repopull --dry-run; repopull go --yes; repopull')"
