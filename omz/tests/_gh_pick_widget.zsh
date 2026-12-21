# covers: omz/zshrc omz/functions/_cheat_data
#
# CTRL-G P and CTRL-G I, pressed at the prompt of an interactive zsh on the
# real zshrc (_prompt_zsh). Nothing asks GitHub: each directory under
# $chord_bin is a whole PATH, which holds a stand-in gh (_gh_stub) and fzf
# (_fzf_stub) and the few programs those and the keys run, so that no gh or
# fzf of the machine is found.
#
# The home's oh-my-zsh changes to $CHORD_CWD, the repo that the keys are
# pressed in, and binds CTRL-X CTRL-B to write what is on the line to a file
# and leave the shell, so that a check reads the line without running it. It
# also writes the names of the shell's parameters, as the shell does when the
# line editor is ready, for the check that a key leaves none behind.
local chord_home="$sandbox/home" chord_bin="$sandbox/bin" chord_log="$sandbox/log" chord_data="$sandbox/data"
local chord_repo="$sandbox/repo" chord_ready="$sandbox/ready" chord_line="$sandbox/line"
local chord_screen="$sandbox/screen" chord_after="$sandbox/after" chord_tool
mkdir -p "$chord_bin"/{all,no-fzf} "$chord_data" "$sandbox/no-repo"
_prompt_home "$chord_home" 'cd -- "$CHORD_CWD"' \
  '_chord_line() { print -rl -- ${(ok)parameters} > "$CHORD_AFTER"; print -r -- "$BUFFER" > "$CHORD_LINE"; exit }' \
  'zle -N _chord_line' 'bindkey -M emacs "^X^B" _chord_line'
for chord_tool in zsh sh git jq; do
  ln -s "${commands[$chord_tool]}" "$chord_bin/all/"
  ln -s "${commands[$chord_tool]}" "$chord_bin/no-fzf/"
done
_gh_stub "$chord_bin/all/gh"
_gh_stub "$chord_bin/no-fzf/gh"
_fzf_stub "$chord_bin/all/fzf"
_fixture_git init -q -b main "$chord_repo"
print -r -- '[
  {"number": 101, "title": "feat: the newest one", "author": {"login": "octocat"}, "headRefName": "feat/newest", "isDraft": false},
  {"number": 79, "title": "fix: an older one", "author": {"login": "hubot"}, "headRefName": "fix/older", "isDraft": false}
]' > "$chord_data/pr-list.json"
print -r -- '[
  {"number": 310, "title": "omz: add pickers", "labels": [{"name": "enhancement"}]},
  {"number": 42, "title": "a question", "labels": []}
]' > "$chord_data/issue-list.json"

# _chord_press <keys> <pick> [NAME=value]...: type the keys, the chord among
# them, and print the line they leave. CHORD_PATH names another directory
# under $chord_bin, and CHORD_WAIT text to wait for on the screen before the
# line is read, such as a message: the line editor draws nothing while more
# keys wait.
_chord_press() {
  rm -rf -- "$chord_ready" "$chord_line" "$chord_screen" "$chord_log"
  mkdir -p "$chord_log"
  {
    local i
    _wait_for "$chord_ready"
    print -rn -- "$1"
    if [[ -n ${CHORD_WAIT-} ]]; then
      for i in {1..200}; do grep -qF -- "$CHORD_WAIT" "$chord_screen" 2>/dev/null && break; sleep 0.05; done
    fi
    print -rn -- $'\x18\x02'
    _wait_for "$chord_line"
  } | _prompt_zsh "$chord_home" "$chord_bin/${CHORD_PATH:-all}" PROMPT_READY="$chord_ready" CHORD_LINE="$chord_line" \
        CHORD_AFTER="$chord_after" CHORD_CWD="$chord_repo" GH_LOG="$chord_log/gh" GH_DATA="$chord_data" \
        FZF_LOG="$chord_log" FZF_PICK="$2" "${@:3}" > "$chord_screen"
  cat -- "$chord_line" 2>/dev/null
}
_chord_screen() {  # _chord_screen <text>: that text, if the screen showed it
  grep -oF -m 1 -- "$1" "$chord_screen"
}

expect "CTRL-G P puts the number of the pull request picked on the line" 'gh co 79' \
  "$(_chord_press $'gh co \x07p' '#79')"
expect "CTRL-G P leaves no globals behind" '' "$(comm -13 <(sort -- "$chord_ready") <(sort -- "$chord_after"))"
expect "CTRL-G P lists the open pull requests of the repo, the newest first" \
  $'#101  feat: the newest one  octocat · feat/newest\n #79  fix: an older one  hubot · fix/older' "$(_logged "$chord_log/rows")"
expect "CTRL-G P checks nothing out" 'gh pr list --state open --limit 101' \
  "$(_logged "$chord_log/gh" | grep -v -E '^gh pr (view|checks|diff) ')"
expect "the footer of CTRL-G P says what Enter does" 'ENTER (insert the number) ╱ CTRL-/ (resize preview)' \
  "$(_logged "$chord_log/footer")"
