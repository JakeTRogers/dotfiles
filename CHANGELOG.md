## v9.5.0 (2027-01-01)

### Feature

- **omz**: land a worktree as its own branch with gwtland -b

## v9.4.1 (2027-01-01)

### Fix

- **installer**: avoid grep races under pipefail and use portable cp -R
- **omz**: check origin's default branch before deciding a bump

## v9.4.0 (2026-12-29)

### Feature

- **omz**: have gship run the pull request agent one-shot

### Fix

- **omz**: have gship and gpushstack set the upstream they push to

## v9.3.0 (2026-12-28)

### Feature

- **omz**: tag versions that uv and pep621 keep in czt

## v9.2.0 (2026-12-28)

### Feature

- **omz**: have gship keep the bump commit last
- **omz**: have gship offer to update an outgrown pull request
- **agents**: give Claude Code a /pr command for the pr skill
- **agents**: share Claude Code's settings between machines

### Fix

- **omz**: have gship start its sessions with haiku at xhigh effort
- **omz**: have gship name a check that fails alone
- **agents**: name the pr skill, not /pr, in the Global instructions
- **omz**: have gship start claude with /jtr:pr
- **agents**: turn off Claude Code's session links

## v9.1.0 (2026-12-23)

### Feature

- **fzf**: wrap long lines in the fzf-git and gcfuh previews
- **omz**: have gship wait for Enter before it tags
- **omz**: have an agent open gship's missing pull request
- **omz**: give each gship step an emoji of its own

### Fix

- **fzf**: give the ALT-F file picker the fzf-git options
- **agents**: ask before pushing the branch for /pr
- **omz**: refuse in gwtland to land on the default branch unnamed
- **agents**: split unquoted variables into words in the Bash tool's zsh

## v9.0.0 (2026-12-22)

### BREAKING CHANGE

- a machine that saved tar or gzip as an Exclusion is
refused on its next Installer run, because the Tool list no longer holds
the name. `--include` does not clear it, since saved names are checked
first. Delete the name from the `exclude=` line of the choices file,
`${XDG_CONFIG_HOME:-~/.config}/dotfiles/choices`.
A machine whose history already records a getRelease older than 2.4.0
keeps that release, which runs tar to unpack other Tools. Where tar is
missing, installing such a Tool fails, and `getRelease upgrade` cannot
replace the old release, since it needs tar too. Run
`getRelease/install.sh` from the Checkout, which installs the latest
release without tar, then run the Installer again.

### Fix

- **installer**: drop the tar and gzip Tools
- **getRelease**: install with the install.sh its releases attach

## v8.3.0 (2026-12-22)

### Feature

- **omz**: add repopull, fetch and fast-forward many repositories

### Refactor

- **omz**: share how repos finds repositories and prints rows

## v8.2.0 (2026-12-21)

### Feature

- **tmux**: name each window after its active pane's repository
- **tmux**: recolor the Dracula status bar in Tokyo Night
- **omz**: add grd, the range-diff of a rewrite since the push
- **omz**: add ghprf, ghif and ghrvf, fzf pickers for GitHub
- **omz**: add wtf and CTRL-X CTRL-A, which ask an AI program
- **omz**: add gship, one command from a branch to its version tag
- **omz**: add ghurl, the link to a repository on its Git host

## v8.1.0 (2026-12-20)

### Feature

- **omz**: upgrade uv tools only to releases at least 10 days old

### Fix

- **omz**: stop gresign at a fixup with no target to fold into
- **omz**: say gresign covers the whole history with no boundary
- **omz**: tell Fixups apart from fixup targets by one rule
- **omz**: rebase grias onto the Rewrite boundary commit
- **omz**: let gwtland land after gresign rewrote the start branch
- **agents**: have agents run gresign --dry-run in a worktree too

### Refactor

- **omz**: drop the previews' search of ~/.local/bin
- **fzf**: load every omz function in the Tab previews
- **omz**: style Tab lists by their kind, not their command
- **fzf**: give a Tab picker room whenever its list has a preview
- **fzf**: keep the newest-first lists' order in one style
- **omz**: name the fixup probe after the fold it plans
- **omz**: rehearse a fold in a throwaway clone of its own
- **omz**: plan a fold with one query for gresign and gwtland
- **omz**: have the fold say whether it changed the files
- **omz**: fold Fixups in one rebase for gresign and gwtland
- **omz**: find the Rewrite boundary's commit and name at once

