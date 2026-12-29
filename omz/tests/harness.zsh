#!/usr/bin/env zsh
# Runs one test file from this directory: zsh -f harness.zsh <test file>
#
# bin/zsh_function_test calls this once per test file, each in a process of its
# own, so the files share no state and can run side by side. It defines the
# helpers below, sources the test file, and exits with the number of failed
# checks (255 at most).
#
# Reaching the end of the test file is part of passing. zsh abandons a sourced
# file at some errors, such as a bad parameter flag, and goes on after `source`
# with the remaining checks never run, so a file that stops partway counts as
# one failed check. `source` returns the status of the last command it ran,
# which is how the harness tells: end a test file on a command that succeeds,
# as `expect` does whether its check passes or fails.
#
# A test file is named after the function it tests and checks behaviour through
# _isolated. Its `# covers:` line names any other files whose changes should run
# it, such as the completions it drives; the runner adds the function itself and
# every function and completion that the covered files name. Test the decisions
# a function makes, not the programs it calls: a check that would still pass
# with the function deleted, because it only observes what git, zsh or
# fzf-git.sh do on their own, does not belong here.

emulate -L zsh
setopt no_nomatch pipe_fail

local test_file="${1:?usage: harness.zsh <test file>}"
local repo="${0:A:h:h:h}"
local functions_dir="$repo/omz/functions"
# A check that wants no colour in a terminal sets it
unset NO_COLOR
# The width that help wraps to, the same anywhere. A zsh that a check starts can
# take the width of the terminal the tests run in over this one, as it finds that
# terminal even with every stream redirected, so isolated_zsh sets it again.
export COLUMNS=80

integer failures=0
fail() { print -r -- "  🔴 $*"; (( failures++ )) }
pass() { print -r -- "  ✅ $*" }
expect() {  # expect <label> <expected> <actual>
  if [[ "$2" == "$3" ]]; then
    pass "$1"
  else
    fail "$1"
    print -r -- "       expected: $2"
    print -r -- "       actual:   $3"
  fi
}

# Functions run from a scratch directory, never the Checkout: many reach for
# git. Cleaned up explicitly at the end rather than with an EXIT trap: zsh runs
# an EXIT trap when a *subshell* exits too, and every check runs in one.
local scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"; exit 130' INT TERM

# fzf draws on /dev/tty, not stdout, so no redirection keeps a real fzf off the
# terminal. Every snippet finds this one first instead: it cancels at once, as
# Esc would. A check that needs a pick stubs the picker function itself.
local no_fzf="$scratch/no-fzf"
mkdir -p "$no_fzf"
printf '#!/bin/sh\nexit 130\n' > "$no_fzf/fzf"
chmod +x "$no_fzf/fzf"
ln -s fzf "$no_fzf/fzf-tmux"

# Run a snippet in a pristine zsh with the functions autoloadable and the
# colour variables from variables.zsh stubbed empty, so output stays plain.
# Set TESTCWD to run somewhere other than the scratch directory, and COLUMNS for
# another width.
#
# stdin comes from /dev/null: the filter functions (_cheat_render, _cheat_fzf)
# read their input from stdin, so invoking them with an inherited terminal makes
# them block forever rather than fail.
local isolated_zsh='
    [[ -z $1 ]] || COLUMNS=$1
    fdir=$2; snippet=$3; shift 3
    fpath=($fdir $fpath)
    for v in fgBlack fgRed fgGreen fgYellow fgBlue fgMagenta fgCyan fgWhite \
             fgPurple fgPink fgOrange fgDkGrey fgGrey fgLtGrey \
             bgRed bgGreen bgYellow bgBlue \
             txBold txHalf txUnderline txReverse txStandout txReset; do
      typeset -g $v=""
    done
    typeset -g _FP_CONTAINER_FORMAT=$'"'"'{{.ID}}\t{{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'"'"'
    typeset -g _FP_IMAGE_FORMAT=$'"'"'{{.ID}}\t{{.Repository}}:{{.Tag}}\t{{.CreatedSince}}\t{{.Size}}'"'"'
    local fn
    for fn in $(ls -- "$fdir"); do autoload -Uz -- "$fn"; done
    eval "$snippet"
  '
_isolated() {
  local snippet="$1"; shift
  ( cd -- "${TESTCWD:-$scratch}" || return 1
  PATH="$no_fzf:$PATH" zsh -f -c "$isolated_zsh" zsh "$COLUMNS" "$functions_dir" "$snippet" "$@" < /dev/null )
}

