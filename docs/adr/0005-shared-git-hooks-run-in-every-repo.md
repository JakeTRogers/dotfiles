# The shared Git hooks run pre-commit in every repo

The Shared Git config points `core.hooksPath` at one set of hooks, which run pre-commit for any repo that has a `.pre-commit-config.yaml`. A commit in such a repo therefore runs the hooks that repo's config names, without `pre-commit install` ever being run there. We decided to keep this: every repo gets its checks with no setup on any machine or in any Dev container, and the maintainer commits only in repos they trust.

## Considered Options

- **Run a repo's hooks only after allowing that repo once.** Committing in an unknown repo would then run none of its code, but every repo on every machine and in every new Dev container would need the extra step, which is the setup the shared hooks exist to remove.

## Consequences

- Committing or pushing in a repo runs whatever its `.pre-commit-config.yaml` names, `language: system` hooks included. Cloning or reading a repo runs nothing.
- The shared `pre-push` hook also runs two checks of its own in every repo, before pre-commit and whether or not the repo uses it. It refuses a push that would send a commit by the Git identity that `gresign` has yet to sign, since agents commit unsigned in every repo, or a conflict marker. It looks only at commits that neither the remote branch being pushed to nor a remote-tracking branch has, so a new branch from a repo without remote-tracking branches is checked in full.
- `git push --no-verify` skips both checks and the repo's own pre-push hooks, for that push. No setting turns off one of the checks, or allows a file that holds marker lines on purpose. A repo that sets `core.hooksPath` to a directory of its own runs neither check, and none of the other shared hooks.
- The shared `post-checkout` hook runs on every checkout, clone and new worktree in every repo, but acts only on a new linked worktree whose branch has no upstream, as Copilot CLI and a plain `git worktree add` create them. When the checkout the command ran from is in a worktree of the same repo, on another local branch at the same commit, and the command gave the new branch no other start point, as the new branch's reflog records it, it sets that branch as the new branch's upstream (`branch.<new>.remote=.`, `branch.<new>.merge=refs/heads/<start>`), for `gwtland` to land the worktree on, unless that is the default branch, which `gwtland` has to be given, and prints a line saying so. It changes nothing on any other checkout, clone or worktree, and always exits 0. It runs nothing from the repo, neither pre-commit nor the repo's own hooks, so cloning a repo still runs nothing of it.
- `git commit --no-verify` skips the `pre-commit` and `commit-msg` hooks but not `prepare-commit-msg`.
- Anyone who uses this repo and does commit in repos they do not trust should unset `core.hooksPath` there, or remove it from the Shared Git config.
