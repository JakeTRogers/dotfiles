<!-- Managed by dotfiles: edit agents/instructions.md there. install.sh overwrites copies that have this line. -->

# Global instructions

## Commits

The maintainer GPG-signs every commit, and history stays linear. Every commit you make is **unsigned**, and the maintainer's `gresign` signs them later. Agent shells commit unsigned on their own: Claude Code through its settings' `env`, others through the dotfiles zshrc. When `git config commit.gpgsign` reports `true`, pass `-c commit.gpgsign=false` to each git command that writes commits (`commit`, `rebase`, `cherry-pick`, `revert`).

- New changes: commit them yourself with the `conventional-commit` skill.
- A correction to a commit already on the branch: commit it as an unsigned fixup with the `fixup-plan` skill. Fixups of a worktree's own commits are folded before it lands, which `gwtland` does itself; leave the rest to `gresign`. After committing fixups outside a worktree, run `gresign --dry-run` directly, as a plain command (through `zsh -ic` only in a shell that has no `gresign`), and rework your own unsigned fixups until it returns 0, before telling the maintainer to run `gresign`.
- An amend or reword the maintainer asks for: amend the commit they name or, when they name none, the last one that is not a fixup, with a message from the `conventional-commit` skill. If the target is not `HEAD`, or in a worktree, commit an unsigned `amend!` fixup instead, since landing a rewritten copy of a commit that has already landed does not replace the original.
- Pushing, tags and pull requests belong to the maintainer: do one only when they ask for it. When they run `/pr`, they ask for the pull request and nothing else. When any other skill or workflow says to push, tag, open a pull request or make a merge commit, ask the maintainer first.
- After committing anything, finish by telling the maintainer to run `gresign` before pushing.

## Worktrees

Work in the current checkout unless the task needs a worktree. When it does:

- Create it at `<repo root>/.worktrees/<name>`, on a new branch that tracks the current branch: `git worktree add -b <name> --track <path> <current branch>`. Claude Code's worktree hooks do this for you. Give any subagent its absolute path.
- The branch is local scratch: commit there freely, unsigned.
- To land it, run `cd <worktree> && gwtland` as a command of its own. It rebases the branch onto the start branch, fast-forwards the start branch, then removes the worktree and deletes the branch. If it stops, follow its message. In a pipe, a subshell or `zsh -ic`, `gwtland`'s `cd` back to the start checkout is lost, and your shell stays in the deleted directory.

## Asking

Put each decision that is the maintainer's to make through the question tool, one decision per question:

- Make the recommended answer the first option, its label ending in "(Recommended)", and say in its description why you recommend it; set the tool's recommended flag where it has one.
- Offer only the alternatives you would argue for, and at least the strongest one you weighed; the tool's free-text answer covers the rest.
- Make each question stand on its own: name the decision and the context it depends on, since the dialog can hide what you wrote before it.
- Stop and wait for the answers before acting on them.
- When you cannot ask (no question tool, a failed call, or nobody to answer), do not decide yourself: put the question and your recommendation in your reply, change nothing that depends on it, and stop, unless a skill says to go ahead.

## GitHub

Read an issue with `gh issue view <n> --json number,title,body,labels,comments`, and a pull request with `gh pr view <n> --json number,title,body,comments,reviews`. Without `--json`, `gh` leaves out either the comments or the title and body.