## v8.0.0 (2026-12-18)

### BREAKING CHANGE

- the link in ZSH_CUSTOM leads to the removed copy until
the fzf Configure step runs again, and the CTRL-G pickers are missing
meanwhile. Run `just tool fzf`, or the Installer, after pulling this.

### Feature

- **fzf**: open the Tab previews below the list
- **fzf**: show a commit's author, date and message in its Tab preview
- **omz**: name the refs at each commit that gcif and gciaf offer
- **omz**: complete grias, gresign and gcfuh -b from the history
- **fzf**: preview the patch of the commit gshp's Tab list highlights
- **git**: set a new worktree's start branch as its upstream
- **omz**: list the keys of the fp and cheat pickers in a footer
- **fzf**: draw every picker in fzf's full style inside a frame
- **omz**: add jc, just --choose
- **fzf**: preview files, processes, units and variables in Tab
- **fzf**: list the files for fzf with fd
- **omz**: preview the highlighted file in ff
- **omz**: make rgf search with rg as you type
- **omz**: add gcnv, git commit --no-verify
- **omz**: add gshp, git show -p with commit history completion

### Fix

- **zsh**: give bash and sh logins the Agent shell settings
- **omz**: run gresign and gwtland from bash
- **agents**: drop instructions that skills, hooks or defaults cover
- **agents**: drop rules that hooks, the env and the tools already cover
- **fzf**: pin fzf-git.sh to a commit

## v7.2.0 (2026-12-17)

### Feature

- **agents**: say which gh commands read an issue and a pull request

## v7.1.0 (2026-12-17)

### Feature

- **rtm-cli**: install rtm in Full mode, with its zsh completion
- **getRelease**: trust the maintainer's own releases

## v7.0.0 (2026-12-15)

### BREAKING CHANGE

- git_pr_check is gone. Run `repos --github`, which
counts the open pull requests of each repository under ~/gitrepos that
you can push to, and use `gh pr list` in one to list them.

### Feature

- **omz**: print every function's help in color through one helper
- **omz**: remove git_pr_check, which repos --github replaces
- **omz**: show what waits on GitHub in repos with --github
- **fzf**: preview Git refs in Tab completion
- **fzf**: use the Tokyo Night colors in every picker
- **omz**: add repos, and preview a repository's state in cdr
- **omz**: colour the messages that ask for action, and time sysup
- **git**: colour what the pre-push hook refuses
- **omz**: save 25,000 history entries instead of 10,000

### Fix

- **omz**: print status lines without color outside a terminal
- **omz**: delete zsh's stale completion cache in the Configure step

## v6.0.0 (2026-12-15)

### BREAKING CHANGE

- ccm no longer opens the commit editor, and it no
longer stops when nothing is staged: it commits all changes instead.

### Feature

- **git**: refuse to push unsigned commits or conflict markers
- **omz**: have ccm commit changes itself with Copilot
- **agents**: have agents commit new changes themselves

## v5.3.1 (2026-12-14)

### Fix

- **omz**: print ghm's tag reminder after the rest of its output
- **agents**: let /pr open the pull request without asking

## v5.3.0 (2026-12-14)

### Feature

- **agents**: refuse gh view --comments without --json in Copilot
- **lint-ci**: skip files that passed in the last 24 hours

### Fix

- **agents**: refuse gh view --comments without --json in Claude Code
- **agents**: have agents run gresign --dry-run as a plain command
- **omz**: set the colour variables when TERM is not exported
- **agents**: let /pull-request open the pull request without asking

## v5.2.0 (2026-12-13)

### Feature

- **omz**: run sysup's os step only when it is named

## v5.1.0 (2026-12-13)

### Feature

- **omz**: add ghil and ghilnt for listing GitHub issues
- **omz**: give a repo's labels consistent colors with ghlabels

### Fix

- **omz**: fail in gresign and gwtland when folding changes the files
- **omz**: count only the fixups that fold in gresign's success line
- **agents**: say what an agent does when it cannot ask
- **agents**: land worktrees in the agent's own shell
- **agents**: send corrections to the fixup-plan skill
- **agents**: say how to reword a commit from a worktree

