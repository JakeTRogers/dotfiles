# Oh My Zsh Configuration

This directory contains the Zsh and Oh My Zsh configuration for the dotfiles repo. The rules for
adding or changing a function, completion, alias or test are in [CONVENTIONS.md](CONVENTIONS.md).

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
| Functions | The docstring header of each `functions/` file |
| Aliases | The comment above each alias in `aliases.zsh` |
| Key bindings | A curated table in `functions/_cheat_data` — `bindkey -L` reports widget names, not meanings, and the in-picker bindings exist only inside `--header` strings in fzf-git.sh, which `fzf/pins` pins |
| tmux bindings | The same curated table, transcribed from `tmux list-keys` against `tmux/tmux.conf` so the bindings that the plugins (pain-control, yank, logging, resurrect) and tmux-fingers make are included, not just the eleven written by hand |

[CONVENTIONS.md](CONVENTIONS.md) says what a function and an alias need to appear here. The
`cheatsheet-audit` pre-commit hook (`bin/cheatsheet_audit`) fails the commit when one of them
lacks it, or when the list under [`functions/`](#functions) does not match the files.

## Structure

### Core Configuration Files

- **`zshrc`** - Main Zsh configuration file, symlinked to `~/.zshrc`. In an Agent shell, one with `AI_AGENT` set, it sets `GIT_PAGER` and `GH_PAGER` to `cat`, since no agent presses a key to leave a pager, and makes commits unsigned for `gresign` to sign later; `-S` and `--gpg-sign` still sign. These settings are in [`zsh/agent_shell.sh`](../zsh/agent_shell.sh), which zshrc sources, and which bash and sh source from the file they read at login, where the zsh Configure step puts a block: VS Code Copilot runs its commands in bash, which gets them from there. It saves 25,000 history entries, where Oh My Zsh stops at 10,000. It binds `CTRL-X CTRL-A` to turn the words typed on the command line into a shell command: an AI program, the one [`wtf`](#functions) asks, is sent the words, and its answer replaces them on the line, where nothing runs until Enter (see [Sharp Edges](#sharp-edges)). It binds `CTRL-G P` and `CTRL-G I` to pick an open pull request or issue of the current repo with fzf, as [`ghprf` and `ghif`](#functions) list them, and to put its number on the command line at the cursor, where it completes any command that takes one, such as `ghm`, `ghdr` and `gh co`; like the fzf-git chords, each is bound with and without the second CTRL, and `CTRL-G CTRL-I` is `CTRL-G Tab` to a terminal. Its `preexec` hook keeps the line that runs, as it was typed, for `wtf` to ask about. Inside tmux, its `_tmux_label_dir` and `_tmux_label_ssh` hooks store the repository of the shell's directory, at each prompt where it has moved, and the machine that a line running ssh connects to, until the next prompt, in the pane's options, which [`tmux.conf`](../tmux/tmux.conf) names the window with
- **`p10k.zsh`** - Powerlevel10k theme configuration, symlinked to `~/.p10k.zsh`. It turns on the instant prompt, which `zshrc` draws near its top, so nothing below that point in `zshrc` may print or read from the terminal
- **`checkout_reminder.zsh`** - Sourced by `zshrc` at shell start. On the Checkout's default branch, it prints one line naming the command to run when the Checkout is behind origin or has changed since `install.sh` last ran. It never waits on the network: a background fetch runs at most once a day
- **`pins`** - The commits that Oh My Zsh, powerlevel10k and the plugins Oh My Zsh does not ship (zsh-syntax-highlighting, zsh-autosuggestions, fzf-tab) are pinned to, one `name url commit` line each. The Install step brings Oh My Zsh to its pin and the Configure step the others, on a first run and on a Re-run. [Plugin pins](../README.md#plugin-pins) says how the pins move
- **`variables.zsh`** - Shell variables, symlinked to `$ZSH_CUSTOM/variables.zsh`
- **`aliases.zsh`** - Shell aliases, symlinked to `$ZSH_CUSTOM/aliases.zsh`
- **`install.sh`** - The omz Install step, which brings Oh My Zsh to its pin in place of running Oh My Zsh's own installer
- **`configure.sh`** - The omz Configure step, which brings powerlevel10k and the plugins to their pins, installs the patched gitstatusd (see [`gitstatusd/`](#gitstatusd)), and links `zshrc`, `p10k.zsh`, `variables.zsh`, `aliases.zsh`, `functions/`, the completions and the scripts. When a completion came, went or changed, it also deletes zsh's cache of them, which the next shell then makes anew
- **`configure_test.sh`** - The checks of that Configure step, which `bin/configure_test omz` runs in a throwaway home directory

### Directories

#### `functions/`

Individual function files that are autoloaded on-demand. Each file contains a single function. Files prefixed with `_` are internal helpers used by the other functions:

- **`ccm`** - Have the `copilot` CLI commit what is staged, or all changes when nothing is, with the `conventional-commit` skill, then sign the new commits with `gresign`; extra text, such as `ccm "closes #61"`, is passed on to Copilot
- **`cdr`** - Fuzzy-select a git repository under `~/gitrepos` and `cd` into it; the preview shows the state that `repos` reads, and the latest commits
- **`cheat`** - Searchable reference for every key binding, alias, and function below (see [Cheatsheet](#cheatsheet))
- **`copipe`** - Pipe stdin or a file to the `copilot` CLI with a prompt
- **`countdown`** - Timer countdown utility
- **`czbnt`** - `cz bump`, then strip the semver tag it leaves on HEAD; once the pull request is merged, `czt` tags the merge
- **`decode_cert`** - Decode SSL/TLS certificates
- **`decode_jwt`** - Decode JWT tokens
- **`delta_toggle`** - Switch a delta view on or off for the current shell: `l` line numbers, `s` side-by-side, `k` the `+`/`-` markers, `r` back to the config; with no argument, shows what is on
- **`dotup`** - Re-run the Installer from any directory: pull the Checkout that `~/.zshrc` links into with `--ff-only` when it is on its default branch with no local changes (anywhere else the pull is left out, with a line saying so, and a pull that fails stops it), run its `install.sh` with the arguments given (none is a bare run, which applies the Machine choices), then replace the shell with a new zsh when the Installer succeeds; `--no-pull` and `--no-reload` leave those steps out. `checkout_reminder.zsh` names it
- **`dutop`** - Show the 50 largest files and directories directly in a directory, the current one by default, in MB, largest first; `du` runs with `sudo` unless the shell is root
- **`ff`** - Fuzzy-find a file and open it in `$EDITOR`, with the preview of CTRL-T
- **`fp`** - Podman fzf helpers dispatcher (`fpe`, `fpse`, `fpa`, `fpsa`, `fps`, `fprm`, `fprmi`, `fpl`, `fpst`, `fprestart`); run `fp help` for details
- **`gaf`** - Fuzzy-select changed files and `git add` them
- **`gcfuh`** - Interactively create fixup commits targeting the commits that last touched the changed lines (`-a` assigns every change at once; only commits after the Rewrite boundary are targets: the Branch base on a feature branch, the newest tag on the default branch)
- **`gciaf`** - `git commit -a --fixup` for a commit
- **`gcif`** - `git commit --fixup` for a commit
- **`gcof`** - Fuzzy-select a ref and `git switch` to it: a local branch is switched to, and a remote branch (`origin/feature`) switches to the local branch `feature`, created to track it when it does not exist and never reset when it does (a notice says when it differs from the remote branch); a tag or commit detaches `HEAD` with a notice saying so
- **`gdu`** - `git diff` with 0 lines of context
- **`gdus`** - `git diff --cached` with 0 lines of context
- **`gshp`** - `git show -p` for a commit, branch or tag, whose Tab lists the history of `HEAD`
- **`get_k8s_images`** - Extract container images from Kubernetes pods with filtering and parsing options
- **`ghdr`** - Ask Dependabot to rebase one of its open pull requests in the current repo by commenting `@dependabot rebase` on it; takes a pull request number, URL or branch name, and refuses one that Dependabot did not open, that is not open, or that is in another repo
- **`ghif`** - Fuzzy-select an open issue of the current repo, listed newest first with its labels, 100 at most, and show it in the terminal with its comments (`gh issue view --comments`); the preview shows the highlighted issue's body and comments. `CTRL-G I` opens the same list to put the number on the command line instead. Outside a GitHub repository, or when `gh` is not logged in, it says so and lists nothing
- **`ghist`** - Show commit history since the Branch base, fetching the base from origin first (never prompts, gives up after 5 seconds); commits already upstream are left out. When nothing is pending, shows the last 10 commits across `HEAD` and the base and says whether the branch is up to date, behind, merged, or squash- or rebase-merged
- **`ghlabels`** - Give a GitHub repo's labels the colors and descriptions of a named Label set, such as `ghlabels triage`: a label the repo lacks is created and one that differs is updated, while none is renamed or deleted and those outside the set are left alone. It acts on the current repo, or on the one `-R` names; `--list` shows the sets in their colors (`--dry-run` supported). To add a set, add its labels to the table at the top of the function
- **`ghm`** - `gh pr merge -d`: merge a pull request, the current branch's by default, and delete its branch; the `post-merge` hook's reminder to run `czt`, which would appear in the middle of `gh`'s output, comes last, below a blank line
- **`ghprf`** - Fuzzy-select an open pull request of the current repo, listed newest first, 100 at most, and check it out, as `gh co` does; the preview shows the highlighted pull request's description, its checks and its diff, through delta where it is installed. `CTRL-G P` opens the same list to put the number on the command line instead. Outside a GitHub repository, or when `gh` is not logged in, it says so and lists nothing
- **`ghrvf`** - Fuzzy-select a pull request from the review queue: the open pull requests that wait for your review, in any repository, cloned or not, on every Git host `gh` is logged in to, newest first, 100 of a Git host at most, with the preview of `ghprf`. Enter copies the link to the clipboard and prints it, and CTRL-O also opens it in the browser, as in `ghurl`; ALT-C changes to the repository under `~/gitrepos` that the pull request is for, as `cdr` does, and checks it out there, and says so when that repository is not cloned; a fork cloned there counts, when one of its remotes names the repository. A Git host that gives no answer is named, and the others are listed
- **`ghurl`** - Fuzzy-select a git repository under `~/gitrepos` and get the link to it on GitHub, or on whichever Git host its remote names: Enter copies the link to the clipboard and prints it, and CTRL-O also opens it in the browser; ALT-P, ALT-I and ALT-A switch to the link of its pull requests, issues or Actions page, and back, as the prompt shows. The link is worked out from the address of the `origin` remote, or of the first remote that names a Git host, with an SSH host alias replaced by the Git host that `ssh -G` names for it, so nothing asks the network; linked worktrees share their repository's row, and the repository you are in comes first
- **`git_delete_head_semver_tags`** - Delete local semver tags pointing at HEAD (e.g. the one `cz bump` creates)
- **`git_find_branch_base`** - Find the base branch name or merge-base commit (main/master/develop/...)
- **`git_tag_semver`** (alias `czt`) - Tag release versions with signed tags and push them after showing the plan (`--dry-run` and `--yes` supported). In a commitizen repo (configured in `.cz.yaml`, `cz.yaml` or the `[tool.commitizen]` table of `pyproject.toml`, where the version can also be in `[project]`, kept by the `uv` or `pep621` provider), every version `cz bump` wrote on the default branch since its newest version tag is tagged on the commit that brought it in, usually the pull request's merge, so it works with `czbnt` and catches a forgotten tag; elsewhere it counts up `major`/`minor`/`patch` from the newest tag. A version origin has tagged on an ancestor of that commit, such as the bump commit plain `cz bump` tags, counts as tagged; a tag on any other commit stops it; a local one origin lacks is pushed or moved. `--float` also moves the floating major and minor tags
- **`gitrebaseall`** - ⚠ Fetch origin (no prompts, 30-second limit; a failed fetch stops the run), rebase every local branch onto `origin/<default>`, and push each with `--force-with-lease --force-if-includes`; the default branch and the trunk names are never rebased, and a branch deleted on origin is skipped rather than recreated (`--dry-run` supported)
- **`gpushstack`** - ⚠ Push every local branch in the current stack (the branches between the Branch base and `HEAD`, as a rebase with `--update-refs` or `rebase.updateRefs`, off by default, moves them) with `--force-with-lease --force-if-includes`, to its upstream (never a local or trunk branch) or the same-named branch on origin; the push sets the upstream of a branch that has none or a trunk branch as one, and leaves any other, also a local branch, as it was, and a branch that is up to date is not pushed and gets none; lists the branches and what each push would do, then asks (`--dry-run` and `--yes` supported); refuses on the default branch or another trunk branch, with a detached `HEAD`, or mid-rebase
- **`grd`** - `git range-diff` between what the current branch's push target has, as of the last fetch, and `HEAD`, to see what a rewrite changed in each commit before the force-push, as after `gresign` folds the Fixups, or after a rebase: one line per commit, `=` where only the signature changed and `!` with the change where a Fold altered the commit. The push target is the one `gpushstack` pushes to and `gresign` names in its force-push warnings, and both sides are compared from the Rewrite boundary, so every commit of the branch is listed, also those the rewrite kept, or from where the two diverge when there is no Rewrite boundary, as on the default branch before its first tag; given two refs, such as `grd 'origin/feature@{1}' origin/feature`, it compares those instead, to see what someone else's force-push changed since a review. It fails on a detached `HEAD` and on a branch never pushed, and says when the push target already has `HEAD`, as there is then nothing to compare
- **`gresign`** - Sign the commits after the Rewrite boundary, the same one `gcfuh` and `grias` use, or after a given ref, folding `fixup!`/`squash!`/`amend!` commits into their targets in the same pass (`--no-squash` signs only); `--dry-run` folds them in a throwaway clone instead, changing nothing, and names each fixup with its target, any with no target among the commits, and the first commit that does not apply with its conflicting files (returns 0 when every fixup folds and the files stay the same); the rewrite starts at the oldest unsigned commit or fixup target, so signed commits before it keep their SHAs, and a fully signed branch is left alone; refuses, changing nothing, a range with merge commits, and a fixup with no target among the commits, which would land unfolded (unless `--no-squash`); when folding changed the files at the end of the branch, as a fixup does that restores what a commit after its target removed, the commits are signed but it returns 1, and in place of its success line and the force-push commands it names the files and prints the commands that go back (`git reset --keep`, and `git branch -f` for each stacked branch the rebase moved), undoing nothing itself; otherwise it warns with the `git push --force-with-lease` command for every branch whose remote still has the old commits, including the stacked branches moved along with the current one when `rebase.updateRefs` is on (off by default); when one of those is a stacked branch, it also points to `gpushstack`, which pushes the whole stack in one go
- **`grias`** - `git rebase --interactive --autosquash` from the Rewrite boundary (the Branch base on a feature branch, the newest tag on the default branch, or none before the first tag, when the rebase starts at the root commit)
- **`gship`** - ⚠ Ship the current branch, one command from a finished branch to its version tag: sign and fold with `gresign`, bump with `czbnt` in a commitizen repo, where it keeps the bump commit last and redoes one that other commits follow, unless that would lose a change that `cz bump` does not write again, push with `--force-with-lease --force-if-includes` (the push sets the upstream of a branch that has none or a trunk branch as one, and leaves any other, also a local branch, as it was; a skipped push sets none), have an agent open the pull request if the branch never had one, or update the title and body of one that the branch has outgrown, wait for its checks, merge with `gh pr merge -d` and the merge method given (`-m`, `-s` or `-r`, with no default), then tag with `czt`. It prints the plan, in which each step runs, is skipped with its reason or stops the run, and asks before it goes on (`--dry-run` and `--yes` supported). The pull request comes from a one-shot session, of `claude` with `/jtr:pr` on the latest Haiku or, where that is not installed, of `copilot` with the `pr` skill on Haiku 5.5, both at `xhigh` effort, which starts only in a terminal, ends by itself and leaves the wait for the merge to `gship`; while `claude` works, a line shows each tool it uses, then comes its closing answer. The run stops when the session left no open pull request, a new commit or uncommitted changes to tracked files; otherwise `gship` rings the terminal bell, shows the link and asks whether to go on to the checks and the merge, with yes as the default (`--yes` skips the question, but stops the run when the session failed), and after a no the pull request stays open for the next run. When the files or the commit messages of the branch changed since the title and body of its open pull request were last written, or GitHub does not let `gship` check that, it asks whether such a session is to update them, with yes as the default; new signatures, folded Fixups and the bump commit are no change, and where no session can start it only warns. Before the tag it rings the terminal bell and waits for Enter, also with `--yes`, so that you are there to touch the signing key; Ctrl-C leaves the version for `czt` to tag later. It keeps no state, so a second run skips what is done, and it stops at a check that fails, a pull request that is closed or merged, or one that cannot merge yet, such as one that waits for a review
- **`gswt`** - Fuzzy-select a linked worktree and `cd` into it
- **`gundo`** - Undo the last commit (soft reset, keeps changes staged); on a branch's first commit, deletes the branch ref instead, which leaves the changes staged
- **`gwtland`** - Land the linked worktree you are in: rebase unsigned, fold its own `fixup!`/`squash!`/`amend!` commits, keep those of landed commits for `gresign`, `cd` out and remove the worktree. Normally fast-forwards the start branch (the local upstream or the branch given) and deletes the worktree's branch. The default branch must be explicit (`gwtland main`). To keep a branch started from the default branch for a pull request, run `gwtland -b [<name>]` (`--branch`): fetch `origin`, rebase onto its default branch without moving local `main`, optionally rename the branch and unset its upstream. Switches to it in the main worktree only from the default branch with clean tracked files and no Git operation in progress; otherwise, or if the switch fails, prints the `git switch --no-overwrite-ignore` command. Both forms support `--dry-run` (`-b` still fetches), refuse a dirty or busy linked worktree, leave a stopped rebase for you to finish and undo a fold that changes the files (`-b` also undoes the rebase), naming them: make that fixup an ordinary commit and run the same command again
- **`install_it`** - Use Linux `install` to install binaries in `/usr/local/bin`
- **`install_kubectl`** - Install or upgrade kubectl to a specific version, after comparing the download with the sha256 published beside it on dl.k8s.io; that guards only against a damaged download, not a replaced one
- **`joincsv`** - Join two CSV files by their first column
- **`k8`** - Cluster triage queries: broken pods, nodes, ingress, finalizers (`k8 --help` for subcommands)
- **`log_cmd`** - Command logging utility (default log: `~/command.log`, override with `CMD_LOG_FILE`)
- **`log_cmd_d`** - Command logging utility to a unique timestamped file under `$TMPDIR`
- **`pprint`** - Pretty print utility
- **`repopull`** - Fetch origin in the git repositories under a directory, then fast-forward the default branches picked with fzf, where every one that can move starts marked and the preview shows the commits that would come in. It covers the directory given, or else the current one, at any depth; inside a repository, that one alone, without the window; and with `--all` everything under `~/gitrepos`. Outside `~/gitrepos` it needs a directory or `--all`. Only the default branch moves, also while another branch or a detached `HEAD` is checked out, which stays as it is with its files. It has to stay when it has commits of its own, or when it is checked out and tracked files have changes; a row says why. Fetches run 16 at a time, never prompt, and stop after 30 seconds. It ends with a row for each repository that moved, had to stay or failed, and a count of the rest, and fails when a fetch or a move failed. It never pushes (`--dry-run` and `--yes` supported)
- **`repos`** - Show which git repositories under `~/gitrepos` need attention, one row each with every reason, most severe first: no commits or no remote; changed files, or a checked-out branch with no upstream or behind it; commits that no remote has, those of the checked-out branch first, then those that only other branches or worktrees hold, with the name of the branch or how many there are; how many of all those are still to sign; linked worktrees; a version whose tag `czt` has yet to make. The rest are only counted. It changes nothing and never fetches, so it is as of the last fetch, which `repopull` makes; what needs a signature or a tag comes from the shared `pre-push` and `post-merge` hooks. `--github` (`-g`) adds what waits on GitHub, through `gh` and still without a fetch, for each repository that the user signed in to `gh` can push to: failed checks of the newest commit on the default branch, open pull requests, and open issues labeled `needs-triage`; when GitHub does not answer, it prints the local table, then why, and fails
- **`rgd`** - Search with `rg` and show the matches through delta; without delta, when piped, or with a flag delta cannot show (such as `-o` or `-r`), it is plain `rg`
- **`rgf`** - Search with rg as you type and open the picked match at its line in `$EDITOR`, with a preview of the file around it; CTRL-T switches to filtering the matches with fzf and back
- **`sysup`** - Bring the machine's software to its newest versions, one step each, all of them but `os` when none is named, since an OS upgrade can call for a reboot: `os` refreshes and upgrades the OS packages with the first of `apt-get`, `dnf`, `yum` or `zypper` the machine has, with `sudo` unless root (not `microdnf`: a machine with nothing else is a container, whose OS packages a Rebuild on a newer image upgrades); `release` is the Tool upgrade of the getRelease Tools (`getRelease upgrade --all`); `skills` runs `gh skill update --all`; `uv` runs `uv tool upgrade --all --exclude-newer P10D`, which skips releases younger than 10 days, for the uv tools and their dependencies alike, the same 10 days as getRelease's default cooldown. A step whose program is missing is left out with a line saying so, a step that fails does not stop the others, and it ends with a summary line per step, which says how long the step took, or how to run `os` when no step was named, and fails when any step failed (`--dry-run` supported). It leaves the pins alone (see [Pinned Oh My Zsh](#pinned-oh-my-zsh))
- **`update_git_mirrors_in_subdirs`** - ⚠ Fetch and mirror-push every git repo in the current directory's subdirectories (`--dry-run` supported)
- **`wd`** - Warp to a directory saved as a warp point (`wd help` lists the commands). It loads Oh My Zsh's wd plugin the first time it runs, which zshrc leaves out of `plugins` because it runs its whole script at every shell start; its completion, `_wd`, loads the plugin's own
- **`wtf`** - Ask an AI program how to fix the last command: it sends the command that ran before it in the shell, the exit status it returned, whatever that was, and the last 100 lines of the tmux pane, and prints the answer. It asks the `claude` CLI when that is installed, otherwise the `copilot` CLI, each for its small model. The shell keeps no command's output, so it works only inside tmux, and elsewhere it points to `cmd |& copipe --preset fix`

#### `completions/`

Zsh completion functions (prefixed with `_`) symlinked to `$ZSH_CUSTOM/completions/`: written by
hand for the custom functions above, and generated or vendored for other programs.
[Completions](CONVENTIONS.md#completions) says which functions need one.

Dedicated commit completions for `gciaf`, `gcif`, `ghist`, and the commit arguments of
`gshp`, `grd`, `grias`, `gresign`, `gcfuh --base` and `git_tag_semver` preserve `git log` order
(newest first). This applies to native Zsh completion and fzf-tab, including when filtering:
matches are not re-ranked by fuzzy score. The kind of list decides it, not the command: each
completer puts `commits` or `pull-requests` in place of the argument in `curcontext`, where
fzf-tab reads it, and [`fzf/fzf.zsh`](../fzf/fzf.zsh) keeps both kinds in order and gives a list
of commits the Git ref preview and room for it. A completer that lists commits through
`completions/_git_history` or `completions/_commits_since_merge` needs no style of its own. `gshp`, `grd`, `grias`, `gresign`, `gcfuh --base` and
`git_tag_semver` offer the last 200 commits of `HEAD`, each by its subject and the refs at it,
and the branches and tags once the start of a name is typed: `completions/_git_history` lists
them. `gciaf` and `gcif` list the commits after the Rewrite boundary the same way, without
the `fixup!` commits, and when nothing is in scope, as on the default branch with `HEAD` at a
release tag, they say so (`no commits after v1.6.2 to fix up`) and insert nothing.

`ghdr` completes pull request numbers, each with its title, in the same unsorted
newest-first order that `gh pr list` gives. With no open Dependabot pull requests it says
so and inserts nothing; outside a GitHub repo, or when `gh` is not logged in, it offers
nothing.

The pickers of `ghprf`, `ghif` and `ghrvf`, and of the `CTRL-G P` and `CTRL-G I` keys, list
newest first too and keep that order while filtering: they run fzf with `--no-sort`
themselves, as they are no completion lists. A ⚠️ line says so when more are open, or wait
on a Git host, than the 100 that a list holds.

While a Git branch, tag or commit is completed, fzf-tab previews the highlighted one below the
list, which suits a terminal taller than it is wide, and in tmux opens the list in fzf's own
popup over the whole window, with the input at the top, as the fzf-git pickers do: the recent
commits of a branch or tag, or a commit's author, date, message and diff, through delta where it
is installed. This covers Git's own commands and the functions here that complete one, such as
`gciaf`, `ghist`, `grias` and `gcfuh --base`. An entry that is neither, such as a file or an
option, has an empty preview. A list without one has none, such as the subcommands of
`git stash` or the remotes of `git push`, as has `git -C <path>`. `functions/_git_ref_preview`
prints the preview, and `fzf/fzf.zsh` sets it.

Other lists preview their entries too, as `functions/_tab_preview` prints them: files through
bat and directories as a tree, where all of them are in one directory, Git's lists of files
included; the whole command line of a process for `kill`; `systemctl status` of a unit, with
`--user` for the user's own; and the value of an environment variable for `export`, `unset` and
`$`. A list of variables opens in the shell rather than in a tmux popup, which would have the
environment of the tmux server. A list split into groups, such as the processes and the process
groups of `kill`, names them above it, and `<` and `>` move between them.

The `ghist` and `git hist` displays, Oh My Zsh's Git log aliases, and the fzf commit
picker (`CTRL-G CTRL-H`) already show newest-first history. The stash picker
(`CTRL-G CTRL-S`) and reflog picker (`CTRL-G CTRL-L`) also retain newest-first order
when filtering.

`gcfuh FILE` is the exception: its blame-suggested commit stays first, with the
remaining candidates newest-first. Filtering preserves that suggestion-first
order. Its commit-first picker (no file arguments) remains newest-first.

Mixed standard Git Tab completions and branch/tag lists keep their existing
behavior. Rebase execution order is unchanged.

#### `scripts/`

Standalone scripts for specific tasks, symlinked into `~/bin`, which `zshrc` puts on `PATH`:

- **`gresign`** - Runs the `gresign` function as a command, for a shell that cannot run zsh functions, such as the bash that Copilot runs every command in. It loads the functions from the Checkout and sets the colour variables, without zshrc, Oh My Zsh or the prompt, and exits with the function's status. In zsh the function runs instead, since a function comes before a command
- **`gwtland`** - Runs the `gwtland` function the same way. A command cannot `cd` the shell that ran it, so after a landing it adds a line that names the directory to continue from, since the worktree that shell was in is gone
- **`merge_kube_configs.zsh`** - Merge multiple kubeconfig files

#### `gitstatusd/`

The patched gitstatusd that lets the prompt show the branch in repos with relative worktrees: its
pins, the libgit2 patch, and the scripts that build and test it. Nothing here is linked; the
Configure step downloads the released binary. [gitstatusd/README.md](gitstatusd/README.md)
describes it, and [ADR 0002](../docs/adr/0002-patched-gitstatusd-for-relative-worktrees.md) says
why it exists.

#### `tests/`

The tests of the functions and the rest of this configuration, which `bin/zsh_function_test`
runs through `tests/harness.zsh`. [Tests](CONVENTIONS.md#tests) says what a test file holds.
Nothing here is installed.

## Before a Commitizen bump

`czbnt` and `gship` fetch **origin's live default branch** before deciding what to bump.
`gship` checks that fetched commit for Commitizen and skips the freshness check in repos
without it. A feature branch can be up to date with its upstream and still lack the fixes
that call for a release. With no remotes, `czbnt` works locally.

- If the current branch already contains the fetched tip, both commands continue normally.
- If strictly behind, they ask before fast-forwarding just the current branch. Answer `y` or
  `yes` in a terminal. The branch must be attached and the index and working tree clean,
  with no untracked files or Git operation in progress. **`--yes` accepts this even without
  a terminal on any eligible branch, including a maintenance branch**, before `gship`
  shows its plan. If the branch or `HEAD` changes while the prompt waits, check out the
  intended branch and rerun. The fast-forward changes neither the upstream nor a separate local trunk.
- If the histories diverged, review the counts and rebase manually. For example, with
  `origin/main` as the reported default, run `git rebase origin/main`, or
  `git merge --ff-only origin/main` if just behind, then rerun the command.

`--help` stays offline. `--dry-run` fetches but stops rather than offering an update or
showing a stale plan. `gship` checks again before rewriting history or bumping. If origin
has moved, rerun it; even `--yes` cannot advance the branch at that point. For releases
intentionally independent of the default branch, use plain `cz bump`.

## Sharp Edges

A few commands are deliberately powerful — know what they do before running them:

- **`gitrebaseall`** - fetches origin, rebases every local branch onto `origin/<default>` and **force-pushes each one** with `--force-with-lease --force-if-includes`: a branch whose origin copy holds commits you have not integrated is refused, and the run stops, instead of being overwritten. History others have built on is still rewritten
- **`gpushstack`** - **force-pushes every branch in the current stack** to its upstream or to origin; each push is `--force-with-lease --force-if-includes`, so it fails rather than overwrite a commit you have not integrated, except for a branch pushed to a differently named branch, which only `--force-with-lease` guards
- **`update_git_mirrors_in_subdirs`** - runs `git push --mirror` in every subdirectory repo, which **deletes remote refs that don't exist locally**
- **`gship`** - once its plan is confirmed, **force-pushes the current branch, starts an agent session that opens a pull request if the branch never had one, or, unless you say no, updates the title and body of one that the branch has outgrown, merges the pull request and deletes the branch**, local and remote, then tags the version and pushes the tag; the session runs unattended, with what auto mode or `copilot`'s assisted approval lets through, and no rule of `copilot`'s denies it `gh pr merge` alone; after the session `gship` asks whether to go on to the checks and the merge, where Enter means yes, but `--yes` skips that and, unless the session failed, merges what the agent wrote unread, and in a terminal it waits for Enter before the tag; the push is `--force-with-lease --force-if-includes`, and the merge waits for the checks and for GitHub to say that the pull request can merge
- **`sssh` / `sscp`** (aliases) - ssh/scp with host-key checking disabled (`StrictHostKeyChecking=no`, throwaway known_hosts); convenient for ephemeral hosts, but offers no MITM protection
- **`grsw`** (alias) - `git restore --staged --worktree`: **throws away the staged and unstaged changes** to the paths given; git refuses it without a path
- **`ccm`** - sends your changes to GitHub Copilot, i.e. off the machine, and commits them without asking: with nothing staged, that is **every change, untracked files included**
- **`copipe`** - sends arbitrary input to GitHub Copilot, i.e. off the machine
- **`wtf`** - sends the last command, its exit status and the last 100 lines of the tmux pane off the machine, through the `claude` or the `copilot` CLI: **whatever is on screen goes with them**, such as a token that an earlier command printed
- **`CTRL-X CTRL-A`** (key) - sends the words typed on the command line off the machine, through the `claude` or the `copilot` CLI, and puts a command you did not write on the line: nothing runs until Enter, so **read it first**

The first four list what they are about to do and ask before touching a remote; `--dry-run`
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
