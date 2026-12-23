# omz Conventions

The rules for adding or changing an omz function, completion, alias or test.
[README.md](README.md) lists the functions and describes the rest. `functions/`, `completions/`,
`tests/` and `aliases.zsh` are in `omz/`; other paths start at the repo root.

## Adding New Functions

1. Create a new file in `functions/` with the function name. Every user command gets one,
   rather than a shell function in `omz/*.zsh` or `fzf/*.zsh`
2. Give it a docstring header whose second line reads `# <name> - <one-line description>`;
   this is what `cheat` and the audit hook read, and a function without it silently vanishes
   from the cheatsheet
3. Add completion file to `completions/` prefixed with `_`, unless [Completions](#completions)
   says it needs none of its own, then run `just tool omz` in the Checkout, or `dotup`, to
   link it (the `functions/` directory is a single symlink, so a new function needs neither)
4. Add a bullet for it under [`functions/`](README.md#functions) in `omz/README.md`
5. The function will be automatically available after reloading Zsh
6. If it has logic worth pinning down, add `tests/<name>.zsh` (see [Tests](#tests)); a
   function with logic past its `--help` guard gets at least a check that it leaves no globals
   behind (`expect "..." '' "$(_leak_diff '<name> ...')"`)

Run `bin/cheatsheet_audit` to confirm steps 1, 2 and 4 are satisfied; pre-commit runs it for
you. It also fails on a bullet for a function that no longer exists, so when you rename or
remove a function, change its bullet too.

A function that needs a program Minimal mode doesn't install checks for it first with
`_require <command>... || return 1`. For the first command missing, `_require` prints
`🔴 <function>: <command> is required, but not found.` and returns 1, so the function fails
with that message rather than a bare command-not-found. A helper that a key's widget calls
gives `_require` the key's name first, as `_require --for "$key" <command>...`, for the line
of a caller that no function called.

## Function Conventions

`bin/zsh_function_test` enforces these on every commit, and `zsh -n` cannot. Run it with no
arguments to check everything, or with paths to lint only those and run only the tests they
affect.

- **Declare every variable `local`.** Autoloaded functions run in the caller's scope, so an
  undeclared name becomes a global that outlives the command. A test's `_leak_diff` snapshots
  the shell's namespace, runs a code path, and diffs; functions are never run without a test
  that calls them. A value that has to outlive the function is declared with `typeset -g`:
  `_wtf_record` keeps the lines typed in `_wtf_typed`, and `delta_toggle` exports
  `DELTA_FEATURES`.
- **Start with `emulate -L zsh`.** Otherwise options set in the interactive shell
  (`nullglob`, `extendedglob`, `shwordsplit`, `ksharrays`) change how the function behaves.
  The one-line passthroughs (`gdu`, `gdus`, `gciaf`, `gcif`) are exempt. Only `wtf` has a
  line above it, `local -i last_status=$?`: it reads the status of the command that ran
  before it, and `emulate` sets `$?`.
- **Answer `-h` and `--help` before acting.** Every function whose name does not start with
  `_` checks for them before it does anything else, prints its help with the usage line
  first, and returns 0. One that ignored them ran anyway: `czbnt --help` deleted the tags on
  `HEAD`, and `gundo --help` undid a commit. The passthroughs `gciaf`, `gcif`, `gdu`, `gdus`
  and `rgd`, which hand `--help` to the program they wrap, and the `wd` stub, whose help is
  the plugin's own (`wd help`), are exempt; keep that list in step with the lint's.
- **Print the help with `_print_help`**, as [Help](#help) says. The same functions are exempt.
- **`local MATCH MBEGIN MEND` before any `[[ =~ ]]`.** The match variables are written into
  the enclosing scope; declaring them local is the only way to contain them.
- **Strip the empty element after `${(@f)$(...)}`.** Splitting empty output yields an array
  of one empty string, not an empty array, so a later `${#arr}` test passes and the command
  runs with an empty argument. Follow every such split with `arr=("${(@)arr:#}")`.
- **Split what `_push_target` prints on the space, with `(s: :)`.** Git allows `&`, `;`, `|`
  and quotes in a branch name, and `(z)` splits there as the shell would: `feat/a&b` came
  back as `feat/a`, and `gpushstack` pushed it over that branch.

### Help

A function prints its help with `_print_help`, from a quoted heredoc:

```zsh
if [[ $1 == "--help" || $1 == "-h" ]]; then
  _print_help <<'EOF'
Usage: name [--dry-run] <file>
What the function does.

Arguments:
  file  The file to read

Options:
  -n, --dry-run  Print what would change, write nothing
  -h, --help     Show this help

Examples:
  See what would change in a file
    name --dry-run notes.txt
EOF
  return 0
fi
```

- **`_print_help` wraps the help** to the terminal, or to 80 columns without one, as under cron.
  A wrapped line continues under the start of its text, so write a paragraph, or the text of an
  entry, as one long line. No other function wraps its own help.
- **The layout sets the style**, where `_use_color` allows color, so a help text holds no escape
  sequences:
  - the usage line, and lines indented directly under it
  - a heading: a line that ends in a colon, directly above lines that are indented deeper
  - an entry: an indented name, two or more spaces, then its text
  - an example command, under `Examples:`. Put its description on the line above it, indented
    less, or after it, behind two or more spaces
- **The heredoc starts with exactly `_print_help <<'EOF'`** and holds fixed text. The preview of
  `cheat`'s picker reads it out of the source, so that it never runs the function. The `fp`
  helpers keep their help in `_fp_command_help`.

### Status lines

A line that reports what a function did or is about to do is a status line,
`pprint "<marker> <text>" "<colour>"`, with one space after the marker. Help text, prompts,
headings and continuation lines carry no marker. `bin/zsh_function_test` checks the marker,
the space, the stream, the name, the line after an unknown option or argument and that no
usage line stands in for a 🔴 line; which marker fits a message is left to review.

| Marker | Colour      | Meaning                                                          |
| ------ | ----------- | ---------------------------------------------------------------- |
| 🔴     | `$fgRed`    | Failure, on stderr                                               |
| ⚠️     | `$fgYellow` | Warning: something is wrong or risky, but the function goes on   |
| ✅     | `$fgGreen`  | Success                                                          |
| 🔵     | `$fgBlue`   | Information, including the command about to run                  |
| 🔄     | `$fgBlue`   | A step that takes a while, starting                              |
| ⏭️     | `$fgYellow` | A step left out that is not a failure, such as a missing program |

📦, 🤖, 🗑️ and 🏷️ are allowed extras, where they are used today: 📦 for a program
installed (`install_it`, `install_kubectl`), 🤖 for `ccm`'s call to Copilot, 🗑️ for a tag
deleted (`git_delete_head_semver_tags`) and 🏷️ for a tag made (`git_tag_semver`) or missing
(`repos`). `gship` has one for each of its steps, in its plan and on the lines about the step
during the run: 🔏 to sign, 📈 to bump, 🚀 to push, 📝 for the pull request, 🧪 for its checks,
🔀 to merge and 🏷️ to tag, below a plan headed by 🚢. There ⏭️ takes the place of a skipped
step's emoji and 🔴 that of one that stops the run, and what is left out is dimmed (`$txHalf`)
rather than yellow.

Bare ⚠, without the variation selector that makes ⚠️, is not a status marker: it flags a sharp
edge at the start of a docstring summary, an alias comment or a cheatsheet entry, which `cheat`
highlights, and in the help that explains that edge.

`repos` starts each row of its table, and the preview of `cdr` each reason, with the marker of
what a repository needs: 🔴, ⚠️, 🔵 or 🏷️, from most to least severe, or ✅ for nothing. Those
report no action of the function, so they are not status lines: a 🔴 one goes to stdout with
the rest, and names no function. `_by_severity` holds their order and colours.
The rows of `gship`'s plan are not status lines either, so a 🔴 one goes to stdout there.
The rows of `repopull`'s table are not status lines either: each starts with ✅ for a branch
that moved, ⚠️ for one that had to stay or 🔴 for a failure.

- **`pprint` prints the color only where `_use_color` allows it**: in a terminal that shows
  color, and without `NO_COLOR`. So give it the color and do not test for this yourself, and
  expect plain text from `$(pprint ...)`. A function that prints color without `pprint` asks
  `_use_color` first, as `repos` does for its table.
- **A 🔴 line goes to stderr and starts with the function's name**, as
  `🔴 <function>: <text>` or `🔴 <function> <subcommand>: <text>`. Functions call one
  another, as `czbnt` calls `git_delete_head_semver_tags`, and the name says which one
  failed. A helper names the function that called it, the first in `$funcstack` that is not
  a helper: `local caller=${${(@)funcstack[2,-1]:#[_(]*}[1]:-$0}`. A line indented under a
  list, such as `gitrebaseall`'s indented `🔴 Failed on <branch>`, needs no name.
- **A widget's status line names its key and goes below the prompt**, as
  `zle -M "🔴 CTRL-X CTRL-A: <text>"`: no function called the widget, and a line on stderr
  would land in the line being edited. The widget holds the key's name, as
  `_ai_command_widget` and `_gh_pick_widget` do, and gives it to each helper that can print
  a status line. The helper names it when no function is above it in `$funcstack`, with
  that argument in place of `$0` in the idiom above, and the widget shows what the helper
  printed with `zle -M`.
- **A declined prompt or a cancelled picker** is a ⏭️ line, such as `⏭️ Aborted.`, not a
  ⚠️ one: nothing is wrong. A function may also end without a line, as `cdr` does.
- **An unknown option or argument** is a 🔴 line, such as `🔴 sysup: unknown step: pins`,
  followed by `pprint "Run '<function> --help' for usage." "$fgYellow" >&2`. The usage line
  belongs to the help: printed on its own, it does not say what was wrong.
- **Check for a command with `_require`**, as [Adding New Functions](#adding-new-functions)
  says, rather than with a 🔴 line of the function's own. The exceptions are the two helpers
  that take either of two programs: `_repo_dirs`, which lists the repositories for `cdr`,
  `ghurl`, `ghrvf`, `repopull` and `repos` with `fd` or `fdfind`, and `_ai_program`, which
  names `claude` or `copilot` for `gship`, `wtf` and the `CTRL-X CTRL-A` key.

## Completions

- **A function needs a completion** in `completions/`, except in the two cases below.
- **A function that takes no arguments shares `completions/_no_args`** instead of getting a file
  of its own: add its name to the `#compdef` line there. The file suppresses the filename
  completion zsh would otherwise offer.
- **A function with nothing worth completing gets no file**, such as one that takes an integer
  (`countdown`) or a free-form regex (`rgf`).

## Aliases

Give each alias in `aliases.zsh` a `# <description>` comment on the line directly above it. The
comment is the alias's cheatsheet entry: an alias without one silently vanishes from the
cheatsheet, so `bin/cheatsheet_audit` fails.

## Tests

`bin/zsh_function_test` runs each file in `tests/` through `tests/harness.zsh`, which defines the
helpers they use and explains how to write one.

- **A test file checks the decisions its function makes**, not what git, zsh or a vendored
  script do on their own.
- **A `# covers:` line in its first lines** names the other files whose changes should run it,
  such as the completions it drives. The function itself, and every function or completion the
  covered files name, are found without one.