## v5.0.0 (2026-12-13)

### BREAKING CHANGE

- a machine that saved tmux as an Exclusion and has no
tmux is refused on its next Full mode run, because tmux-fingers needs
tmux. Run `./install.sh --exclude tmux-fingers` there once.

### Feature

- **agents**: have agents check their fixups with gresign --dry-run
- **omz**: show how the fixups fold with gresign --dry-run
- **omz**: fold a worktree's own fixups in gwtland

### Fix

- **installer**: install tar, gzip and find
- **installer**: put getRelease Tools in ~/.local/bin beside OS packages
- **omz**: fold fixups in gresign on git older than 2.44
- **tmux**: install tmux-fingers with getRelease, not its own wizard
- **omz**: show the prompt copipe sends with its escapes as they are
- **agents**: run commands written for bash in the Bash tool's zsh
- **omz**: keep every character of a claim in decode_jwt --yaml
- **omz**: refuse a token in decode_jwt that does not decode in full
- **omz**: print valid JSON from decode_jwt and fail on bad tokens
- **omz**: return the failure of any program in a cluster or cert pipe
- **omz**: refuse files joincsv cannot read
- **omz**: fail in ghist when its argument shows no history
- **omz**: stage files whose names git quotes in gaf
- **omz**: search with rgf for a pattern that starts with -
- **omz**: refuse arguments to git_delete_head_semver_tags

### Refactor

- **omz**: share gresign's fixup probe in _autosquash_todo

## v4.12.0 (2026-12-13)

### Feature

- **omz**: add sysup, which runs the machine's upgrade chores
- **omz**: add dotup, which Re-runs the Installer from anywhere
- **omz**: make dutop a function that takes a directory
- **omz**: add ghm and ghrw for merging and watching on GitHub
- **omz**: add grsw to unstage and discard changes in one command
- **installer**: leave out Exclusions with --exclude and --include
- **installer**: save the Install mode as Machine choices
- **pins**: add the pin tool to list and move the plugin pins
- **pins**: add pin_checkout to bring a directory to its pin

### Fix

- **omz**: refuse arguments gundo does not know
- use the glossary's terms in messages, comments and docs
- **installer**: mark every status line and print failures on stderr
- **installer**: stop every Installer script on an unset variable
- **omz**: print status lines one way, failures named and on stderr
- **omz**: answer --help in every function before it acts
- **vim**: download pathogen only when its pin moved
- **getRelease**: record getRelease in its own history
- **getRelease**: match the relocate statuses getRelease 2.x reports
- **omz**: turn the Powerlevel10k instant prompt on for real
- **bat**: rebuild the theme cache at shell start after a Tool upgrade
- **omz**: let the tmux plugin's wrapper run a bare tmux
- **getRelease**: delete with sudo only in /usr/local/bin
- **gpg**: create ~/.gnupg with mode 700
- **bat**: warn and skip when ~/.config/bat is not a symlink
- **omz**: delete only the dangling links that point into the Checkout
- **zsh**: write the hand-off to the file bash reads at login
- **zsh**: hand off to zsh in POSIX sh, from interactive shells only
- **zsh**: write the hand-off to zsh as a marked block of ~/.profile
- **fzf**: install tree, which the ALT-C preview runs
- **omz**: set LANG only to a locale the machine has
- **fzf**: preview the command of a history entry in CTRL-R
- **omz**: keep a branch name whole when gpushstack splits its target
- **omz**: show ctrl-y in the cheat picker only where it copies
- **omz**: read file names in gcfuh as git status -z gives them
- **omz**: require column in k8 and get_k8s_images
- **omz**: take the argument after -- in decode_cert and decode_jwt
- **omz**: mirror and check only the top of each repository
- **tmux**: pin tpm and the plugins to commits
- **omz**: keep zshrc and the ghist completion from leaking variables
- **omz**: remove the update_vim_plugins alias
- **omz**: remove update_omz_all, which pulled branch tips
- **omz**: pin Oh My Zsh, powerlevel10k and the plugins to commits
- **installer**: find the Checkout from where install.sh is
- **installer**: refuse an unknown argument
- **installer**: refuse a name that is not in the Tool list
- **installer**: fail when the machine has no supported package manager
- **installer**: stop apt waiting on a debconf question nobody sees
- **installer**: install packages on an image that has only microdnf

