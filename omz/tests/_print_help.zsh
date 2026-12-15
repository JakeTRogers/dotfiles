# _print_help, which every function's --help goes through, given its help on
# stdin as a function's heredoc gives it.
_help_at() {  # _help_at <columns> <help>: how it prints, piped, at that width
  COLUMNS=$1 _isolated '_print_help <<< "$1"' "$2"
}

# Each kind of line, wrapped
expect "_print_help continues a wrapped option under its text" \
  'Options:
  -n, --dry-run  Print what would change,
                 write nothing
  -h, --help     Show this help' \
  "$(_help_at 44 'Options:
  -n, --dry-run  Print what would change, write nothing
  -h, --help     Show this help')"
expect "_print_help continues an argument named with several words under its text" \
  '  2 unpushed   Commits that no
               remote has
  FILE | URL   The file, or else the
               URL' \
  "$(_help_at 36 '  2 unpushed   Commits that no remote has
  FILE | URL   The file, or else the URL')"
expect "_print_help continues the usage line after its label" \
  'Usage: repos [--github]
       [--fetch]' "$(_help_at 25 'Usage: repos [--github] [--fetch]')"
expect "_print_help continues a list item after its bullet or number" \
  '1. Rebase the
   branch
Modes:
  - Split: several
    commits' \
  "$(_help_at 18 '1. Rebase the branch
Modes:
  - Split: several commits')"
expect "_print_help continues the comment of an example command under it" \
  'Examples:
  ghist -5  # Last 5 commits on
            it' \
  "$(_help_at 32 'Examples:
  ghist -5  # Last 5 commits on it')"
expect "_print_help continues a paragraph where it started" \
  'Fetch origin, then
rebase.
  Both of them are
  needed.' \
  "$(_help_at 18 'Fetch origin, then rebase.
  Both of them are needed.')"
expect "_print_help starts the text below a name that leaves it too little room" \
  '  --effort <EFFORT>
    Effort for supported models
  -h, --help         Show help' \
  "$(_help_at 32 '  --effort <EFFORT>  Effort for supported models
  -h, --help         Show help')"
expect "_print_help leaves a word that is wider than the terminal whole" \
  'See
https://example.com/a/long/path
for more' "$(_help_at 12 'See https://example.com/a/long/path for more')"

# The width. Each shell finds its own, so these start one on a terminal of 40
# columns and, in a session of its own, one with no terminal and no TERM.
local help_alone='fpath=($1 $fpath); autoload -Uz _print_help _use_color; _print_help <<< "$2"'
local help_long='  -y, --yes  The help still prints, with the whole text of each entry, to the mail that cron sends'
expect "_print_help is as wide as the terminal" \
  '  -y, --yes  The help still prints, with
             the whole text of each
             entry, to the mail that
             cron sends' \
  "$(unset COLUMNS; _isolated_terminal 'stty cols 40; zsh -f -c "$3" zsh "$1" "$2"' \
    "$functions_dir" "$help_long" "$help_alone" | _name_styles)"
expect "_print_help is 80 columns wide without a terminal, as under cron" \
  '  -y, --yes  The help still prints, with the whole text of each entry, to the
             mail that cron sends' \
  "$(unset TERM COLUMNS; setsid --wait zsh -f -c "$help_alone" zsh "$functions_dir" "$help_long" < /dev/null)"

# Colors. Each kind of line has a style of its own, on a terminal only.
local help_text='Usage: ghlabels [-n] <set>
       ghlabels --list
Set the labels of a repository.

Modes:
  With files:
    TAB    Toggle one
  - Both:  a list item

Options (before any set):
  -n, --dry-run  Print what would change
                 and stop:

Examples:
  ghlabels triage
  ghlabels -n triage   # Only print
  List the sets, by name:
    ghlabels --list

Run it again: nothing changes.'
local help_styled='<bold>Usage: ghlabels [-n] <set><reset>
       <bold>ghlabels --list<reset>
Set the labels of a repository.

<bold><cyan>Modes:<reset>
  <bold><cyan>With files:<reset>
    <green>TAB<reset>    Toggle one
  - Both:  a list item

<bold><cyan>Options (before any set):<reset>
  <green>-n, --dry-run<reset>  Print what would change
                 and stop:

<bold><cyan>Examples:<reset>
  <blue>ghlabels triage<reset>
  <blue>ghlabels -n triage<reset>   # Only print
  List the sets, by name:
    <blue>ghlabels --list<reset>

Run it again: nothing changes.'
_help_styles() {  # _help_styles <isolated runner> [option]: $help_text, its styles named
  "$1" "$with_colours"'_print_help "${@:2}" <<< "$1"' "$help_text" "${@:2}" | _name_styles
}
expect "_print_help styles the usage, headings, names and example commands on a terminal" \
  "$help_styled" "$(_help_styles _isolated_terminal)"
expect "_print_help is plain when it is piped" "$help_text" "$(_help_styles _isolated)"
expect "_print_help is plain on a terminal with NO_COLOR" \
  "$help_text" "$(NO_COLOR=1 _help_styles _isolated_terminal)"
expect "_print_help is plain in a dumb terminal" \
  "$help_text" "$(with_colours+=' TERM=dumb;'; _help_styles _isolated_terminal)"
expect "_print_help --color styles what it prints into a pipe" \
  "$help_styled" "$(_help_styles _isolated --color)"
expect "_print_help --color is plain with NO_COLOR" "$help_text" "$(NO_COLOR=1 _help_styles _isolated --color)"
expect "_print_help styles each line of what it wraps, and not the space before it" \
  '<bold>Usage: repos [--github] [--fetch]<reset>
       <bold>[--all]<reset>
<bold><cyan>Options:<reset>
  <green>-n, --dry-run<reset>  Print what would
                 change' \
  "$(COLUMNS=37 _isolated "$with_colours"'_print_help --color <<< "$1"' \
    'Usage: repos [--github] [--fetch] [--all]
Options:
  -n, --dry-run  Print what would change' | _name_styles)"

expect "_print_help leaves no globals behind" '' \
  "$(_leak_diff "_print_help --color <<< ${(q)help_text}")"
