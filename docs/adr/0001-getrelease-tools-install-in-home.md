# getRelease Tools install into ~/.local/bin

A Dev container whose home directory is a Home volume runs the Installer only on its first build, so a Rebuild keeps every Configure step result but loses every Install step result outside the home directory. Losing fzf this way broke fzf-tab completion. We decided that getRelease, and every Tool it installs (fzf, bat, fd, ripgrep, delta), installs into `~/.local/bin` without sudo on every machine, so these Tools live in the Home volume and survive a Rebuild.

## Considered Options

- **Re-run the Installer from each project's `postCreateCommand`.** It repairs every Rebuild, but needs a setting in every project and makes each Rebuild as slow as an install.
- **Persist only the home state worth keeping.** Every Rebuild becomes a fresh install, but each kept item needs its own mount.
- **Install the Tools in each project's image.** This duplicates the Installer in every project.
- **Warn at shell start about missing Tools.** It names the problem without fixing it.

## Consequences

- Existing machines move too. Each Installer run moves every binary that getRelease recorded elsewhere, such as in `/usr/local/bin`, into `~/.local/bin` with `getRelease relocate` (getRelease 1.7.0 and later), removes the old copies, and then sets getRelease's `installDir` and `installCommand` to `~/.local/bin` without sudo. When relocate blocks a move, because a different file is already in `~/.local/bin` or a binary cannot be installed there, the Installer fails and both settings stay as they were, so the machine can still upgrade with sudo until a later run finishes the move.
- The Installer removes an old copy with sudo only in `/usr/local/bin`, where getRelease's earlier installs put binaries. The path of an old copy comes from getRelease's history, a file in the home directory, so a sudo delete anywhere else would let whatever can write that file have a file of its choice deleted as root. An old copy elsewhere that getRelease could not remove is left to the user, and the Installer fails until it is gone.
- A Tool that getRelease installs counts as installed only when its command is in `~/.local/bin`, because an OS package can bring the same command in unasked: on Fedora, git leads to bat through weak dependencies, and neovim recommends ripgrep. The Installer never removes or changes such a copy. It adds its own, which zsh finds first, and names the other one, so the machine holds two. A machine that should keep only the OS package makes the Tool an Exclusion. Installing OS packages without weak dependencies would not prevent this, since bat can arrive with the git that clones this repo, and it would leave out packages that are wanted, such as the `tree-sitter-cli` that the neovim config needs.
- Moved binaries are no longer on root's `PATH` or on other accounts' `PATH`, so `sudo <tool>` stops finding them.
- Tools from the OS package manager, such as tmux and vim, are still lost on a Rebuild. The shell works without them instead of failing: the editor falls back from nvim to vim to vi, and the tmux plugin loads only when tmux is installed.
- Configure step changes still reach a Dev container with a Home volume only when the Installer runs again. A reminder at shell start flags a Checkout that is behind origin, or that has moved since the Installer last ran.
