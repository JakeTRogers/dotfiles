# Each machine saves its Install mode and Exclusions

A jump server is a Workstation that should run Full mode without neovim, and the Installer could only run all of an Install mode. We decided that a machine may exclude any Tool from its Install mode, and that its Install mode and Exclusions are saved on the machine as its Machine choices, in an untracked file under `~/.config/dotfiles/`. Installer flags write that file (`./install.sh full --exclude neovim`), and every later Re-run is a bare `./install.sh` that applies it.

## Considered Options

- **Pass the choices as flags on every run.** Nothing is saved, but a Re-run typed from memory installs what the machine left out, as forgetting `full` already runs Minimal mode on a Workstation.
- **Track one file per hostname in the repo.** The choices are versioned, but every new machine needs a commit and its hostname lands in a public repo.
- **Allow Exclusions only for the Tools Full mode adds.** It needs no dependency rule, but Minimal mode stays all-or-nothing.
- **Remove an excluded Tool that an earlier run installed.** The machine would always match its choices, but every Tool would need a removal step across three package managers.
- **Leave out the Tools that need an excluded Tool, or check nothing.** The first drops more than the machine named, and the second fails halfway through a run.

## Consequences

- A machine with no Machine choices runs Minimal mode with no Exclusions, so a bare `./install.sh` in a new Dev container does what it did before. A Workstation set up before this decision has none either, and saves them the next time it runs `./install.sh full`.
- A bare `./install.sh` no longer always means Minimal mode: on a machine that saved Full mode it runs Full mode. Going back takes an explicit `./install.sh minimal`.
- An Exclusion skips both the Install step and the Configure step of a Tool, and removes nothing. A Tool that an earlier run installed stays installed and configured, and the Installer names it as excluded.
- Each Tool declares the Tools it needs. Before it changes anything, the Installer refuses a run in which an included Tool needs an excluded one, unless the excluded Tool's command is already on the machine, as when the OS image provides git.
- The Dev Containers extension runs its install command as a single file name, so it cannot pass flags. A new Dev container therefore has no Exclusions until `./install.sh --exclude` is run in it by hand, which a Home volume then keeps.
