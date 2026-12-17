# getRelease's cooldown guards the Tools it installs

bat, fd, fzf, ripgrep, delta, tmux-fingers and just are installed at their newest release, with no version or checksum recorded in this repo, so a bad upstream release could reach every machine. We decided to keep installing the newest release and to rely on getRelease's cooldown, which is 10 days by default and which the Installer leaves at that: getRelease installs no release younger than the cooldown, which leaves time for a bad release to be noticed and withdrawn.

## Considered Options

- **Record a release tag for each Tool and install that tag.** Every machine would get the same versions and each Tool upgrade would be a reviewed commit, but seven pins would need moving by hand, and a tag still trusts the files attached to its release.
- **Record a checksum for each release file.** It is the only option that stops a replaced file, but getRelease would have to accept a checksum from its caller, which is a change to getRelease and not to this repo.

## Consequences

- A Tool upgrade of these seven Tools stays outside the Checkout: `getRelease upgrade --all` moves them, and two machines can hold different versions.
- The cooldown does not cover getRelease's own install. Its Install step takes `releases/latest` and checks it against the checksum file of the same release, and the Configure step upgrades an old getRelease with `--cooldown 0`. getRelease is the maintainer's own project, so its releases are trusted as this repo is. The Configure step then has getRelease record itself in its history, by installing the release that runs once more through itself, so `getRelease upgrade --all` moves getRelease too from then on.
- The maintainer's own releases skip the cooldown on every machine, for the same reason: getRelease's Configure step adds `JakeTRogers` to `trustedOwners`. That covers rtm-cli, which is not one of the seven Tools above, Tool upgrades of getRelease itself, which this decision first put under the cooldown, and any other release of the maintainer's that a machine installs. Every other owner's releases keep the cooldown. `getRelease config set` replaces the whole list, so the Configure step reads it first and keeps the owners that were added on the machine by hand. A machine that excludes getRelease does not get the setting.
- The omz, tmux and vim plugins come from Git repositories with no releases to cool down, so this decision does not cover them. They are pinned to commits in pin files, and `just pins` applies the same 10-day wait when it offers a newer commit. tmux-fingers was one of those plugins. It is a binary with releases, and the script that the plugin downloaded it with took the first release GitHub listed, whatever the pin, with no cooldown and no checksum, so it became a Tool that getRelease installs.