### Refactor

- **installer**: refuse an unknown Tool name in one place
- **pins**: have pin_checkout name each directory it moves
- **installer**: name each getRelease Tool's repository in the list
- **installer**: read the Tools from one list
- **vim**: read the plugin pins from vim/pins

### Perf

- **installer**: install the OS packages of a run in one call
- **omz**: install the patched gitstatusd first
- **omz**: link completions and scripts without a process per file
- **bat**: build the theme cache only when it is out of date
- **omz**: ship the gh and kubectl completions instead of their plugins
- **omz**: load the wd plugin the first time wd runs
- **omz**: have the ssh-agent plugin add no key at shell start
- **omz**: tell the gpg-agent plugin that ssh support is off
- **omz**: build the colour variables without tput

## v4.11.0 (2026-12-11)

### Feature

- **omz**: read the commitizen config from pyproject.toml in czt

### Fix

- **omz**: accept a version tagged on its bump commit in git_tag_semver

## v4.10.0 (2026-12-11)

### Feature

- **omz**: add ghdr to ask Dependabot to rebase a pull request

### Fix

- **omz**: stop delta_toggle completing -h after a view

## v4.9.0 (2026-12-10)

### Feature

- **agents**: add a rule for asking the maintainer questions

### Fix

- **omz**: suggest a fast-forward pull in the checkout reminder

## v4.8.0 (2026-12-08)

### Feature

- **git**: remind to run czt after pulling an untagged version
- **omz**: tag the versions cz bump wrote on their merges

## v4.7.0 (2026-12-07)

### Feature

- **just**: add just as a Full mode Tool
- **agents**: land worktrees with gwtland
- **omz**: add gwtland to land a worktree branch on its start branch
- **agents**: make Claude Code commit unsigned
- **omz**: make agent shells commit unsigned

### Fix

- **agents**: load omz functions in Claude Code's Bash tool

## v4.6.2 (2026-12-07)

### Fix

- **agents**: leave tags to the maintainer
- **omz**: keep pagers from blocking agent shells
- **agents**: hand requested rewords to the maintainer's editor
- **agents**: write amend! fixup messages by hand
- **agents**: leave staging and committing to maintainer
- **agents**: make unsigned commits the rule for every commit

## v4.6.1 (2026-12-03)

### Fix

- **agents**: copy agent files so dev container mounts keep working
- **git**: stop rebases from moving other branches by default

## v4.6.0 (2026-11-29)

### Feature

- **delta**: install delta in Minimal mode too
- **delta**: style output in Tokyo Night with VS Code links
- **omz**: add rgd and delta_toggle for delta views
- **git**: show line numbers in git grep output

## v4.5.0 (2026-11-28)

### Feature

- **omz**: point gresign's force-push warnings to gpushstack
- **omz**: add gpushstack to push every branch in the current stack
- **delta**: add delta as a Full mode Tool wired in by an include
- **omz**: list every branch updateRefs moved in the gresign warning
- **git**: add help.autocorrect prompt and commit.verbose
- **git**: add rerere, zdiff3 and other modern defaults

### Fix

- **omz**: fetch first and push gitrebaseall with a lease
- **omz**: switch to a tracking branch when gcof picks a remote branch
- **omz**: handle the root commit in ghist and gundo
- **omz**: require confirmation before stopping one container

### Refactor

- **omz**: share trunk names and push target across git functions

## v4.4.0 (2026-11-28)

### Feature

- **omz**: start gresign at the oldest commit that needs rewriting
- **omz**: show recent history in ghist once a branch has landed

### Fix

- **agents**: say gresign re-signs only the commits it rewrites
- **omz**: put the base commit on its own line in the ghist ahead view

## v4.3.0 (2026-11-27)

### Feature

- **agents**: turn off Claude Code's commit and PR attribution
- **agents**: create Claude Code worktrees under .worktrees/ from the current HEAD
- **agents**: give Claude Code and Copilot the same global instructions
- **omz**: add gresign to re-sign a branch's unsigned commits

### Fix

- **git**: ignore Claude Code's default .claude/worktrees/ folder globally

