# Oh My Zsh Configuration

This directory contains the Zsh and Oh My Zsh configuration for the dotfiles repo.

## Cheatsheet

Press **`CTRL-G ?`** for a searchable picker covering every key binding, alias, and function
here — plus the tmux bindings from `tmux/tmux.conf` and its plugins — with a preview pane
showing full help for whichever entry is highlighted. Selecting a function or alias puts its
name on the command line; key bindings are listed to be pressed, not inserted.

Inside the picker: `ALT-A` folds in the ~230 aliases oh-my-zsh plugins provide, which are
hidden by default so they do not bury this config's own entries. `SHIFT-↑/↓` scrolls the
preview, `CTRL-/` resizes it, and `CTRL-Y` copies the name where `wl-copy` or `xclip` is
installed: the picker lists that key only then.

This replaces the binding list fzf-git installs on the same chord, which showed only the
`CTRL-G` chords in a one-shot `zle -M` message area with no search and no detail. The other
fzf-git chords are untouched.

The same data is available as a static screen:

```zsh
cheat                 # everything, grouped and paged
cheat git             # one category
cheat tmux            # a category family: tmux, tmux-pane, tmux-tools, tmux-copy
cheat fixup           # anything matching a term
cheat --keys          # key bindings only, shell and tmux
cheat --fzf           # the picker, same as CTRL-G ?
cheat --audit         # report drift between this config and this README
```

Nothing is hand-maintained twice. `cheat` derives its entries from the sources that already
exist:

| Data | Source |
| ---- | ------ |
| Functions | The `# <name> - <description>` docstring header of each `functions/` file |
| Aliases | The `# description` comment on the line above each alias in `aliases.zsh` |
| Key bindings | A curated table in `functions/_cheat_data` — `bindkey -L` reports widget names, not meanings, and the in-picker bindings exist only inside `--header` strings in `fzf/fzf-git.sh` |
| tmux bindings | The same curated table, transcribed from `tmux list-keys` against `tmux/tmux.conf` so the bindings that the plugins (pain-control, yank, logging, resurrect) and tmux-fingers make are included, not just the eleven written by hand |

Because of that, **a function without a conforming docstring header, or an alias without a
comment above it, silently vanishes from the cheatsheet**. The `cheatsheet-audit` pre-commit
hook (`bin/cheatsheet_audit`) fails the commit when that happens, and also when this README
names a function that no longer exists, omits one that does, or when a user command is defined
as a shell function in `omz/*.zsh` or `fzf/*.zsh` instead of `functions/`.

## Structure

### Core Configuration Files

