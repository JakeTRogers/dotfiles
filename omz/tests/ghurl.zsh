# covers: omz/functions/_cheat_data
#
# ghurl lists the repositories under ~/gitrepos that have a link, and gives the
# link of the one picked. The remotes are in throwaway repositories and nothing
# asks the network: fd and ssh are stand-ins, and ssh fails unless it is asked
# for a host's settings with -G. clipcopy and open_command, which Oh My Zsh
# defines, are stand-ins that log what they are given.
#
# fzf is a stand-in that takes the row whose path is $pick, or the first row
# without one, and then presses each of $keys as fzf would: for a key bound
# to transform, it runs the command with the prompt in FZF_PROMPT and takes the
# new prompt from the actions printed, and for one bound to become, it runs the
# command with the row filled in and prints what that prints. It logs the rows
# as fzf shows them and the footer and, when the last key is pressed, the prompt
# and what the preview shows of the row. As fzf does, it refuses a binding for
# something that is no key.
local gh_home="$sandbox/home" gh_bin="$sandbox/bin" gh_log="$sandbox/log"
local gh_repos="$gh_home/gitrepos"
mkdir -p "$gh_bin" "$gh_log" "$gh_repos"
_fd_stub "$gh_bin/fd"
print -r -- '#!/bin/sh
# ssh -G <host>: the settings of a host, of which ghurl reads the hostname
echo "ssh $*" >> "$GHURL_LOG/ssh"
[ "$1" = -G ] || exit 255
case $2 in
  work) echo "hostname github.com" ;;
  *) echo "hostname $2" ;;
esac' > "$gh_bin/ssh"
chmod +x "$gh_bin/ssh"

_ghurl_repo() {  # _ghurl_repo <name> [<remote> <url>]...: a repository with those remotes
  local dir="$gh_repos/$1" remote url
  _fixture_git init -q -b main "$dir"
  for remote url in "${@:2}"; do
    _fixture_git -C "$dir" remote add "$remote" "$url"
  done
}
_ghurl_repo widget origin git@github.com:acme/widget.git

