# Pins for Neovim's plugins

This repo does not record the commits of Neovim's plugins. Each machine keeps
the ones lazy.nvim last installed there, in its own
`~/.config/nvim/lazy-lock.json`, and `just pins` does not list them.

## Why this is out of scope

Neovim is used on three systems, and its plugins are upgraded a few times a
year. There is little drift between machines for pins to prevent.

It would also cost more than it does for vim, tmux and omz. `just pins` offers
the newest commit on a repository's default branch. 18 of the Neovim plugin
specs follow a version range instead, such as `3.*`, so a pin moved that way
could take a plugin past the range its config was written for. Moving them
safely would need `just pins` to learn each plugin's range, in code that only
Neovim uses.

Tracking `lazy-lock.json` without `just pins` was considered too. When
lazy.nvim installs a missing plugin, it rewrites the whole file from what that
machine has. A machine that had not caught up would put its older commits back
into the Checkout.

This is about Neovim only. The plugins of vim, tmux and omz stay pinned.

## Prior requests

- #293: "neovim: pin the plugins to commits, as the vim, tmux and omz plugins are"
