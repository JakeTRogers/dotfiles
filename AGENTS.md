# dotfiles

## Tools

- Tool scripts read three variables that `install.sh` exports: `DOTFILES_LOCATION` (the Checkout's path), `INSTALL_MODE` (`full`, or empty for Minimal mode) and `elevate` (`sudo`, or empty when root). Set all three to run one Tool: `DOTFILES_LOCATION="$PWD" INSTALL_MODE=full elevate=sudo ./bin/dotfiles <tool>`; the getRelease Tools (bat, delta, fd, fzf, ripgrep, and tmux-fingers, just and rtm-cli in Full mode) also need `~/.local/bin` on `PATH`, as `install.sh` sets, to find `getRelease`. `just tool <tool>` sets all of this.
- To add a Tool: give it a line in `tools.list`, the one list of Tools that `install.sh` and `bin/dotfiles` read, whose header explains the columns, and list it in `README.md`. For a Tool that getRelease installs, that line, naming its GitHub repository, is its whole Install step.
- Read `omz/CONVENTIONS.md` before adding or changing an omz function, completion, alias or test: the `cheatsheet-audit` and `zsh-function-test` hooks enforce most of it.

## Checks

- `pre-commit run --all-files` runs every check, the same as the Lint workflow. It needs `zsh` installed.
- `just lint-ci` runs them in a container like the Lint workflow's runner, which has an older zsh than a Workstation and no GPG key. It takes about two minutes, but returns at once on files that passed in the last 24 hours, in this or any other worktree or clone: report the line it prints as the result. Run it before you hand over a change to a script, a hook or a test.
- `bin/installer_test` runs `install.sh` and `bin/dotfiles` against stand-in Tools under a throwaway `HOME`, so it is safe on a Workstation. Add a check there first for a change to the Installer's arguments, the Machine choices, the reading of the Tool list or the package manager commands.
- `bin/configure_test` runs Tools' own Configure steps under a throwaway `HOME` that already holds files, with a stand-in for `$elevate`, so it is safe on a Workstation. Each Tool's checks are in `<tool>/configure_test.sh`, and `bin/configure_test <tool>` runs only those. Add a check to the Tool's own file first for a change to what its Configure step writes, replaces or deletes in the home directory. For a Tool without that file, create it as the header of `bin/configure_harness.sh` describes. The agents Tool's checks are in `agents/test.sh` instead.
- Run the Installer only in a throwaway container or VM, e.g. `podman run --rm -it -v "$PWD:/dotfiles:Z" -w /dotfiles ubuntu:26.04`, prepared with the bootstrap step in `.github/workflows/smoke.yml`. On a Workstation it runs sudo and rewrites config in the home directory. After `./install.sh`, verify the install with `sh bin/smoke_verify`, the Minimal mode checks CI runs; after `./install.sh full`, run `sh bin/smoke_verify full` for the Full mode checks, which CI does not run. To check one Tool's Configure step, run it with `HOME` set to a temp directory instead.
- The Workstation enforces SELinux: give every podman bind mount `:Z`, and when a script runs the container itself, wrap podman with `--security-opt label=disable`. Mount a fresh `git clone` instead of the Checkout when the image's git is older than 2.48, which rejects the Checkout's `extensions.relativeWorktrees`.
- Git hooks inherit `GIT_DIR`, `GIT_INDEX_FILE` and similar variables, so a test that a hook runs must drop them before running git in a temp repo, or it acts on this repo instead. A bash test sources `bin/test_harness.sh` first, which starts it again with a clean environment and no terminal; any other runs `unset $(git rev-parse --local-env-vars)` itself.

## Pins

- A Tool pins the plugin repositories its Configure step fetches in `<tool>/pins`: one `name url commit` line each, with the full commit id, and nothing else in the file. The Configure step brings each directory to its pin with `bin/pin_checkout`, as `vim/configure.sh` does. `omz/pins` also holds Oh My Zsh itself, which `omz/install.sh` brings to its pin.
- `just pins` lists the pins that are behind, and `just pins-move` rewrites the pin files to the newer commits, for every pin or the ones named. Both fetch from the network. The maintainer reads the diff `just pins-move` leaves before it is committed.

## Commits

- Conventional Commits, checked by the commitizen `commit-msg` hook. The scope is the Tool (`fix(omz):`), or the area for files outside a Tool (`ci(hooks):`, `build(vscode):`).
- `CHANGELOG.md` and the version in `.cz.yaml` are written only by `cz bump`, which the maintainer runs. A PR with `feat` or `fix` commits fails the Version Bump Check until then.

## Agent skills

### Issue tracker

Issues and specs live in GitHub Issues, managed with the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

The five default labels: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`, which also says what evidence a ticket about the Global instructions needs before `ready-for-agent`.

### Domain docs

Terms such as Tool, Install mode and Workstation are defined in `GLOSSARY.md`, and decisions are recorded in `docs/adr/`, both at the repo root (single context). See `docs/agents/domain.md`.