# Run a snippet as _isolated does, but on a pseudo-terminal of its own, which
# stdout and stderr both go to. Nothing is typed there, unless TERMINAL_KEYS
# names a file, such as a fifo, to type what it holds.
_isolated_terminal() {
  local snippet="$1"; shift
  local -a run=(zsh -f -c "$isolated_zsh" zsh "$COLUMNS" "$functions_dir" "$snippet" "$@")
  ( cd -- "${TESTCWD:-$scratch}" || return 1
  PATH="$no_fzf:$PATH" TERM=xterm-256color SHELL=/bin/sh \
    script -qec "${(j: :)${(@qq)run}}" /dev/null < "${TERMINAL_KEYS:-/dev/null}" )
}

# A start for a snippet: the colour variables as an interactive shell exports
# them, for a check of where a function prints colour. _isolated leaves them
# empty.
local with_colours='
  fgRed=$'"'\e[31m'"' fgGreen=$'"'\e[32m'"' fgYellow=$'"'\e[33m'"' fgBlue=$'"'\e[34m'"'
  fgCyan=$'"'\e[36m'"' txBold=$'"'\e[1m'"' txHalf=$'"'\e[2m'"' txReset=$'"'\e[0m'"'
  '

# Name each style in what a check compares, as in "<red>text<reset>", and show
# any other escape character as ^[, so that plain text in an expected value
# means no escape sequence. It also drops the carriage returns of a terminal.
_name_styles() {
  sed $'s/\r$//
    s/\e\\[31m/<red>/g; s/\e\\[32m/<green>/g; s/\e\\[33m/<yellow>/g; s/\e\\[34m/<blue>/g
    s/\e\\[36m/<cyan>/g; s/\e\\[1m/<bold>/g; s/\e\\[2m/<dim>/g; s/\e\\[0m/<reset>/g; s/\e/^[/g'
}

# Run a call as _isolated does and print its stdout, then "stderr: " and its
# stderr, then "rc=" and its status, so a refused call shows that it left stdout
# empty.
_isolated_streams() {  # _isolated_streams <call> [arg]...
  local err="$scratch/stderr"
  _isolated "$1"'; print -r -- "rc=$?" >&2' "${@:2}" 2>"$err"
  print -r -- "stderr: $(<"$err")"
}

_isolated_rc() {  # _isolated_rc <call> [arg]...: its status alone, as rc=N
  _isolated "{ $1 } >/dev/null 2>&1"'; print -r -- "rc=$?"' "${@:2}"
}

_logged() {  # _logged <file>: what a stand-in logged there, or "nothing"
  [[ -e $1 ]] && cat -- "$1" || print nothing
}

_failing_stub() {  # _failing_stub <path>: put a program there that only fails
  print -r -- '#!/bin/sh
echo "stub: ${0##*/} failed" >&2
exit 1' > "$1"
  chmod +x "$1"
}
_delta_stub() {  # _delta_stub <path>: put a delta there, which marks each line it is given
  print -r -- '#!/bin/sh
sed "s/^/delta: /"' > "$1"
  chmod +x "$1"
}
_fd_stub() {  # _fd_stub <path>: put an fd there, which the Lint workflow's runner lacks
  print -r -- '#!/bin/sh
# fd <option>... --glob <name> <directory>: the files of each --type in the
# options, one per line, with a slash after a directory
types=
while [ $# -gt 2 ]; do
  [ "$1" = --type ] && types=$types${types:+,}$2
  shift
done
exec find "$2" -name "$1" -type "$types" \( -type d -printf "%p/\n" -o -print \)' > "$1"
  chmod +x "$1"
}

# --- AI programs -------------------------------------------------------------
# No check asks the real claude or copilot. A check that reaches either runs
# with a PATH of directories it made, which hold a stand-in for each program
# it wants installed and no other claude or copilot.

# _ai_stub <path>...: put a stand-in claude or copilot at each path. It writes
# its name and its arguments, one per line, to $AI_LOG, then prints $AI_ANSWER
# and returns $AI_RC.
_ai_stub() {
  local stub
  for stub in "$@"; do
    print -r -- '#!/bin/sh
printf "%s\n" "${0##*/}" "$@" > "$AI_LOG"
[ -z "${AI_ANSWER-}" ] || printf "%s\n" "$AI_ANSWER"
exit "${AI_RC:-0}"' > "$stub"
    chmod +x "$stub"
  done
}
_ai_asked() {  # _ai_asked <log>: the program that was asked, and the model it was asked for
  print -r -- "$(head -n 1 -- "$1" 2>/dev/null) $(grep -x -A 1 -e --model -- "$1" 2>/dev/null | tail -n 1)"
}
# The model that ccm asks copilot for, which wtf and CTRL-X CTRL-A ask it for
# too. It is read from what ccm runs, not from its source: ccm, in a repo with
# a change, asks a stand-in copilot.
_ccm_model() {
  local dir="$sandbox/ccm-model" tool
  mkdir -p "$dir/bin"
  for tool in zsh ls git env; do
    ln -s "${commands[$tool]}" "$dir/bin/"
  done
  _ai_stub "$dir/bin/copilot"
  _root_repo "$dir/repo" 1
  print change > "$dir/repo/change"
  AI_LOG="$dir/log" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null PATH="$dir/bin" \
    TESTCWD="$dir/repo" _isolated 'ccm' >/dev/null 2>&1
  grep -x -A 1 -e --model -- "$dir/log" 2>/dev/null | tail -n 1
}

# --- GitHub pickers ----------------------------------------------------------
# No check asks GitHub. gh and fzf are stand-ins, which a check puts in a
# directory of its own.

# _gh_stub <path>: put a stand-in gh there. It writes each call to $GH_LOG, as
# "gh <arguments>" without --json and --jq and what they are given, after
# "GH_HOST=<host> " when a Git host is set and before " in <directory>" for a
# checkout. With $GH_FAILS it then runs that, as a gh that fails would. It
# answers a list from the JSON that GitHub would give, through the --jq of the
# call, so that jq runs the expression a picker wrote:
#   pr list, issue list  $GH_DATA/pr-list.json and $GH_DATA/issue-list.json
#   search prs           $GH_DATA/search-<host>.json, or as a Git host that does
#                        not answer when there is no such file
#   auth status          $GH_HOSTS, or else one account, on github.com
# A checkout returns $GH_CHECKOUT_RC, and a view, a diff or the checks print
# what was asked for, as "<pr view 7>".
_gh_stub() {
  print -r -- '#!/bin/sh
logged=gh expr= prev= target=
for arg; do
  case $prev in
    --jq) expr=$arg prev=; continue ;;
    --json) prev=; continue ;;
  esac
  case $arg in --jq|--json) prev=$arg; continue ;; esac
  logged="$logged $arg" target=$arg
done
[ -z "${GH_HOST-}" ] || logged="GH_HOST=$GH_HOST $logged"
[ "$1 $2" != "pr checkout" ] || logged="$logged in $PWD"
echo "$logged" >> "$GH_LOG"
[ -z "${GH_FAILS-}" ] || eval "$GH_FAILS"
one_account="{\"hosts\":{\"github.com\":[{\"state\":\"success\",\"active\":true,\"host\":\"github.com\",\"login\":\"me\"}]}}"
case "$1 $2" in
  "auth status") printf "%s" "${GH_HOSTS:-$one_account}" | jq -r "$expr" ;;
  "pr list"|"issue list") jq -r "$expr" "$GH_DATA/$1-list.json" ;;
  "search prs")
    host=${GH_HOST:-github.com}
    [ -e "$GH_DATA/search-$host.json" ] || { echo "error connecting to $host" >&2; exit 1; }
    jq -r "$expr" "$GH_DATA/search-$host.json" ;;
  "pr checkout") echo "checked out $target"; exit "${GH_CHECKOUT_RC:-0}" ;;
  "pr view"|"pr checks"|"pr diff"|"issue view") echo "<$1 $2 $target>" ;;
  *) echo "unexpected gh $*" >&2; exit 1 ;;
esac' > "$1"
  chmod +x "$1"
}

# _fzf_stub <path>: put a stand-in fzf there, which a snippet calls from a
# function named fzf, since _isolated puts one that cancels first on PATH. It
# takes the first row whose text holds $FZF_PICK, and cancels, as Esc would,
# without one. It then presses $FZF_KEY, Enter by default: for a key bound to
# become, it runs the command with the row filled in and prints what that
# prints, and Enter without a binding prints the row. In the directory $FZF_LOG
# it writes its options, one per line, the rows as it shows them, which is from
# the field that --with-nth names, the prompt, the footer and what the preview
# shows of the row. As fzf does, it refuses a binding for something that is no
# key.
_fzf_stub() {
  {
    print -r -- "#!${commands[zsh]} -f"
    print -r -- '
() {
emulate -L zsh
local -a rows shown binds
local arg row key=${FZF_KEY:-enter} bind asks footer preview
integer i nth=1
rows=("${(@f)$(</dev/stdin)}")
rows=("${(@)rows:#}")
for (( i = 1; i <= $#; i++ )); do
  arg=${@[i]}
  case $arg in
    --bind) binds+=("${@[++i]}") ;;
    --bind=*) binds+=("${arg#--bind=}") ;;
    --prompt=*) asks=${arg#*=} ;;
    --footer=*) footer=${arg#*=} ;;
    --preview=*) preview=${arg#*=} ;;
    --with-nth=*) nth=${arg#*=} ;;
  esac
done
for bind in "${binds[@]}"; do
  [[ ${bind%%:*} == (enter|ctrl-[a-z/]|alt-[a-z]) ]] || { print -ru2 -- "unsupported key: ${bind%%:*}"; exit 2 }
done
print -rl -- "$@" > "$FZF_LOG/options"
shown=("${rows[@]}")
repeat $(( nth - 1 )) shown=("${(@)shown#*$'"'\t'"'}")
print -rl -- "${shown[@]}" > "$FZF_LOG/rows"
print -r -- "$asks" > "$FZF_LOG/prompt"
print -r -- "$footer" > "$FZF_LOG/footer"
[[ -n ${FZF_PICK-} ]] || exit 130
row=${rows[${shown[(i)*${(b)FZF_PICK}*]}]}
[[ -n $row ]] || exit 1
if [[ -n $preview ]]; then
  FZF_PROMPT=$asks FZF_PREVIEW_COLUMNS=100 sh -c "${preview//\{1\}/${(qq)${row%%$'"'\t'"'*}}}" > "$FZF_LOG/preview" 2>&1
fi
bind=${${(M)binds:#${key}:become:*}#${key}:become:}
if [[ -n $bind ]]; then
  FZF_PROMPT=$asks sh -c "${bind//\{\}/${(qq)row}}"
elif [[ $key == enter ]]; then
  print -r -- "$row"
else
  exit 130
fi
} "$@"'
  } > "$1"
  chmod +x "$1"
}

# --- An interactive zsh on the real zshrc ------------------------------------

# _prompt_home <dir> [line]...: make <dir> its home. ~/.zshrc is the real
# zshrc, and oh-my-zsh is a stub that puts the functions on fpath, as the real
# one does, writes the names of the shell's parameters to $PROMPT_READY when the
# line editor is ready for keys, and runs the lines given.
_prompt_home() {
  mkdir -p "$1/.oh-my-zsh"
  ln -s "$repo/omz/zshrc" "$1/.zshrc"
  print -rl -- 'fpath=("$ZSH_CUSTOM/functions" $fpath)' \
    'zle-line-init() { print -rl -- ${(ok)parameters} > "$PROMPT_READY" }' \
    'zle -N zle-line-init' "${@:2}" > "$1/.oh-my-zsh/oh-my-zsh.sh"
}
# _prompt_zsh <home> <PATH> [NAME=value]...: start it in that home, with that
# PATH, those variables and none that the tests run with. It reads its keys
# from stdin and prints what it draws.
_prompt_zsh() {
  ( cd -- "$scratch" &&
    env -i HOME="$1" USER=test TERM=xterm-256color PATH="$2" ZSH_CUSTOM="$repo/omz" "${@:3}" \
      "${commands[timeout]}" 60 "${commands[script]}" -qec "${commands[zsh]} -d -i" /dev/null ) 2>&1
}
_wait_for() {  # _wait_for <file>: wait until it is there, 10 seconds at most
  local i
  for i in {1..200}; do
    [[ -e $1 ]] && return 0
    sleep 0.05
  done
  return 1
}

# The globals a snippet leaves behind, one per line. Autoloaded functions run
# in the caller's scope, so a name they forget to declare local outlives them.
# Ignored: names the shell itself updates on any command, funcstack and
# commands, which the zsh/parameter module defines the first time a function
# reads them, and _isolated's own.
local ignore_re='^(__before|__after|fdir|snippet|fn|v|h|p|RANDOM|SECONDS|LINENO|EPOCHSECONDS|EPOCHREALTIME|HISTCMD|OLDPWD|COLUMNS|LINES|status|pipestatus|_|\?|argv|ZSH_SUBSHELL|TTYIDLE|zle_bracketed_paste|funcstack|commands)$'
_leak_diff() {  # $1 = snippet
  _isolated '
    __before=$(typeset +g | sort)
    { '"$1"' } >/dev/null 2>&1
    __after=$(typeset +g | sort)
    comm -13 <(print -r -- "$__before") <(print -r -- "$__after") |
      sed "s/=.*//; s/'"'"'//g" | awk "{print \$NF}" | sort -u
  ' 2>/dev/null | grep -vE "$ignore_re"
}

# --- Git fixtures ------------------------------------------------------------
# Every fixture repo is built with the ambient global and system config
# bypassed, so commit signing and hooks cannot get in the way. That also leaves
# init.defaultBranch unset: name every branch explicitly. Setup output goes to
# $setup_log, which a test file creates along with $sandbox.

_fixture_git() {  # git as in a fixture's setup: no ambient config, output to its log
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git "$@" >>"$setup_log" 2>&1
}
_upstreams() {  # _upstreams <repo> <branch>...: the upstream of each branch, or "none", space separated
  local b
  for b in "${@:2}"; do
    print -r -- "${$(git -C "$1" for-each-ref --format='%(upstream)' "refs/heads/$b"):-none}"
  done | paste -sd ' '
}
_fixture_identity() {  # _fixture_identity <repo>: commit there as t, unsigned
  _fixture_git -C "$1" config user.email t@t
  _fixture_git -C "$1" config user.name t
  _fixture_git -C "$1" config commit.gpgsign false
}
_fixture_failed() {  # _fixture_failed <name>: report a setup that failed, with its log
  fail "$1 fixture setup failed"
  sed 's/^/       /' "$setup_log"
}

# $1/w on feat (C3), branched from main (C1 C2) on the bare $1/up.git, whose
# HEAD names main. The local main is left behind at C1, so only origin/main is
# the real Branch base.
_fixture_feature_branch() {  # _fixture_feature_branch <dir>
  (
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
    set -e
    git init -q --bare -b main "$1/up.git"
    git clone -q "$1/up.git" "$1/w"
    cd "$1/w" || exit 1
    git config user.email t@t; git config user.name t; git config commit.gpgsign false
    git checkout -q -b main
    print 1 > f; git add -A; git commit -qm C1
    print 2 >> f; git add -A; git commit -qm C2
    git push -q -u origin main
    git remote set-head origin main
    git checkout -qb feat
    print 3 >> f; git add -A; git commit -qm C3
    git branch -f main HEAD~2
  ) >>"$setup_log" 2>&1 || _fixture_failed "feature branch"
}

# $1/w on main with no remote and no tag: "feat: add a" (a.txt), "feat: add b"
# (b.txt) and "feat: extend a", which changes a.txt's last line. The tree is
# left dirty: a.txt changes a line from the first commit and one from the last,
# b.txt one from the second, and new.txt is untracked.
_fixture_default_branch() {  # _fixture_default_branch <dir>
  (
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
    set -e
    git init -q -b main "$1/w"
    cd "$1/w" || exit 1
    git config user.email t@t; git config user.name t; git config commit.gpgsign false
    printf 'a1\na2\na3\n' > a.txt; git add -A; git commit -qm "feat: add a"
    printf 'b1\nb2\n' > b.txt;     git add -A; git commit -qm "feat: add b"
    printf 'a1\na2\nA3\n' > a.txt; git add -A; git commit -qm "feat: extend a"
    printf 'X1\na2\nX3\n' > a.txt
    printf 'b1\nB2\n' > b.txt
    print new > new.txt
  ) >>"$setup_log" 2>&1 || _fixture_failed "default branch"
}

_root_repo() {  # _root_repo <dir> <n>: a fresh main of commits R1..Rn, each adding a file
  local dir="$1" n
  _fixture_git init -q -b main "$dir"
  _fixture_identity "$dir"
  for n in {1..$2}; do
    print -r -- "$n" > "$dir/f$n"
    _fixture_git -C "$dir" add -- "f$n"
    _fixture_git -C "$dir" commit -qm "R$n"
  done
}

# --- run ---------------------------------------------------------------------
# Each test file builds its fixtures under $sandbox, logging their setup to
# $setup_log; both go with the scratch directory.
local sandbox="$scratch/sandbox" setup_log="$scratch/setup.log"
mkdir -p "$sandbox"
: > "$setup_log"

print -r -- "── ${test_file:t:r} ──"
local reached_end=0
source "$test_file" && reached_end=1
rm -rf -- "$scratch"
if (( ! reached_end )); then
  print -r -- "  🔴 ${test_file:t} stopped before its end, or its last command failed"
  (( failures++ ))
fi
exit $(( failures > 255 ? 255 : failures ))