## v4.2.0 (2026-11-27)

### Feature

- **omz**: use a patched gitstatusd that reads repos with relative worktrees

## v4.1.0 (2026-11-26)

### Feature

- **getRelease**: move existing installs into ~/.local/bin with relocate
- **omz**: remind at shell start when the Checkout is stale
- **getRelease**: install getRelease and its Tools into ~/.local/bin
- **omz**: explain an empty fixup scope in gciaf and gcif completion

### Fix

- **omz**: show the empty-completion message for gdu, gdus and gcfuh
- **omz**: fall back to vim, then vi, when nvim isn't installed
- **omz**: report a missing gh or cz in git_pr_check and czbnt
- **tmux**: install and configure tmux only in Full mode
- **omz**: give ssh-agent identities their 12-hour lifetime
- **omz**: load the ssh-agent plugin only when it has something to manage
- **git**: let commits through the shared hooks without pre-commit
- **omz**: put ~/bin on PATH in every zsh session

### Refactor

- **omz**: check required programs with a shared _require helper

## v4.0.0 (2026-11-25)

### BREAKING CHANGE

- ~/.gitconfig_personal and ~/.gitconfig_work are no
longer included. Run ./install.sh full first, then create a regular
~/.gitconfig with user.name plus the contents of the old include file.

### Fix

- **git**: carry the git identity into dev containers

## v3.11.0 (2026-11-17)

### Feature

- **git**: enable relative worktree paths

### Fix

- **omz**: accept process substitution pipes in decode_cert
- **git**: ignore local .worktrees directories
- **git**: isolate repository hooks from the shared template

## v3.10.4 (2026-10-20)

### Fix

- **omz**: use gpt-6-luna as the ccm default model

## v3.10.3 (2026-10-11)

### Fix

- **omz**: preserve newest-first Git history ordering

## v3.10.2 (2026-09-26)

### Fix

- **omz**: make gcfuh scope-aware and support auto assignment
- **omz**: align ccm with the conventional-commit skill's raw mode

## v3.10.1 (2026-09-19)

### Fix

- **neovim**: disable mouse input

## v3.10.0 (2026-07-26)

### Feature

- **omz**: replace the ten k8* aliases with a k8 function

### Fix

- **omz**: resolve the branch base from origin/HEAD instead of guessing
- **omz**: stop functions leaking variables into the interactive shell
- **omz**: harden interactive commands and guard the destructive ones
- **omz**: correct eight bugs that lose data or hide failures

### Refactor

- **omz**: extract the shared podman picker into _fp_pick

## v3.9.0 (2026-07-26)

### Feature

- **omz**: add cheat, a searchable shortcut reference

### Fix

- **omz**: add completions for functions that lacked them
- **fzf**: move git helpers into functions and repair gaf
- **tmux**: preserve working directory when splitting panes
- **fzf**: improve git picker bindings and layout

### Refactor

- **omz**: normalize docstring headers and document every alias

## v3.8.1 (2026-07-05)

### Fix

- **omz**: add zsh completions for fp podman helpers and misc commands

## v3.8.0 (2026-07-05)

### Feature

- **vim**: prune bundle plugins no longer in the pinned list
- **vim**: pin vim plugins to a sha to harden against supply chain attacks

### Fix

- **omz**: export terminal color variables after assignment
- **fzf**: guard worktree switch against cd failure
- **vim**: remove deprecated vim plugins
- **vim**: remove obsolete plugin config
- **omz**: add completion for depflow
- **git**: add .claude/settings.local.json to global gitignore
- harden package installs and downloads
- **omz**: fix function bugs and portability issues
- **omz**: harden omz install and configure scripts
- **omz**: replace unescaped glob in ip4 alias

## v3.7.0 (2026-06-28)

### Feature

- **bat**: add batp alias for plain output

### Fix

- **omz**: fix ghist base commit echo wrapper and git_pr_check leaks

### Refactor

- **omz**: extract decode_jwt and update_omz_all inline helpers to autoload files
- **omz**: drop functions.zsh, finalize autoload migration
- **omz**: autoload podman fp helpers, move fp formats to variables.zsh
- **omz**: autoload fzf/file pickers and git mirror updater
- **omz**: autoload git helper functions

## v3.6.0 (2026-06-21)