- **`zshrc`** - Main Zsh configuration file, symlinked to `~/.zshrc`. In an agent shell, one with `AI_AGENT` set, it sets `GIT_PAGER` and `GH_PAGER` to `cat`, since no agent presses a key to leave a pager, and makes commits unsigned for `gresign` to sign later; `-S` and `--gpg-sign` still sign
- **`p10k.zsh`** - Powerlevel10k theme configuration, symlinked to `~/.p10k.zsh`. It turns on the instant prompt, which `zshrc` draws near its top, so nothing below that point in `zshrc` may print or read from the terminal
- **`checkout_reminder.zsh`** - Sourced by `zshrc` at shell start. On the Checkout's default branch, it prints one line naming the command to run when the Checkout is behind origin or has changed since `install.sh` last ran. It never waits on the network: a background fetch runs at most once a day
- **`pins`** - The commits that Oh My Zsh, powerlevel10k and the plugins Oh My Zsh does not ship (zsh-syntax-highlighting, zsh-autosuggestions, fzf-tab) are pinned to, one `name url commit` line each. The Install step brings Oh My Zsh to its pin and the Configure step the others, on a first run and on a Re-run. [Plugin pins](../README.md#plugin-pins) says how the pins move
- **`variables.zsh`** - Shell variables, symlinked to `$ZSH_CUSTOM/variables.zsh`
- **`aliases.zsh`** - Shell aliases, symlinked to `$ZSH_CUSTOM/aliases.zsh`
- **`install.sh`** - The omz Install step, which brings Oh My Zsh to its pin in place of running Oh My Zsh's own installer
- **`configure.sh`** - The omz Configure step, which brings powerlevel10k and the plugins to their pins, installs the patched gitstatusd (see [`gitstatusd/`](#gitstatusd)), and links `zshrc`, `p10k.zsh`, `variables.zsh`, `aliases.zsh`, `functions/`, the completions and the scripts
- **`configure_test.sh`** - The checks of that Configure step, which `bin/configure_test omz` runs in a throwaway home directory

### Directories

#### `functions/`

Individual function files that are autoloaded on-demand. Each file contains a single function. Files prefixed with `_` are internal helpers used by the other functions:

- **`ccm`** - Generate a commit message for staged changes with the `copilot` CLI, then commit with it
- **`cdr`** - Fuzzy-select a git repository under `~/gitrepos` and `cd` into it
- **`cheat`** - Searchable reference for every key binding, alias, and function below (see [Cheatsheet](#cheatsheet))
- **`copipe`** - Pipe stdin or a file to the `copilot` CLI with a prompt
- **`countdown`** - Timer countdown utility
- **`czbnt`** - `cz bump`, then strip the semver tag it leaves on HEAD; once the pull request is merged, `czt` tags the merge
- **`decode_cert`** - Decode SSL/TLS certificates
- **`decode_jwt`** - Decode JWT tokens
- **`delta_toggle`** - Switch a delta view on or off for the current shell: `l` line numbers, `s` side-by-side, `k` the `+`/`-` markers, `r` back to the config; with no argument, shows what is on
- **`dotup`** - Re-run the Installer from any directory: pull the Checkout that `~/.zshrc` links into with `--ff-only` when it is on its default branch with no local changes (anywhere else the pull is left out, with a line saying so, and a pull that fails stops it), run its `install.sh` with the arguments given (none is a bare run, which applies the Machine choices), then replace the shell with a new zsh when the Installer succeeds; `--no-pull` and `--no-reload` leave those steps out. `checkout_reminder.zsh` names it
- **`dutop`** - Show the 50 largest files and directories directly in a directory, the current one by default, in MB, largest first; `du` runs with `sudo` unless the shell is root
- **`ff`** - Fuzzy-find a file and open it in `$EDITOR`
- **`fp`** - Podman fzf helpers dispatcher (`fpe`, `fpse`, `fpa`, `fpsa`, `fps`, `fprm`, `fprmi`, `fpl`, `fpst`, `fprestart`); run `fp help` for details
- **`gaf`** - Fuzzy-select changed files and `git add` them
- **`gcfuh`** - Interactively create fixup commits targeting the commits that last touched the changed lines (`-a` assigns every change at once; only commits after the Rewrite boundary are targets: the Branch base on a feature branch, the newest tag on the default branch)
- **`gciaf`** - `git commit -a --fixup` for a commit
- **`gcif`** - `git commit --fixup` for a commit
- **`gcof`** - Fuzzy-select a ref and `git switch` to it: a local branch is switched to, and a remote branch (`origin/feature`) switches to the local branch `feature`, created to track it when it does not exist and never reset when it does (a notice says when it differs from the remote branch); a tag or commit detaches `HEAD` with a notice saying so
- **`gdu`** - `git diff` with 0 lines of context
- **`gdus`** - `git diff --cached` with 0 lines of context
- **`get_k8s_images`** - Extract container images from Kubernetes pods with filtering and parsing options
- **`ghdr`** - Ask Dependabot to rebase one of its open pull requests in the current repo by commenting `@dependabot rebase` on it; takes a pull request number, URL or branch name, and refuses one that Dependabot did not open, that is not open, or that is in another repo
- **`ghist`** - Show commit history since the Branch base, fetching the base from origin first (never prompts, gives up after 5 seconds); commits already upstream are left out. When nothing is pending, shows the last 10 commits across `HEAD` and the base and says whether the branch is up to date, behind, merged, or squash- or rebase-merged
- **`ghlabels`** - Give a GitHub repo's labels the colors and descriptions of a named Label set, such as `ghlabels triage`: a label the repo lacks is created and one that differs is updated, while none is renamed or deleted and those outside the set are left alone. It acts on the current repo, or on the one `-R` names; `--list` shows the sets in their colors (`--dry-run` supported). To add a set, add its labels to the table at the top of the function
- **`git_delete_head_semver_tags`** - Delete local semver tags pointing at HEAD (e.g. the one `cz bump` creates)
- **`git_find_branch_base`** - Find the base branch name or merge-base commit (main/master/develop/...)
- **`git_pr_check`** - Check subdirectories for GitHub pull requests
- **`git_tag_semver`** (alias `czt`) - Tag release versions with signed tags and push them after showing the plan (`--dry-run` and `--yes` supported). In a commitizen repo (configured in `.cz.yaml`, `cz.yaml` or the `[tool.commitizen]` table of `pyproject.toml`), every version `cz bump` wrote on the default branch since its newest version tag is tagged on the commit that brought it in, usually the pull request's merge, so it works with `czbnt` and catches a forgotten tag; elsewhere it counts up `major`/`minor`/`patch` from the newest tag. A version origin has tagged on an ancestor of that commit, such as the bump commit plain `cz bump` tags, counts as tagged; a tag on any other commit stops it; a local one origin lacks is pushed or moved. `--float` also moves the floating major and minor tags
- **`gitrebaseall`** - ⚠ Fetch origin (no prompts, 30-second limit; a failed fetch stops the run), rebase every local branch onto `origin/<default>`, and push each with `--force-with-lease --force-if-includes`; the default branch and the trunk names are never rebased, and a branch deleted on origin is skipped rather than recreated (`--dry-run` supported)
- **`gpushstack`** - ⚠ Push every local branch in the current stack (the branches between the Branch base and `HEAD`, as a rebase with `--update-refs` or `rebase.updateRefs`, off by default, moves them) with `--force-with-lease --force-if-includes`, to its upstream (never a local or trunk branch) or the same-named branch on origin; lists the branches and what each push would do, then asks (`--dry-run` and `--yes` supported); refuses on the default branch or another trunk branch, with a detached `HEAD`, or mid-rebase
- **`gresign`** - Sign the commits after the Rewrite boundary, the same one `gcfuh` and `grias` use, or after a given ref, folding `fixup!`/`squash!`/`amend!` commits into their targets in the same pass (`--no-squash` signs only); `--dry-run` folds them in a throwaway clone instead, changing nothing, and names each fixup with its target, any with no target among the commits, and the first commit that does not apply with its conflicting files (returns 0 when every fixup folds and the files stay the same); the rewrite starts at the oldest unsigned commit or fixup target, so signed commits before it keep their SHAs, and a fully signed branch is left alone; refuses a range with merge commits; when folding changed the files at the end of the branch, as a fixup does that restores what a commit after its target removed, the commits are signed but it returns 1, and in place of its success line and the force-push commands it names the files and prints the commands that go back (`git reset --keep`, and `git branch -f` for each stacked branch the rebase moved), undoing nothing itself; otherwise it warns with the `git push --force-with-lease` command for every branch whose remote still has the old commits, including the stacked branches moved along with the current one when `rebase.updateRefs` is on (off by default); when one of those is a stacked branch, it also points to `gpushstack`, which pushes the whole stack in one go
- **`grias`** - `git rebase --interactive --autosquash` from the Rewrite boundary (the Branch base on a feature branch, the newest tag on the default branch, or none before the first tag, when the rebase starts at the root commit)
- **`gswt`** - Fuzzy-select a linked worktree and `cd` into it
- **`gundo`** - Undo the last commit (soft reset, keeps changes staged); on a branch's first commit, deletes the branch ref instead, which leaves the changes staged
- **`gwtland`** - Land the branch of the linked worktree you are in on the branch it started from (its upstream when that is a local branch, as the worktree hooks set it, or the branch given): rebase it there unsigned, fold the `fixup!`/`squash!`/`amend!` commits whose target is one of its own commits, keeping those of landed commits for `gresign`, fast-forward the start branch, `cd` out, then remove the worktree and delete the branch (`--dry-run` supported); refuses, changing nothing, in the main worktree, with uncommitted or untracked files, or with a rebase, merge, cherry-pick or revert in progress; a rebase that stops, as on a conflict, is left for you to finish, and a fold that changes the files at the end of the branch, as a fixup does that restores what a commit after its target removed, is undone before anything lands, with the files named: make that fixup an ordinary commit and run it again
- **`install_it`** - Use Linux `install` to install binaries in `/usr/local/bin`
- **`install_kubectl`** - Install or upgrade kubectl to a specific version, after comparing the download with the sha256 published beside it on dl.k8s.io; that guards only against a damaged download, not a replaced one
- **`joincsv`** - Join two CSV files by their first column
- **`k8`** - Cluster triage queries: broken pods, nodes, ingress, finalizers (`k8 --help` for subcommands)
- **`log_cmd`** - Command logging utility (default log: `~/command.log`, override with `CMD_LOG_FILE`)
- **`log_cmd_d`** - Command logging utility to a unique timestamped file under `$TMPDIR`
- **`pprint`** - Pretty print utility
- **`rgd`** - Search with `rg` and show the matches through delta; without delta, when piped, or with a flag delta cannot show (such as `-o` or `-r`), it is plain `rg`
- **`rgf`** - Fuzzy-find a file containing a pattern and open it at the match in `$EDITOR`
- **`sysup`** - Bring the machine's software to its newest versions, one step each, all of them but `os` when none is named, since an OS upgrade can call for a reboot: `os` refreshes and upgrades the OS packages with the first of `apt-get`, `dnf`, `yum` or `zypper` the machine has, with `sudo` unless root (not `microdnf`: a machine with nothing else is a container, whose OS packages a Rebuild on a newer image upgrades); `release` is the Tool upgrade of the getRelease Tools (`getRelease upgrade --all`); `skills` runs `gh skill update --all`; `uv` runs `uv tool upgrade --all`. A step whose program is missing is left out with a line saying so, a step that fails does not stop the others, and it ends with a summary line per step, which says how to run `os` when no step was named, and fails when any step failed (`--dry-run` supported). It leaves the pins alone (see [Pinned Oh My Zsh](#pinned-oh-my-zsh))
- **`update_git_mirrors_in_subdirs`** - ⚠ Fetch and mirror-push every git repo in the current directory's subdirectories (`--dry-run` supported)
- **`wd`** - Warp to a directory saved as a warp point (`wd help` lists the commands). It loads Oh My Zsh's wd plugin the first time it runs, which zshrc leaves out of `plugins` because it runs its whole script at every shell start; its completion, `_wd`, loads the plugin's own

#### `completions/`

Zsh completion functions (prefixed with `_`) symlinked to `$ZSH_CUSTOM/completions/`.

Functions that take no arguments (`cdr`, `ff`, `gaf`, `gcof`, `gswt`, `gundo`) share a single
`_no_args` file, which suppresses the filename completion zsh would otherwise offer.
`countdown` (an integer) and `rgf` (a free-form regex) have nothing worth completing and
deliberately have no file.

Hand-written completions for the custom functions above: `_ccm`, `_cheat`, `_copipe`, `_czbnt`, `_decode_cert`, `_decode_jwt`, `_delta_toggle`, `_dotup` (reads the Tool names for `--exclude` and `--include` from the Checkout's Tool list), `_dutop`, `_fp` (dispatcher), `_fpe` (also covers `fpse`), `_fpl`, `_fp_simple` (covers `fpa`, `fpsa`, `fps`, `fprm`, `fprmi`, `fpst`, `fprestart`), `_gcfuh`, `_gciaf`, `_gcif`, `_gdu`, `_gdus`, `_get_k8s_images`, `_ghdr` (lists the open Dependabot pull requests from GitHub, uncached), `_ghist`, `_ghlabels` (takes the set names from `ghlabels --list`), `_git_delete_head_semver_tags`, `_git_find_branch_base`, `_git_pr_check`, `_git_tag_semver`, `_gitrebaseall`, `_gpushstack`, `_gresign`, `_grias`, `_gwtland`, `_install_it`, `_install_kubectl`, `_joincsv`, `_k8` (completes namespaces and contexts from the live cluster), `_log_cmd` (also covers `log_cmd_d`), `_pprint`, `_rgd` (completes as `rg` does), `_sysup`, `_update_git_mirrors_in_subdirs`, `_wd` (loads the completion Oh My Zsh's wd plugin ships), plus the shared helpers `_commits_since_merge` and `_no_args`.

Dedicated commit completions for `gciaf`, `gcif`, `ghist`, and the commit arguments of
`git_tag_semver` preserve `git log` order (newest first). This applies to native Zsh
completion and fzf-tab, including when filtering: matches are not re-ranked by fuzzy
score. `gciaf` and `gcif` exclude `fixup!` commits, and when nothing is in scope, as on
the default branch with `HEAD` at a release tag, they say so (`no commits after v1.6.2 to
fix up`) and insert nothing. `git_tag_semver` offers the `HEAD` shortcut first, followed by
newest-first commit hashes.

`ghdr` completes pull request numbers, each with its title, in the same unsorted
newest-first order that `gh pr list` gives. With no open Dependabot pull requests it says
so and inserts nothing; outside a GitHub repo, or when `gh` is not logged in, it offers
nothing.

The `ghist` and `git hist` displays, Oh My Zsh's Git log aliases, and the fzf commit
picker (`CTRL-G CTRL-H`) already show newest-first history. The stash picker
(`CTRL-G CTRL-S`) and reflog picker (`CTRL-G CTRL-L`) also retain newest-first order
when filtering.

`gcfuh FILE` is the exception: its blame-suggested commit stays first, with the
remaining candidates newest-first. Filtering preserves that suggestion-first
order. Its commit-first picker (no file arguments) remains newest-first.

Mixed standard Git Tab completions and branch/tag lists keep their existing
behavior. Rebase execution order is unchanged.

Generated/vendored completions: `_bat`, `_fd`, `_just`, `_rg` (shipped by the upstream tools), `_delta` (from `delta --generate-completion zsh`), `_gh` (from `gh completion -s zsh`), `_kubectl` (from `kubectl completion zsh`) and `_getRelease`, `_depflow`, `_dyff`, `_goDiffIt`, `_kustomize`, `_subnetCalc`, `_timeBuddy` (Cobra-generated for external CLIs).

#### `scripts/`

Standalone scripts for specific tasks, symlinked into `~/bin`, which `zshrc` puts on `PATH`:

- **`merge_kube_configs.zsh`** - Merge multiple kubeconfig files

#### `gitstatusd/`

The patched gitstatusd that lets the prompt show the branch in repos with relative worktrees: its
pins, the libgit2 patch, and the scripts that build and test it. Nothing here is linked; the
Configure step downloads the released binary. [gitstatusd/README.md](gitstatusd/README.md)
describes it, and [ADR 0002](../docs/adr/0002-patched-gitstatusd-for-relative-worktrees.md) says
why it exists.

#### `tests/`

One `<function>.zsh` per function with logic worth pinning down, run by
`bin/zsh_function_test` through `tests/harness.zsh`, which defines the helpers they use and
explains how to write one. A test file checks the decisions its function makes, not what git,
zsh or a vendored script do on their own. A `# covers:` line in its first lines names the other
files whose changes should run it, such as the completions it drives; the function itself, and
every function or completion the covered files name, are found without one. Nothing here is
installed.

## Sharp Edges

A few commands are deliberately powerful — know what they do before running them:

- **`gitrebaseall`** - fetches origin, rebases every local branch onto `origin/<default>` and **force-pushes each one** with `--force-with-lease --force-if-includes`: a branch whose origin copy holds commits you have not integrated is refused, and the run stops, instead of being overwritten. History others have built on is still rewritten
- **`gpushstack`** - **force-pushes every branch in the current stack** to its upstream or to origin; each push is `--force-with-lease --force-if-includes`, so it fails rather than overwrite a commit you have not integrated, except for a branch pushed to a differently named branch, which only `--force-with-lease` guards
- **`update_git_mirrors_in_subdirs`** - runs `git push --mirror` in every subdirectory repo, which **deletes remote refs that don't exist locally**
- **`sssh` / `sscp`** (aliases) - ssh/scp with host-key checking disabled (`StrictHostKeyChecking=no`, throwaway known_hosts); convenient for ephemeral hosts, but offers no MITM protection
- **`grsw`** (alias) - `git restore --staged --worktree`: **throws away the staged and unstaged changes** to the paths given; git refuses it without a path
- **`ccm` / `copipe`** - send staged diffs / arbitrary input to GitHub Copilot, i.e. off the machine

The first three list what they are about to do and ask before touching a remote; `--dry-run`
shows the plan and stops, `--yes` skips the prompt for scripted use.

## Pinned Oh My Zsh

Oh My Zsh, powerlevel10k and the plugins in [`pins`](pins) move only when their pins do:
`just pins-move` in the Checkout moves the pins, and a Re-run, such as `dotup`, brings the
machine to them (see [Plugin pins](../README.md#plugin-pins)). `sysup` leaves them alone, and
their own update commands do not move them:

- `omz update`, in an Oh My Zsh directory the Installer created at its pin, which has no
  `master` branch and no remote, prints `fatal: invalid reference: master` and exits 1, with
  `HEAD` still at the pin. In one cloned before the pins, which still has both, it pulls
  `master` and then checks the pinned commit out again as it ends.
- `git pull` in a pinned plugin directory fails with `You are not currently on a branch.`

## Adding New Functions

1. Create a new file in `functions/` with the function name
2. Give it a docstring header whose second line reads `# <name> - <one-line description>`;
   this is what `cheat` and the audit hook read
3. Add completion file to `completions/` prefixed with `_`, then run `just tool omz` in the
   Checkout, or `dotup`, to link it (the `functions/` directory is a single symlink, so a new
   function needs neither)
4. Add a bullet for it under [`functions/`](#functions) in this README
5. The function will be automatically available after reloading Zsh
6. If it has logic worth pinning down, add `tests/<name>.zsh` (see [`tests/`](#tests)); a
   function with logic past its `--help` guard gets at least a check that it leaves no globals
   behind (`expect "..." '' "$(_leak_diff '<name> ...')"`)

Run `bin/cheatsheet_audit` to confirm steps 2 and 4 are satisfied; pre-commit runs it for you.

A function that needs a program Minimal mode doesn't install checks for it first with
`_require <command>... || return 1`. For the first command missing, `_require` prints
`🔴 <function>: <command> is required, but not found.` and returns 1, so the function fails
with that message rather than a bare command-not-found.

## Function Conventions

`bin/zsh_function_test` enforces these on every commit, and `zsh -n` cannot. Run it with no
arguments to check everything, or with paths to lint only those and run only the tests they
affect.

- **Declare every variable `local`.** Autoloaded functions run in the caller's scope, so an
  undeclared name becomes a global that outlives the command. A test's `_leak_diff` snapshots
  the shell's namespace, runs a code path, and diffs; functions are never run without a test
  that calls them.
- **Start with `emulate -L zsh`.** Otherwise options set in the interactive shell
  (`nullglob`, `extendedglob`, `shwordsplit`, `ksharrays`) change how the function behaves.
  The one-line passthroughs (`gdu`, `gdus`, `gciaf`, `gcif`) are exempt.
- **Answer `-h` and `--help` before acting.** Every function whose name does not start with
  `_` checks for them before it does anything else, prints its help with the usage line
  first, and returns 0. One that ignored them ran anyway: `czbnt --help` deleted the tags on
  `HEAD`, and `gundo --help` undid a commit. Fold the help with
  `fold -w "$(tput cols 2>/dev/null || print 80)" -s`: under cron, with no `TERM` and no
  terminal, `tput cols` fails and zsh's `COLUMNS` is 0, and a fold to either prints nothing.
  The passthroughs `gciaf`, `gcif`, `gdu`, `gdus` and `rgd`, which hand `--help` to the
  program they wrap, and the `wd` stub, whose help is the plugin's own (`wd help`), are
  exempt; keep that list in step with the lint's.
- **`local MATCH MBEGIN MEND` before any `[[ =~ ]]`.** The match variables are written into
  the enclosing scope; declaring them local is the only way to contain them.
- **Strip the empty element after `${(@f)$(...)}`.** Splitting empty output yields an array
  of one empty string, not an empty array, so a later `${#arr}` test passes and the command
  runs with an empty argument. Follow every such split with `arr=("${(@)arr:#}")`.
- **Split what `_push_target` prints on the space, with `(s: :)`.** Git allows `&`, `;`, `|`
  and quotes in a branch name, and `(z)` splits there as the shell would: `feat/a&b` came
  back as `feat/a`, and `gpushstack` pushed it over that branch.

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

📦, 📝, 🤖, 🗑️ and 🏷️ are allowed extras, where they are used today: 📦 for a program
installed (`install_it`, `install_kubectl`), 📝 and 🤖 for `ccm`'s steps, 🗑️ for a tag
deleted (`git_delete_head_semver_tags`) and 🏷️ for a tag made (`git_tag_semver`). Bare ⚠,
without the variation selector that makes ⚠️, is not a status marker: it flags a sharp edge
at the start of a docstring summary, an alias comment or a cheatsheet entry, which `cheat`
highlights, and in the help that explains that edge.

- **A 🔴 line goes to stderr and starts with the function's name**, as
  `🔴 <function>: <text>` or `🔴 <function> <subcommand>: <text>`. Functions call one
  another, as `czbnt` calls `git_delete_head_semver_tags`, and the name says which one
  failed. A helper names the function that called it, the first in `$funcstack` that is not
  a helper: `local caller=${${(@)funcstack[2,-1]:#[_(]*}[1]:-$0}`. A line indented under a
  list, such as `gitrebaseall`'s indented `🔴 Failed on <branch>`, needs no name.
- **A declined prompt or a cancelled picker** is a ⏭️ line, such as `⏭️ Aborted.`, not a
  ⚠️ one: nothing is wrong. A function may also end without a line, as `cdr` does.
- **An unknown option or argument** is a 🔴 line, such as `🔴 sysup: unknown step: pins`,
  followed by `pprint "Run '<function> --help' for usage." "$fgYellow" >&2`. The usage line
  belongs to the help: printed on its own, it does not say what was wrong.
- **Check for a command with `_require`**, as [Adding New Functions](#adding-new-functions)
  says, rather than with a 🔴 line of the function's own. `cdr`, which takes either `fd` or
  `fdfind`, is the exception.