expect "CTRL-G CTRL-P does the same" 'ghdr 101' "$(_chord_press $'ghdr \x07\x10' '#101')"
# CTRL-B moves the cursor back, here to before " -s"
expect "CTRL-G P inserts the number at the cursor and leaves the rest of the line as typed" 'ghm 79 -s' \
  "$(_chord_press $'ghm  -s\x02\x02\x02\x07p' '#79')"
expect "CTRL-G P leaves the line unchanged when the picker is cancelled" 'gh co ' "$(_chord_press $'gh co \x07p' '')"

expect "CTRL-G I puts the number of the issue picked on the line" 'gh issue close 42' \
  "$(_chord_press $'gh issue close \x07i' '#42')"
expect "CTRL-G I lists the open issues of the repo with their labels" \
  $'#310  omz: add pickers  enhancement\n #42  a question' "$(_logged "$chord_log/rows")"
expect "CTRL-G I shows no issue" 'gh issue list --state open --limit 101' "$(_logged "$chord_log/gh" | grep -v -e '^gh issue view ')"
# CTRL-I is Tab to a terminal
expect "CTRL-G CTRL-I, which is CTRL-G Tab, does the same" 'ghil 310' "$(_chord_press $'ghil \x07\x09' '#310')"
expect "CTRL-G I leaves the line unchanged when the picker is cancelled" 'ghil ' "$(_chord_press $'ghil \x07i' '')"

# Why a key cannot list goes below the prompt, and the line stays as typed. The
# shell has no locale to show the 🔴 of the message with.
expect "CTRL-G P outside a git repository leaves the line as typed" 'gh co ' \
  "$(CHORD_WAIT='not a git repository' _chord_press $'gh co \x07p' '#79' CHORD_CWD="$sandbox/no-repo")"
expect "CTRL-G P outside a git repository says so, by the name of the key" \
  'CTRL-G P: not a git repository' "$(_chord_screen 'CTRL-G P: not a git repository')"
expect "CTRL-G I leaves the line as typed when gh is not logged in" 'ghil ' \
  "$(CHORD_WAIT='run gh auth login' _chord_press $'ghil \x07i' '#42' \
    GH_FAILS='echo "To get started with GitHub CLI, please run:  gh auth login" >&2; exit 4')"
expect "CTRL-G I says that gh is not logged in, by the name of the key" \
  'CTRL-G I: gh is not logged in, run gh auth login' "$(_chord_screen 'CTRL-G I: gh is not logged in, run gh auth login')"
expect "CTRL-G P without fzf leaves the line as typed" 'gh co ' \
  "$(CHORD_PATH=no-fzf CHORD_WAIT='is required, but not found.' _chord_press $'gh co \x07p' '#79')"
expect "CTRL-G P without fzf names it" 'CTRL-G P: fzf is required, but not found.' \
  "$(_chord_screen 'CTRL-G P: fzf is required, but not found.')"

# A line that is no refusal goes below the prompt too, and the number is inserted
mkdir -p "$sandbox/many"
jq -n '[range(150; 49; -1) | {number: ., title: "pr \(.)", author: {login: "octocat"}, headRefName: "b\(.)", isDraft: false}]' \
  > "$sandbox/many/pr-list.json"
expect "CTRL-G P inserts the number picked when more than 100 pull requests are open" 'gh co 51' \
  "$(CHORD_WAIT='only the newest 100 are listed' _chord_press $'gh co \x07p' '#51' GH_DATA="$sandbox/many")"
expect "CTRL-G P says that more than 100 are open, by the name of the key" \
  'CTRL-G P: more than 100 pull requests are open, only the newest 100 are listed' \
  "$(_chord_screen 'CTRL-G P: more than 100 pull requests are open, only the newest 100 are listed')"

# The keymaps that fzf-git binds its own chords in, each with and without the
# second CTRL
_chord_bound() {  # _chord_bound <keymap>: the widget of each of the four chords there
  ( cd -- "$scratch" && env -i HOME="$chord_home" USER=test TERM=xterm-256color PATH="$chord_bin/all" \
      CHORD_CWD="$scratch" "${commands[zsh]}" -d -i -c 'local key
        for key in "^gp" "^g^p" "^gi" "^g^i"; do print -rn -- "${$(bindkey -M $1 $key)##* } "; done' zsh "$1" 2>/dev/null )
}
local chord_widgets='gh-pr-widget gh-pr-widget gh-issue-widget gh-issue-widget '
expect "zshrc binds the four chords in the emacs keymap" "$chord_widgets" "$(_chord_bound emacs)"
expect "zshrc binds the four chords in the vi insert keymap" "$chord_widgets" "$(_chord_bound viins)"
expect "zshrc binds the four chords in the vi command keymap" "$chord_widgets" "$(_chord_bound vicmd)"

expect "cheat lists CTRL-G P with the key bindings" \
  $'keys\tkey\tCTRL-G P\tPick an open pull request of the repo, inserts its number' \
  "$(ZSH_CUSTOM="$repo/omz" _isolated '_cheat_data' | grep $'\tCTRL-G P\t' | cut -f 1-4)"
expect "cheat lists CTRL-G I with the key bindings" \
  $'keys\tkey\tCTRL-G I\tPick an open issue of the repo, inserts its number' \
  "$(ZSH_CUSTOM="$repo/omz" _isolated '_cheat_data' | grep $'\tCTRL-G I\t' | cut -f 1-4)"