### Feature

- **omz**: add czbnt to bump without leaving a tag

## v3.5.0 (2026-06-21)

### Feature

- **omz**: suggest gcfuh fixup target via git blame
- **omz**: offer autosquash rebase after gcfuh creates fixups

### Fix

- **omz**: use grias target argument as rebase base
- **omz**: harden gcfuh fixup helper

## v3.4.1 (2026-06-14)

### Fix

- **omz**: include staged changes in gcfuh completion
- **omz**: preserve commit subjects in fixup completion
- **omz**: replace deprecated gpt 4.1 model with 5.4-mini in ccm function

## v3.4.0 (2026-05-07)

### Feature

- **omz**: improve gcfuh completion to suggest changed files instead of commits

### Fix

- **omz**: clarify commit skill requirements in ccm prompt

## v3.3.0 (2026-04-12)

### Feature

- **omz**: add copipe function and completion for piping terminal input to Copilot

## v3.2.0 (2026-04-12)

### Feature

- **omz**: add GitHub CoPilot CLI powered conventional-commit commit messages(ccm) generator

### Fix

- **git**: add .copilot to global gitignore

## v3.1.1 (2026-03-28)

### Fix

- **omz**: now that we install fzf in standard as well as full installs, this full-mode guard is not needed
- **omz**: quote oh-my-zsh.sh source path for spaces compatibility
- **omz**: remove dead symlinks from $ZSH_CUSTOM
- **omz**: use $USER instead of launching a subshell
- **omz**: fix path export to use zsh array and typeset -U for deduplication
- **omz**: autoload custom functions by name, not path, for zsh fpath compatibility
- **omz**: add fzf-tab to plugin list and require tmux for fzf-tab popup
- **omz**: move env.zsh content to zshrc and delete env.zsh
- **omz**: prevent tput errors: skip variables.zsh if not running interactively
- **omz**: use fd for faster repo search with "cdr"
- **bat**: create ~/.config directory if it does not exist to avoid bat install failure

## v3.1.0 (2026-03-22)

### Feature

- **omz**: add podman fzf helper dispatch and help functions

### Fix

- **omz**: fix podman helpers: inherit container user and robust zparseopts parsing
- **omz**: use _FP_CONTAINER_FORMAT for all podman fzf helpers and reload bindings
- **omz**: refactor podman fzf helpers for robust arg handling and output parsing
- **omz**: update podman fzf helpers to use ALT-I for inspect and fix PAGER handling

## v3.0.0 (2026-03-18)

### Feature

- add getRelease and move bat, fd, ripgrep, and fzf installs to default mode
- **omz**: add zsh completions for bat, fd, and ripgrep
- **omz**: use new getRelease tool to install bat, fd, fzf, and ripgrep by default
- **getRelease**: add unattended installer, completions, and doc cleanup
- **omz**: remove get_release zsh function in favor of getRelease golang cli
- **omz**: add cdr, ff, gundo, and rgf functions for repo navigation and fuzzy file search

## v2.14.1 (2026-03-16)

### Fix

- **nvim**: update lspconfig setup to use vim.lsp.config and vim.lsp.enable

## v2.14.0 (2026-03-08)

### Feature

- **omz**: add per-file fixup support with commit selection for included files to gcfuh

## v2.13.1 (2026-02-01)

### Fix

- **vim**: update pathogen.vim install URL to use GitHub raw link

## v2.13.0 (2026-01-31)

### Feature

- **omz**: add update_omz_all function to update Oh-My-Zsh core, plugins, and themes
- **omz**: improve update_git_mirrors_in_subdirs robustness and feedback
- **omz**: modernize podman fzf functions with zparseopts, multiselect, keybindings, and color preview
- **omz**: add multi-binary install loop to get_release and refresh menu after each install

### Fix

- **bat**: remove duplicate symlink for bat themes in configure script
- **bat**: ensure bat themes are built after configuration

### Refactor

- **omz**: improve gitrebaseall alias with better default branch detection and rebase conflict handling

## v2.12.2 (2026-01-02)

### Fix

- **omz**: correct file grouping by commit hash in gcfuh

## v2.12.1 (2026-01-02)

### Fix

- **omz**: update function references to use _commits_since_merge for completion scripts

