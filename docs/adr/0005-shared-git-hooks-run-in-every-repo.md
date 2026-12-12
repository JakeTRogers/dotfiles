# The shared Git hooks run pre-commit in every repo

The Shared Git config points `core.hooksPath` at one set of hooks, which run pre-commit for any repo that has a `.pre-commit-config.yaml`. A commit in such a repo therefore runs the hooks that repo's config names, without `pre-commit install` ever being run there. We decided to keep this: every repo gets its checks with no setup on any machine or in any Dev container, and the maintainer commits only in repos they trust.

## Considered Options

- **Run a repo's hooks only after allowing that repo once.** Committing in an unknown repo would then run none of its code, but every repo on every machine and in every new Dev container would need the extra step, which is the setup the shared hooks exist to remove.

## Consequences

- Committing or pushing in a repo runs whatever its `.pre-commit-config.yaml` names, `language: system` hooks included. Cloning or reading a repo runs nothing.
- `git commit --no-verify` skips the `pre-commit` and `commit-msg` hooks but not `prepare-commit-msg`.
- Anyone who uses this repo and does commit in repos they do not trust should unset `core.hooksPath` there, or remove it from the Shared Git config.