local gh_fzf='
  fzf() {
    local -a rows=("${(@f)$(cat)}") shown
    local prompt="${${(M)@:#--prompt=*}#--prompt=}" row key bind out
    integer i
    rows=("${(@)rows:#}")
    for (( i = 1; i < $#; i++ )); do
      [[ ${@[i]} == --bind ]] || continue
      key=${@[i+1]%%:*}
      [[ $key == (enter|ctrl-o|alt-[a-z]) ]] || { print -r -- "unsupported key: $key" >&2; return 2 }
    done
    shown=("${(@)rows##*$'"'\t'"'}")
    print -rl -- "${shown[@]}" > "$GHURL_LOG/rows"
    row=${rows[1]}
    [[ -z $pick ]] || row=${rows[${shown[(i)$pick *]}]}
    [[ -n $row ]] || return 130
    for key in ${=keys}; do
      bind=${${(M)@:#${key}:transform:*}#${key}:transform:}
      if [[ -n $bind ]]; then
        out=$(FZF_PROMPT=$prompt sh -c "$bind")
        [[ $out != *"change-prompt("* ]] || prompt=${${out#*change-prompt\(}%%\)*}
        continue
      fi
      bind=${${(M)@:#${key}:become:*}#${key}:become:}
      [[ -n $bind ]] || return 130
      print -r -- "$prompt" > "$GHURL_LOG/prompt"
      print -r -- "${${(M)@:#--footer=*}#--footer=}" > "$GHURL_LOG/footer"
      out=${${(M)@:#--preview=*}#--preview=}
      out=${${out//\{1\}/${(qq)${(ps:\t:)row}[1]}}//\{2\}/${(qq)${(ps:\t:)row}[2]}}
      FZF_PROMPT=$prompt sh -c "$out" > "$GHURL_LOG/preview" 2>&1
      FZF_PROMPT=$prompt sh -c "${bind//\{\}/${(qq)row}}"
      return
    done
    return 130
  }
  clipcopy() { cat > "$GHURL_LOG/copied" }
  open_command() { print -r -- "$1" > "$GHURL_LOG/opened" }
  # As Oh My Zsh has them where it finds no clipboard program and no browser
  if [[ $GHURL_MACHINE == bare ]]; then
    clipcopy() { print "clipcopy: Platform not supported or xclip/xsel not installed" >&2; return 1 }
    open_command() { print "Platform not supported"; return 1 }
  elif [[ $GHURL_MACHINE == other-shell ]]; then
    unfunction clipcopy open_command
  fi'

# _ghurl_run <pick> <key>...: ghurl's output and status. Its stderr is part of
# the output, unless GHURL_STDERR names a file for it. GHURL_ARGS holds
# arguments for ghurl, and GHURL_HOME another home directory.
_ghurl_run() {
  rm -f -- "$gh_log"/*(N)
  HOME="${GHURL_HOME:-$gh_home}" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null PATH="$gh_bin:$PATH" \
    GHURL_LOG="$gh_log" _isolated "$gh_fzf"'
      pick="$1" keys="${*:2}"
      if [[ -n $GHURL_STDERR ]]; then ghurl ${=GHURL_ARGS} 2> "$GHURL_STDERR"; else ghurl ${=GHURL_ARGS} 2>&1; fi
      print -r -- "rc=$?"' "$@"
}

expect "ghurl prints the https link of an SSH remote" $'https://github.com/acme/widget\nrc=0' \
  "$(_ghurl_run widget enter)"
expect "Enter copies the link, without a newline, and opens nothing" $'https://github.com/acme/widget|\nnothing' \
  "$(print -r -- "$(_logged "$gh_log/copied")|"; _logged "$gh_log/opened")"

_ghurl_repo widget-https origin https://github.com/acme/widget
expect "ghurl gives an https remote of the same repository the same link" $'https://github.com/acme/widget\nrc=0' \
  "$(_ghurl_run widget-https enter)"
_ghurl_repo elsewhere origin git@gitlab.example.com:group/sub/proj.git
expect "ghurl links to the Git host of the remote, with the whole path of the repository there" \
  $'https://gitlab.example.com/group/sub/proj\nrc=0' "$(_ghurl_run elsewhere enter)"
_ghurl_repo aliased origin git@work:acme/secret.git
expect "ghurl links to the Git host that ssh -G gives for an SSH host alias" $'https://github.com/acme/secret\nrc=0' \
  "$(_ghurl_run aliased enter)"

# What fzf lists: a repository needs a remote that names a Git host, and its
# linked worktrees share its row
_ghurl_repo local-only
_ghurl_repo from-disk origin "$sandbox/up.git"
_fixture_identity "$gh_repos/widget"
_fixture_git -C "$gh_repos/widget" commit -q --allow-empty -m 'feat: first'
_fixture_git -C "$gh_repos/widget" worktree add -q -b topic "$gh_repos/a-linked" main
_ghurl_repo nested/fork upstream https://user:secret@github.com:8443/acme/fork.git/ origin "$sandbox/up.git"
_ghurl_repo both mine https://example.org/me/both origin ssh://git@ssh.github.com:443/them/both.git
_ghurl_repo mirror origin git://git.example.org/pub/mirror.git
local gh_rows='aliased       acme/secret
both          them/both
elsewhere     group/sub/proj
mirror        pub/mirror
nested/fork   acme/fork
widget        acme/widget
widget-https  acme/widget'
_ghurl_run '' enter > /dev/null
expect "ghurl lists each repository with a link once, by its path and its name on the Git host" "$gh_rows" "$(_logged "$gh_log/rows")"
# The address is for ssh on the https port, at the host that GitHub has for it
expect "ghurl takes the link from origin, though another remote comes first, and links to github.com" \
  $'https://github.com/them/both\nrc=0' "$(_ghurl_run both enter)"
expect "ghurl takes the first remote that names a Git host, without the name and password in its address" \
  $'https://github.com:8443/acme/fork\nrc=0' "$(_ghurl_run nested/fork enter)"
expect "ghurl links to the Git host of a git:// remote" $'https://git.example.org/pub/mirror\nrc=0' "$(_ghurl_run mirror enter)"

# The repository that ghurl is run in comes first, where fzf starts, so that
# Enter alone gives its link
mkdir -p "$gh_repos/elsewhere/src/deep"
expect "ghurl run inside a repository lists it first, and Enter alone gives its link" \
  $'https://gitlab.example.com/group/sub/proj\nrc=0\nelsewhere     group/sub/proj\naliased       acme/secret' \
  "$(TESTCWD="$gh_repos/elsewhere/src/deep" _ghurl_run '' enter; _logged "$gh_log/rows" | head -n 2)"
expect "ghurl run inside a linked worktree lists its repository first" \
  $'https://github.com/acme/widget\nrc=0\nwidget        acme/widget\naliased       acme/secret' \
  "$(TESTCWD="$gh_repos/a-linked" _ghurl_run '' enter; _logged "$gh_log/rows" | head -n 2)"
expect "ghurl run inside a repository lists the same rows" "$gh_rows" "$(_logged "$gh_log/rows" | LC_ALL=C sort)"
# A shell started from a git hook or editor inherits git's GIT_DIR
expect "ghurl lists the repositories under ~/gitrepos, not an inherited GIT_DIR" \
  $'https://github.com/acme/secret\nrc=0\n'"$gh_rows" "$(GIT_DIR="$gh_repos/elsewhere/.git" _ghurl_run '' enter; _logged "$gh_log/rows")"

# The page keys change the prompt, which names the page that the link is for
_ghurl_page() {  # _ghurl_page <key>...: the prompt after those keys, then what Enter gives
  local out="$(_ghurl_run widget "$@" enter)"
  print -r -- "[$(_logged "$gh_log/prompt")] $out"
}
expect "ghurl starts on the repository page" $'[repo> ] https://github.com/acme/widget\nrc=0' "$(_ghurl_page)"
expect "ALT-P switches to the pull requests page" $'[pulls> ] https://github.com/acme/widget/pulls\nrc=0' \
  "$(_ghurl_page alt-p)"
expect "ALT-I switches to the issues page" $'[issues> ] https://github.com/acme/widget/issues\nrc=0' \
  "$(_ghurl_page alt-i)"
expect "ALT-A switches to the Actions page" $'[actions> ] https://github.com/acme/widget/actions\nrc=0' \
  "$(_ghurl_page alt-a)"
expect "ALT-P again goes back to the repository page" $'[repo> ] https://github.com/acme/widget\nrc=0' \
  "$(_ghurl_page alt-p alt-p)"
expect "ALT-I again goes back to the repository page" $'[repo> ] https://github.com/acme/widget\nrc=0' \
  "$(_ghurl_page alt-i alt-i)"
expect "ALT-A again goes back to the repository page" $'[repo> ] https://github.com/acme/widget\nrc=0' \
  "$(_ghurl_page alt-a alt-a)"
expect "another page key switches from one page to the other" $'[issues> ] https://github.com/acme/widget/issues\nrc=0' \
  "$(_ghurl_page alt-p alt-i)"
expect "a page key finishes nothing" $'rc=1\nnothing' "$(_ghurl_run widget alt-p; _logged "$gh_log/copied")"

expect "CTRL-O prints the link too" $'https://github.com/acme/widget/issues\nrc=0' "$(_ghurl_run widget alt-i ctrl-o)"
expect "CTRL-O copies the link and opens it" $'https://github.com/acme/widget/issues|\nhttps://github.com/acme/widget/issues' \
  "$(print -r -- "$(_logged "$gh_log/copied")|"; _logged "$gh_log/opened")"
local gh_bare='⏭️ ghurl: not copied, no clipboard program was found
https://github.com/acme/widget'
expect "Enter without a clipboard program still prints the link and returns 0" "$gh_bare"$'\nrc=0' \
  "$(GHURL_MACHINE=bare _ghurl_run widget enter)"
expect "CTRL-O without a clipboard program or a browser still prints the link and returns 0" \
  "$gh_bare"$'\nPlatform not supported\n⏭️ ghurl: not opened, no browser could be started\nrc=0' \
  "$(GHURL_MACHINE=bare _ghurl_run widget ctrl-o)"
expect "CTRL-O in a shell without Oh My Zsh's clipcopy and open_command does the same" \
  "$gh_bare"$'\n⏭️ ghurl: not opened, no browser could be started\nrc=0' \
  "$(GHURL_MACHINE=other-shell _ghurl_run widget ctrl-o)"
expect "ghurl prints only the link on stdout, for a command that reads it" $'https://github.com/acme/widget\nrc=0' \
  "$(GHURL_MACHINE=bare GHURL_STDERR=/dev/null _ghurl_run widget ctrl-o)"
expect "ghurl prints nothing and returns 1 when the picker is cancelled" $'rc=1\nnothing nothing' \
  "$(_ghurl_run widget esc; print -r -- "$(_logged "$gh_log/copied") $(_logged "$gh_log/opened")")"

# The preview runs in a shell that fzf starts, with none of this one's functions
_ghurl_plain() {  # _ghurl_plain: a preview without its colors, and its commits without their ids and dates
  sed -E 's/\x1b\[[0-9;]*m//g; s/^[0-9a-f]{7,} .* ago /<commit> /'
}
local gh_cdr_preview="$(HOME="$gh_home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
  _isolated '_repo_preview "$1"' "$gh_repos/widget" | _ghurl_plain)"
_ghurl_run widget enter > /dev/null
expect "ghurl's preview shows the link, then what cdr's shows" $'https://github.com/acme/widget\n'"$gh_cdr_preview" \
  "$(_logged "$gh_log/preview" | _ghurl_plain)"
# Against a literal too: an empty preview of cdr's would let the link alone pass
expect "ghurl's preview names the repository and its commit below the link" \
  $'https://github.com/acme/widget\nwidget   main\n<commit> feat: first (HEAD -> main, topic)' \
  "$(_logged "$gh_log/preview" | _ghurl_plain | grep -e '^https:' -e '^widget' -e '^<commit>')"
_ghurl_run widget alt-a enter > /dev/null
expect "ghurl's preview shows the link of the page that the prompt names" 'https://github.com/acme/widget/actions' \
  "$(_logged "$gh_log/preview" | head -n 1)"
expect "ghurl's footer lists the keys" $'ALT-P (pulls) ╱ ALT-I (issues) ╱ ALT-A (actions)\nENTER (copy link) ╱ CTRL-O (copy and open)' \
  "$(_logged "$gh_log/footer")"

# ssh answers from its own settings with -G, and each call takes longer than the
# rest of the list together
_ghurl_run '' enter > /dev/null
expect "ghurl asks ssh once for each host of an SSH remote, and only for its settings" \
  $'ssh -G github.com\nssh -G gitlab.example.com\nssh -G ssh.github.com\nssh -G work' "$(_logged "$gh_log/ssh" | sort)"
_failing_stub "$gh_bin/ssh"
expect "ghurl links to the Git host that the remote names when ssh gives none" $'https://work/acme/secret\nrc=0' \
  "$(_ghurl_run aliased enter)"

_ghurl_help() {  # _ghurl_help <option>: how the help starts, the status, and whether fzf ran
  # A link is a line of its own, and the help may wrap one of its addresses to the start of a line
  GHURL_ARGS="$1" _ghurl_run '' enter | grep -E '^(Usage: ghurl|rc=.*|https:[^ ]*)$'
  _logged "$gh_log/rows"
}
expect "ghurl -h shows the help and opens no picker" $'Usage: ghurl\nrc=0\nnothing' "$(_ghurl_help -h)"
expect "ghurl --help shows the help and opens no picker" $'Usage: ghurl\nrc=0\nnothing' "$(_ghurl_help --help)"
expect "ghurl's help says that another Git host may lack GitHub's pages" '1' \
  "$(_isolated 'ghurl --help' | tr '\n' ' ' | grep -c 'another Git host may not have')"
expect "ghurl without fd names it, and opens no picker" $'🔴 ghurl: fd is required, but not found.\nrc=1' \
  "$(HOME="$gh_home" _isolated '
    command() { [[ $2 != fd* ]] && builtin command "$@" }
    fzf() { print "fzf ran" >&2 }
    { ghurl; print "rc=$?" } 2>&1')"
mkdir -p "$sandbox/empty/gitrepos"
_fixture_git init -q -b main "$sandbox/empty/gitrepos/local-only"
expect "ghurl opens no picker when no repository has a link" \
  $'🔴 ghurl: no repository under ~/gitrepos has a remote that names a Git host.\nrc=1\nnothing' \
  "$(GHURL_HOME="$sandbox/empty" _ghurl_run '' enter; _logged "$gh_log/rows")"

expect "ghurl leaves no globals behind" '' \
  "$(HOME="$gh_home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null PATH="$gh_bin:$PATH" GHURL_LOG="$gh_log" \
     _leak_diff "$gh_fzf; pick=widget keys='alt-p ctrl-o'; ghurl; GHURL_MACHINE=other-shell; unfunction clipcopy open_command; ghurl" |
     grep -vx -e pick -e keys -e GHURL_MACHINE)"
# ghurl runs these in a process of its own, or with reply and REPLY local
expect "_repo_links, _ghurl_link and _link_finish leave no globals behind" '' \
  "$(HOME="$gh_home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null PATH="$gh_bin:$PATH" GHURL_LOG="$gh_log" \
     _leak_diff "_repo_links; _ghurl_link https://h/o/r 'pulls> '; _link_finish --fzf-options; _link_finish ctrl-o https://h/o/r" |
     grep -vx -e reply -e REPLY)"
expect "cheat lists ghurl with the git functions" \
  $'git\tfn\tghurl\tPick a git repository and get the link to it on GitHub, copied and printed\tfn:ghurl' \
  "$(ZSH_CUSTOM="$repo/omz" _isolated '_cheat_data' | grep $'\tghurl\t')"