## v2.12.0 (2026-01-02)

### Feature

- **fzf**: update fzf-git script with enhanced condition checks and user prompts
- **omz**: add git commit fixup helper(gcfuh) function with fzf-powered interactive selection
- **omz**: add fzf-tab plugin to full installs
- **omz**: add fzf functions for managing podman containers and images
- **omz**: convert git commit, log, rebase, and diff aliases to functions to support completions

### Fix

- **fzf**: remove _fzf completion because is generated dynamically by fzf.zsh

## v2.11.2 (2026-01-01)

### Fix

- **neovim**: remove checkbox position option and ensure latex rendering is disabled for render-markdown

## v2.11.1 (2025-12-29)

### Fix

- **git**: remove problematic Python installation check from git hooks

## v2.11.0 (2025-12-27)

### Feature

- **omz**: add completion functions for get_k8s_images and git_tag_semver commands
- **omz**: add several kubectl aliases for pod management, troubleshooting, and resource monitoring
- **omz**: add awk-based toCSV alias
- **omz**: enhance get_k8s_images with filtering, parsing, and richer output
- **omz**: move git_tag_semver to lazy autoload function and replace push argument with commit

### Refactor

- **omz**: convert git_pr_check, install_kubectl, & joincsv to lazy autoload functions

## v2.10.2 (2025-12-23)

### Fix

- **neovim**: enhance parser installation and configuration for treesitter

## v2.10.1 (2025-12-22)

### Fix

- **omz**: add completion function for decode_jwt command
- **fzf**: update key bindings and completion functions for improved usability
- **git**: update templateDir path to use home directory shortcut
- **git**: update Python interpreter and add skip-on-missing-config option to pre-commit git templates
- **nvim**: update markdown.nvim version from 7.* to 8.*
- **nvim**: update nvim-surround version from 2.* to 3.*
- **nvim**: update gitsigns version from 0.* to 1.*
- **nvim**: update conform.nvim version from 8.* to 9.*
- **nvim**: enable line wrapping in Neovim configuration

## v2.10.0 (2025-12-16)

### Feature

- **omz**: enhance get_release file listing and integrate install_it

### Fix

- **omz**: correct get_release variable assignment for version option
- **omz**: install_it should remove source file after successful installation

## v2.9.0 (2025-12-15)

### Feature

- **omz**: add decode_jwt script to decode JWT w/ human readable timestamps

## v2.8.0 (2025-12-08)

### Feature

- **tmux**: add tmux-resurrect plugin for session management

## v2.7.0 (2025-05-26)

### Feature

- **omz**: add setup for custom scripts and symlink to ~/bin
- **script**: add script to merge multiple Kubernetes config files

## v2.6.3 (2025-05-18)

### Fix

- **nvim**: update nvim-lspconfig version to 2.* and adjust config syntax to support mason-lspconfig v2

## v2.6.2 (2025-05-10)

### Fix

- **nvim**: update mason.nvim to version 2.* and adjust dependencies

## v2.6.1 (2025-02-16)

### Fix

- **omz**: DISABLE_MAGIC_FUNCTIONS to address incompatibility with autocomplete plugin

## v2.6.0 (2025-02-06)

### Feature

- **omz**: add get_k8s_images function to retrieve images from a Kubernetes cluster

## v2.5.2 (2025-01-06)

### Fix

- **nvim**: expand ~/ home directory for obsidian project path

## v2.5.1 (2025-01-05)

### Fix

- **nvim**: add obsidian plugin
- **nvim**: realign keymappings and add icons to which-key
- **nvim**: add bullets plugin for markdown
- **nvim**: add render markdown to auto complete
- **nvim**: add keymap for next/prev git hunks
- **nvim**: add keymap for TodoFzfLua
- **nvim**: correct spelling vim options
- **nvim**: stop using system clipboard for default register

## v2.5.0 (2025-01-02)

### Feature

- **nvim**: add neovim w/ lazy.nvim plugin manager and a few dozen plugins
- **fzf**: add fzf for fuzzy file finding and git integration
- **rg**: add ripgrep for improved multi-threaded GNU grep alternative
- **fd**: add fd for improved GNU find alternative
- **bat**: add bat for cli syntax highlighting
- **omz**: add completion to zsh autosuggest strategy

