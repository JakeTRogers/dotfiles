# dotfiles

This repo manages my dotfiles and works nicely with the VS Code Dev Containers extension. It handles the installation and, where applicable, configuration of:

- [Curl](https://github.com/curl/curl)
- [findutils](https://www.gnu.org/software/findutils/) - `find`, which the omz and bat Tools need
- [Git](https://git-scm.com/)
  - [gitconfig](https://git-scm.com/book/en/v2/Customizing-Git-Git-Configuration) - shared settings, linked to `~/.config/git/config`; your identity lives in a per-machine `~/.gitconfig` (see [Git identity](#git-identity))
  - [.gitignore_global](https://git-scm.com/docs/gitignore)
  - [pre-commit hooks template](https://pre-commit.com/) - copied into new repositories so repo-local hook installs cannot modify the shared template
  - A `post-merge` hook in the same template: after a pull on the default branch of a commitizen repo, it names `czt` when the version in `.cz.yaml` or `pyproject.toml` (its `[tool.commitizen]` table, or `[project]` with the `uv` or `pep621` provider) has no tag on that branch yet; `ghm` shows that line after the rest of its output
  - A `pre-push` hook in the same template: before the repo's own pre-push hooks run, it refuses a push that would send a commit of yours that `gresign` has yet to sign, or a conflict marker, and names each one. It checks only commits that are on no remote yet, as far as the repo knows: a new branch pushed from a repo with no remote-tracking branch, such as a mirror clone, has its whole history checked. `git push --no-verify` skips it, and the repo's own hooks with it
  - A `post-checkout` hook in the same template: on a new linked worktree whose branch has no upstream, as Copilot CLI and a plain `git worktree add` create them, it sets the branch of the checkout the worktree was added from as that upstream, when that branch is at the same commit and the command gave the new branch no other start point, such as `main` in `git worktree add -b <new> <path> main`, so that `gwtland` lands the worktree there with no argument, unless that is the default branch, which `gwtland` has to be given. It prints a line saying so, which names `git branch --unset-upstream` to undo it; a first plain `git push` from such a branch fails until `git push -u origin HEAD`. It changes nothing on any other checkout, clone or worktree, never fails one, and runs nothing from the repo
- [GnuPG](https://gnupg.org/)
  - [gpg-agent.conf](https://gnupg.org/documentation/manuals/gnupg/Invoking-GPG_002dAGENT.html)
- [Less](https://github.com/gwsw/less)
- [tree](https://oldmanprogrammer.net/source.php?dir=projects/tree) - lists a directory as a tree, which the previews of fzf's ALT-C directory picker and of Tab completion show
- [Vim](https://www.vim.org/) - configured in Full mode only; Minimal mode installs the package without configuration
  - [.vimrc](https://github.com/vim/vim/blob/master/runtime/vimrc_example.vim)
  - [Pathogen Plugin Manager](https://github.com/tpope/vim-pathogen) - pathogen and all plugins are pinned to specific commits in [vim/pins](vim/pins) to reduce supply chain risk; plugins no longer listed there are automatically removed
    - [ctrlp.vim](https://github.com/ctrlpvim/ctrlp.vim)
    - [nerdtree](https://github.com/preservim/nerdtree)
    - [numbers.vim](https://github.com/myusuf3/numbers.vim)
    - [tabular](https://github.com/godlygeek/tabular)
    - [tlib_vim](https://github.com/tomtom/tlib_vim)
    - [vim-airline-themes](https://github.com/vim-airline/vim-airline-themes)
    - [vim-airline](https://github.com/vim-airline/vim-airline)
    - [vim-colors-solarized](https://github.com/altercation/vim-colors-solarized)
    - [vim-polyglot](https://github.com/sheerun/vim-polyglot)
    - [vim-surround](https://github.com/tpope/vim-surround)
- [zsh](https://www.zsh.org/)
  - [zshrc](https://github.com/ohmyzsh/ohmyzsh/blob/master/templates/zshrc.zsh-template)
  - [Oh My Zsh](https://ohmyz.sh/) - Oh My Zsh, powerlevel10k and the plugins Oh My Zsh does not ship are pinned to specific commits in [omz/pins](omz/pins) to reduce supply chain risk, and Oh My Zsh's own update reminder is off
    - [powerlevel10k](https://github.com/romkatv/powerlevel10k)
      - Patched gitstatusd that reads repos with relative worktrees, on x86_64 (see [omz/gitstatusd/](omz/gitstatusd/))
    - [zsh-autosuggestions](https://github.com/zsh-users/zsh-autosuggestions)
    - [zsh-syntax-highlighting](https://github.com/zsh-users/zsh-syntax-highlighting)
    - Built-in plugins: colored-man-pages, colorize, git, gpg-agent, ssh-agent (loaded only when there is a forwarded agent or a `~/.ssh` directory; it adds no key at shell start, so a key is added when ssh first uses it if `~/.ssh/config` sets `AddKeysToAgent yes`, or else by running `ssh-add`), tmux (loaded only when tmux is installed), wd (loaded the first time `wd` runs)
    - Custom functions and completions (see [omz/](omz/))
- [bat](https://github.com/sharkdp/bat) - A cat clone with syntax highlighting
  - Custom Tokyo Night theme
  - bat refuses a theme cache that an older bat built, so after a Tool upgrade of bat, such as `getRelease upgrade --all`, the next zsh to start rebuilds the cache in the background
- [fd](https://github.com/sharkdp/fd) - A simple, fast and user-friendly alternative to find
  - Lists the files that fzf, CTRL-T, ALT-C and `ff` pick from, leaving out what `.gitignore` names
- [fzf](https://github.com/junegunn/fzf) - A command-line fuzzy finder
  - [fzf-git.sh](https://github.com/junegunn/fzf-git.sh) - Git integration for fzf, pinned to a specific commit in [fzf/pins](fzf/pins) to reduce supply chain risk
  - [fzf-tab](https://github.com/Aloxaf/fzf-tab) - fzf integration for zsh tab completion
  - Every picker, Tab completion included, has the Tokyo Night colors of bat and delta
  - Every picker but Tab completion has fzf's full style inside a rounded frame, with lines between its sections, and the pickers here list their keys in a footer
  - The fzf-git pickers and `gcfuh` wrap the long lines of a preview, and `ALT-W` turns that off and on
  - Completing a Git branch, tag or commit previews it, as does completing a file, a directory, a process, a systemd unit or an environment variable (see [omz/README.md](omz/README.md#completions))
  - `<` and `>` move between the groups of a Tab completion list
- [getRelease](https://github.com/JakeTRogers/getRelease) - A tool to download the latest release of a binary from GitHub
  - getRelease, bat, fd, fzf, ripgrep and delta (and tmux-fingers, just and rtm-cli, in Full mode) install into `~/.local/bin` without sudo, so a Dev container whose home directory is a Home volume keeps them after a Rebuild. On a machine where getRelease installed binaries elsewhere, such as `/usr/local/bin`, each run moves them into `~/.local/bin` and removes the old copies, with sudo only for those in `/usr/local/bin`, so `sudo <tool>` no longer finds them (see [ADR 0001](docs/adr/0001-getrelease-tools-install-in-home.md))
  - getRelease installs no release younger than its cooldown, 10 days by default, except the maintainer's own: each run adds `JakeTRogers` to its `trustedOwners`, unless it is there already, and keeps the other owners (see [ADR 0004](docs/adr/0004-getrelease-cooldown-guards-tool-binaries.md))
  - A copy from the OS package manager, such as the bat that Fedora installs along with git, stays as it is, and the Installer still adds its own in `~/.local/bin`, which zsh finds first. The run that adds it prints one line that names the other copy. To keep only the OS package, make the Tool an Exclusion
- [ripgrep](https://github.com/BurntSushi/ripgrep) - A line-oriented search tool
- [delta](https://github.com/dandavison/delta) - A syntax-highlighting pager for `git diff`, `git show`, `git log -p`, `git add -p`, `git blame` and `git grep`
  - Linked to `delta.gitconfig` next to the XDG git config, which [git/gitconfig](git/gitconfig) includes when the file exists, so a machine without the link keeps `less -F -X` as its pager. It uses the same Tokyo Night theme as bat
  - The diff previews in `gcfuh`, fzf-git and Tab completion render through delta where it is installed
  - [delta/gitconfig](delta/gitconfig) styles it in Tokyo Night colors. `n` and `N` jump through long output, `rgd` shows ripgrep matches through delta, and `delta_toggle` switches line numbers, side-by-side or the `+`/`-` markers for one shell
  - File names and line numbers are links that open in VS Code. Konsole opens them once its profile allows escape sequences for links and lists `vscode://` among the allowed link formats
- [jq](https://jqlang.org/) - A command-line JSON processor, which the agents Tool needs
- agents - one set of global instructions for coding agents, in [agents/instructions.md](agents/instructions.md)
  - Copied to [Claude Code](https://code.claude.com/docs/en/memory)'s `~/.claude/CLAUDE.md` and to [Copilot](https://docs.github.com/en/copilot/how-tos/copilot-cli/add-custom-instructions)'s `~/.copilot/copilot-instructions.md`, which the Copilot CLI and VS Code both read. They are copies, not links, so they also work in a Dev container that bind mounts the Host's `~/.claude` and `~/.copilot`. Edit `agents/instructions.md` and run `install.sh` again to change them. Each run overwrites a copy that still starts with the "Managed by dotfiles" line, and replaces a link left by an earlier version; anything else already at either path, another symlink included, is left alone, with a warning
  - [Claude Code worktree hooks](agents/hooks/), copied to `~/.claude/hooks/dotfiles/` and merged into `~/.claude/settings.json` with your own hooks kept, so each worktree Claude Code creates (`claude --worktree`, the `EnterWorktree` tool, subagents with `isolation: worktree`) lands at `<repo root>/.worktrees/<name>` on a new branch `<name>` from the current HEAD, tracking the branch it started from. Removing one keeps it, with its branch, while it has uncommitted or untracked changes, and deletes its branch only once that branch is merged into the branch it started from; otherwise the branch is kept and named
  - A Claude Code SessionStart hook, copied and merged the same way, that puts the omz functions directory back on `fpath` for every command the Bash tool runs. That tool sources a snapshot of the shell that keeps each omz function as an autoload stub but drops `fpath`, so without the hook every omz function, `gwtland` included, fails with "function definition file not found". The hook appends one line, guarded to change nothing outside zsh, to the file Claude Code names in `CLAUDE_ENV_FILE`, and writes nothing when `$ZSH_CUSTOM/functions` does not exist, as in a Dev container without the omz Tool
  - A Claude Code PreToolUse hook, copied and merged the same way, that refuses `gh issue view` and `gh pr view` with `--comments` and without `--json` before the Bash tool runs them. When its output is not a terminal, `gh` then prints only the comments, without the title or body, so an agent could take a ticket as read without having seen it. The refusal gives Claude the `--json` command to run instead. A command that only mentions this one goes through, and so does every command when `jq` is missing or the hook fails
  - The same hook for Copilot, copied to `~/.copilot/hooks/dotfiles/` and registered in `~/.copilot/hooks/dotfiles.json`, or under `$COPILOT_HOME/hooks/` when that is set. [Copilot](https://docs.github.com/en/copilot/reference/hooks-reference) CLI reads every `.json` file in that directory, as do VS Code's Copilot sessions, so your own files there and Copilot's `settings.json` are left alone. Both files are copied even when `jq` is missing or `~/.claude/settings.json` is not valid JSON
  - [A `/pr` command for Claude Code](agents/commands/pr.md), copied to `~/.claude/commands/pr.md`, that runs the `pr` skill of the [jtr plugin](https://github.com/JakeTRogers/my-awesome-copilot). The plugin's other skills answer to their bare name, but Claude Code runs this one only as `/jtr:pr`. A `/pr` command of your own there is left alone, with a warning
  - [Claude Code settings](agents/claude_settings.json) that every machine shares, merged into the same `~/.claude/settings.json`: the default model, an effort level and compact window for each model, the theme, auto memory off, Remote Control on, unused skills off, no attribution or session links in commits and pull requests, a Go build cache that worktrees share, and the `gh pr` commands that run without a prompt, which leave out merge and close. A new model needs an entry of its own there
    - Each run sets these keys to the values in this repo, so a change made to one with `/model`, `/effort`, `/autocompact`, `/theme` or `/config` lasts only until the next run. To keep it, change `agents/claude_settings.json`
    - Every other key is kept, and so are your own permission rules and any `env` variable you already set
  - Unsigned commits for Claude Code, through `commit.gpgsign=false` as a `GIT_CONFIG_COUNT` pair in the same file's `env`, since its Bash tool does not keep what zshrc exports. The pair goes after any `GIT_CONFIG_*` pairs already there, and `env` is left alone when one of them sets `commit.gpgsign`

This repo also includes a [PowerShell profile for Linux](powershell/profile_linux.ps1), which is not installed by `install.sh`.

## Full mode only

The following are only installed in Full mode:

- [Neovim](https://neovim.io/)
  - [lazy.nvim](https://github.com/folke/lazy.nvim) - Plugin manager
  - Plugins including LSP support, fuzzy finding, git integration, markdown rendering, [and more](neovim/)
- [Tmux](https://github.com/tmux/tmux/wiki)
  - A bare `tmux` runs Oh My Zsh's tmux plugin, which attaches to a running session and starts one only when none is running; `tmux new` starts another
  - Each window is named after its active pane: the repository it is in, `repo/worktree` in a linked worktree, or else the directory's own name (`~` at home), then `:program` while something other than a shell runs, as in `dotfiles:nvim`. While ssh runs, it is `ssh:<machine>`, the name of the machine it connects to, cut at its first dot. zsh's hooks store the repository and the machine in the pane's options, and `automatic-rename-format` in `tmux.conf` reads them; `prefix + ,` still gives a window a fixed name
  - [.tmux.conf](https://github.com/tmux/tmux/blob/master/example_tmux.conf)
  - [Tmux Plugin Manager](https://github.com/tmux-plugins/tpm) - tpm and all plugins are pinned to specific commits in [tmux/pins](tmux/pins) to reduce supply chain risk. The Installer fetches them and tpm only loads them, so a plugin moves only when its pin does: `prefix + I` finds every plugin in place and fetches nothing, and `prefix + U` fails on each one, since a pinned directory has no branch and no remote to pull from. The exception is a plugin named in `tmux.conf` without a line in `tmux/pins`, which `prefix + I` would fetch from its default branch
    - [dracula/tmux-dracula](https://draculatheme.com/tmux) - Draws the status bar, with git, CPU usage and the time, recolored in the Tokyo Night colors of bat, delta and fzf through its `@dracula-colors` option
    - [tmux-logging](https://github.com/tmux-plugins/tmux-logging)
    - [tmux-pain-control](https://github.com/tmux-plugins/tmux-pain-control)
    - [tmux-resurrect](https://github.com/tmux-plugins/tmux-resurrect)
    - [tmux-sensible](https://github.com/tmux-plugins/tmux-sensible)
    - [tmux-yank](https://github.com/tmux-plugins/tmux-yank)
- [tmux-fingers](https://github.com/Morantron/tmux-fingers) - Copies text from the screen of a tmux pane with a short hint (`prefix + F`), or moves the cursor to it (`prefix + G`)
  - Installed by getRelease into `~/.local/bin`, not by tpm. `tmux.conf` runs its `load-config` command, which makes both bindings, and starts without them on a machine that has no tmux-fingers
- Vim configuration - `.vimrc` symlink, pathogen, and plugins (Minimal mode installs the vim package only)
- [just](https://github.com/casey/just) - A command runner for project-specific recipes, installed by getRelease into `~/.local/bin`
  - Its upstream zsh completion completes recipe names from the nearest `justfile`
- [rtm-cli](https://github.com/JakeTRogers/rtm-cli) - `rtm`, a command-line client for Remember The Milk, installed by getRelease into `~/.local/bin`
  - Its repository is private, so it installs only on a machine that is signed in to GitHub (see [Installation](#installation))
  - Its zsh completion asks `rtm` itself for the commands and flags to offer

## Installation

The installation process is handled by the `install.sh` script. It has 2 Install modes:

- `./install.sh minimal` - with the `minimal` argument, it runs Minimal mode, intended for Dev containers and Lab servers, including:
  - curl, findutils, less, tree, git, gpg, vim, zsh, omz, getRelease, bat, fd, fzf, ripgrep, delta, jq, agents
- `./install.sh full` - with the `full` argument, it runs Full mode, intended for Workstations (laptops, desktops and jump servers), adding:
  - neovim, tmux (tmux.conf, TPM, plugins), tmux-fingers, vim configuration (vimrc, pathogen, plugins), just, rtm-cli
  - On the RHEL 9 and 10 families, such as Rocky Linux 9 and 10, the repositories enabled by default have no neovim package, so Full mode stops at neovim's Install step. Leave neovim out there as an Exclusion: `./install.sh full --exclude neovim`
  - tmux-fingers has no release file for Linux on arm64, so Full mode stops at its Install step there. Leave it out the same way: `./install.sh full --exclude tmux-fingers`
  - rtm-cli's repository is private, and the Installer does not sign in to GitHub, so on a machine that can't read it, such as a new Workstation, Full mode stops at its Install step. It is the last Tool, so every other one is set up by then. Run `gh auth login`, then a bare `./install.sh` to finish. On a machine that will never be signed in, leave it out: `./install.sh full --exclude rtm-cli`

The Installer installs OS packages with apt, microdnf, yum or zypper, whichever it finds first. The oldest supported release of the RHEL family is 9.

Either argument also saves the Install mode as the machine's Machine choices, in `${XDG_CONFIG_HOME:-~/.config}/dotfiles/choices`, and `./install.sh` without arguments applies what is saved. So on a machine that saved Full mode, a bare `./install.sh` runs Full mode, and going back to Minimal mode takes an explicit `./install.sh minimal`. A machine with no Machine choices, such as a new Dev container, runs Minimal mode on a bare `./install.sh` and saves none. A Workstation set up before Machine choices existed has none either, until it next runs `./install.sh full`.

The choices file is not tracked in this repo. It holds one `key=value` pair per line, such as `mode=full` and `exclude=neovim tmux tmux-fingers`, and may be edited by hand: the Installer keeps every line it does not change. A saved mode other than `minimal` or `full` stops a bare `./install.sh` before anything on the machine changes, with a message that names the file.

Any other argument is refused with a usage line, before anything on the machine changes. `install.sh` finds the Checkout from its own location, so it can be started from any directory, as in `~/dotfiles/install.sh full`.

The Installer reads its Tools from one list, [tools.list](tools.list), and runs them in the order the list names them. For each Tool the list holds its name, the command that shows it is installed, the Install mode that includes it, the GitHub repository getRelease installs it from when it is one of those, and the Tools it needs. A Tool that getRelease installs counts as installed only when its command is in `~/.local/bin`, and any other Tool when its command is on `PATH`. The needs are checked when a machine excludes a Tool, as described next.

A machine can leave Tools out of its Install mode, as a jump server that runs Full mode without neovim and tmux does. tmux-fingers needs tmux, so it is left out too:

```sh
./install.sh full --exclude neovim --exclude tmux --exclude tmux-fingers
```

- `--exclude <tool>` adds an Exclusion and `--include <tool>` removes one. Both may be repeated, and given with or without `full` or `minimal`. The Installer saves the Exclusions in the choices file, as `exclude=neovim tmux tmux-fingers`, and every later `./install.sh` applies them.
- For each Exclusion among the Tools of its Install mode, a run leaves out the Tool's Install step and its Configure step and prints `⏭️ neovim is excluded on this machine`. An Exclusion for a Tool outside the Install mode, such as neovim in Minimal mode, is saved and has no other effect.
- An Exclusion removes nothing. A Tool that an earlier run installed stays installed and configured, and the Installer only names it as excluded.
- A name that is not in the Tool list, on the command line or in the choices file, stops the run before anything on the machine changes, with the valid names listed.
- Before it changes anything, the Installer also refuses a run in which a Tool it includes needs an Exclusion, and names both Tools: `./install.sh --exclude getRelease` is refused on a new machine because bat, among others, needs getRelease. Exclude the Tools that need it too. The run is allowed when the Exclusion's command is already on the machine, anywhere on `PATH`, as when the OS image provides git. omz has no command on `PATH` that could show this, so a machine that excludes omz excludes fzf too.
- A machine that excludes getRelease but brings its own must have that one install into `~/.local/bin`, with `getRelease config set installDir '~/.local/bin'`. Otherwise the run stops at the first Tool that getRelease puts elsewhere.
- `just tool <name>` installs and configures one Tool even when it is an Exclusion, since it asks for that Tool by name.
- A new Dev container has no Machine choices, because the Dev Containers extension cannot pass arguments to `install.sh`, so its first build has no Exclusions. Run `./install.sh --exclude <tool>` in it by hand; a Home volume then keeps the choice.

Changes to this repo reach a machine only when `install.sh` runs again. Each run records the commit it applied, its Install mode and the Exclusions it applied in `~/.local/state/dotfiles/installed`. While the Checkout is on its default branch, a new zsh prints one line with the command to run when the Checkout is behind origin, `dotup`, or when it has changed since `install.sh` last ran, `dotup --no-pull`. On a machine without Machine choices that command names `full` after a Full mode run. It checks origin with a background fetch at most once a day.

`dotup` is the Re-run from any directory, in zsh. It pulls the Checkout with `git pull --ff-only` when the Checkout is on its default branch with no local changes, and says it left the pull out anywhere else, so it also applies a branch with work in progress. It then runs `install.sh` with the arguments it is given, so a bare `dotup` applies the Machine choices, and when the Installer succeeds it replaces the shell with a new zsh, which reads the new config. `--no-pull` and `--no-reload` leave out the pull and the reload.

> [!NOTE]
> You should fork this repo and adjust it to your needs before running the script.
> The Installer replaces a file that is already at a path it links, such as `~/.zshrc`, `~/.p10k.zsh`, `~/.tmux.conf`, `~/.gitignore_global` or `~/.gnupg/gpg-agent.conf`, and keeps no copy. The exceptions are `~/.config/git/config` and a `~/.config/bat` that is not a symlink, each of which it leaves alone with a warning; bat then runs without this repo's settings and theme until that directory is removed and the Installer runs again.
> In the file bash reads at login, which is `~/.bash_profile` or `~/.bash_login` where one exists and `~/.profile` otherwise, it writes only the lines between `# >>> dotfiles zsh >>>` and `# <<< dotfiles zsh <<<`, which start zsh at login where the login shell could not be changed, and the lines between `# >>> dotfiles agent shell >>>` and `# <<< dotfiles agent shell <<<`, which give an Agent shell in bash or sh its settings, and keeps every other line of the file.

## Git identity

Shared Git settings live in [git/gitconfig](git/gitconfig), which is linked to `~/.config/git/config`. That file sets `commit.gpgsign = true`, so every commit is signed, except in an Agent shell, which turns signing off through `GIT_CONFIG_COUNT`: Claude Code's Bash tool gets it from the agents Tool's `env` in `~/.claude/settings.json`, and a shell started with `AI_AGENT` set from [zsh/agent_shell.sh](zsh/agent_shell.sh), which zsh sources from [omz/zshrc](omz/zshrc), and bash and sh from the file they read at login. VS Code Copilot runs its commands in bash, which gets the setting from that login file. `gresign` signs those commits later, and the shared `pre-push` hook refuses to push one that is still unsigned. The file contains no identity. Each machine keeps its own identity in `~/.gitconfig`, which is not tracked in this repo:

```ini
[user]
  name = Your Name
  email = you@example.com
  signingkey = <gpg key id>
```

Git reads both files, and `~/.gitconfig` takes precedence. In a Dev container, the VS Code Dev Containers extension copies the Host's `~/.gitconfig` into the Dev container and forwards your GPG keys. This repo then links the shared settings. As a result, your identity and signing key reach the Dev container without a bind mount and without changes to the project's `devcontainer.json`.

The extension copies only `~/.gitconfig` itself and ignores `[include]` directives, so keep the identity directly in that file. Changes reach a Dev container only at its next Rebuild.

## Plugin pins

Each plugin repository a Configure step fetches is pinned to a commit in a pin file: a file named `pins` next to that Tool's `configure.sh`, such as [vim/pins](vim/pins) or [omz/pins](omz/pins). A pin file holds one line per repository and nothing else: a name, the repository URL and the full commit id, separated by spaces. The Configure step brings each directory to its commit with [bin/pin_checkout](bin/pin_checkout), which fails when anything else arrives, so the Installer applies only commits that were recorded here. [omz/pins](omz/pins) also holds Oh My Zsh itself, which the omz Install step brings to its commit the same way, in place of running Oh My Zsh's installer.

The pins are moved by hand, with two recipes:

- `just pins` lists every pin. For each one that is behind its repository's default branch, it prints the old and new commits, the commits in between, a compare link and the releases published in between.
- `just pins-move` prints the same report and rewrites the pin files to the newer commits. It changes nothing else: read the diff, follow the links, then commit it. The next Installer run brings a machine to the new pins.

Both work on every pin, or only on the ones named, as in `just pins-move nerdtree tabular`. They offer only commits that have been on the default branch for at least 10 days, the wait [.github/dependabot.yml](.github/dependabot.yml) gives Actions and getRelease gives releases; `--cooldown <days>` changes it, as in `just pins --cooldown 0`. The age is read from the dates the commits carry, so it is a wait for others to notice a bad commit, not a guard against an upstream that forges dates. The tool needs only `git`, and looks the releases up with `gh` when it is installed and signed in. It keeps the history it fetches, without the files, under `~/.cache/dotfiles/pins`, and runs nothing from it.

## credit

- [https://github.com/benmatselby/dotfiles](https://github.com/benmatselby/dotfiles)