### Fix

- update dotfiles install script to handle case where package != command name
- **tmux**: stop setting default-terminal and set terminal-features instead
- **hooks**: update shebang to /usr/bin/bash and remove skip-on-missing-config option in git templates

## v2.4.2 (2024-12-27)

### Refactor

- **omz**: improve omz configure.sh logic for managing zsh completions

## v2.4.1 (2024-12-27)

### Fix

- **omz**: remove set -e from omz configure.sh now that some commands are expected to return non-zero exit codes

## v2.4.0 (2024-12-27)

### Feature

- **omz**: manage zsh completions by removing dead symlinks and ensuring existing completions are symlinked
- **omz**: add zsh autocompletion for decode_cert, get_release, and install_it functions

### Fix

- **omz**: remove non-existent --help option from usage message

## v2.3.0 (2024-12-26)

### Feature

- add decode_cert funtion to parse certificates with certigo

## v2.2.1 (2024-12-24)

### Fix

- **omz**: properly nest archive error handling inside archive conditional and generalize file listing

## v2.2.0 (2024-12-22)

### Feature

- **omz**: add get_release function to download GitHub releases with option for listing available versions
- **omz**: add install_it function for installing executables from ~/install to /usr/local/bin using install command
- **omz**: add option to suppress trailing newline in output to pprint function
- **omz**: allow escape squences like new line in pprint message parameter

### Refactor

- **omz**: properly quote header variables
- **omz**: move function docs from comments to runtime help message for countdown, log_cmd, log_cmd_d, and pprint

## v2.1.0 (2024-12-17)

### Feature

- **omz**: move countdown, log_cmd, & pprint to autoload functions
- **omz**: add warp directory plugin
- **omz**: update zshrc to current template
- **omz**: add colors: purple, pink, orange, and grey

### Fix

- **omz**: rename git-pr-check, git-tag-semver, and install-kubectl with underscores per posix standard

### Refactor

- **omz**: replace git_pr_check echo commands using tput with pprint

## v2.0.0 (2024-12-15)

### BREAKING CHANGE

- remove unused getsudohash function

### Feature

- **omz**: remove getsudohash because it is only useful if all sudo files are identical
- **omz**: add function to install/upgrade kubectl
- **omz**: add countdown timer function
- **omz**: add pprint function that supports color and text styling

## v1.7.1 (2024-08-31)

### Fix

- **tmux**: bind home & end keys with correct escape sequence

## v1.7.0 (2024-07-07)

### Feature

- **powershell**: add basic Oh-My-Posh PowerShell profile for dev container usage

## v1.6.0 (2024-07-07)

### Feature

- **omz**: add log-cmd function to log the stderr and stdout of a command

### Refactor

- **omz**: order functions alphabetically

## v1.5.1 (2024-06-28)

### Fix

- **omz**: adjust repo detection logic and add color & emojis to git-pr-check function

## v1.5.0 (2024-06-28)

### Feature

- **omz**: add git-pr-check function to list GitHub pull requests in child directories

## v1.4.0 (2024-06-16)

### Feature

- **omz**: create git-tag-semver function to handle semantic versioning

### Fix

- **omz**: use zsh friendly argument handling for joincsv & getsudohash

## v1.3.1 (2024-03-10)

### Fix

- **tmux**: rebind fingers-jump-key to avoid conflict with pain-control

## v1.3.0 (2024-03-09)

### Feature

- **tmux**: add tmux-logging plugin
- **tmux**: add tmux-pain-control plugin and remove redundant bindings
- **tmux**: change horizontal split keybinding from | to +
- **tmux**: add keybinding to toggle pane input synchronization

## v1.2.1 (2024-03-09)

### Fix

- **tmux**: enforce emacs bindings

## v1.2.0 (2024-03-08)

### Feature

- **git**: add git hook templates for pre-push & prepare-commit-msg

### Fix

- **git**: add -nT flags to ln command to prevent creating recursive symlink
- **git**: remove recursive symlink

## v1.1.0 (2024-02-05)

### Feature

- **git**: add hook templates for pre-commit framework

### Fix

- make plugin install for omz, tmux, & vim idempotent
- **git**: remove .vscode from global git ignore

## v1.0.0 (2024-02-05)
