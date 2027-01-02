# dotfiles

An installer and shared configuration that give every Linux machine and Dev container the same shell and development setup.

## Language

### Installing

**Installer**:
The single entry point that sets up every Tool included in the chosen Install mode.
_Avoid_: setup script, bootstrap

**Checkout**:
The copy of this repo on a machine, which the Installer runs from.
_Avoid_: clone, dotfiles directory

**Install mode**:
How much the Installer sets up: Minimal mode or Full mode. It is chosen per machine, not inferred from where the Installer runs.
_Avoid_: profile, environment, target

**Minimal mode**:
The default Install mode, which sets up the core set of Tools.
_Avoid_: standard, default install, dev container mode

**Full mode**:
The Install mode that sets up every Tool, including those Minimal mode leaves out or leaves unconfigured.
_Avoid_: workstation mode, full install

**Tool**:
One program or configuration set that the Installer sets up as a unit, such as git, omz or neovim.
_Avoid_: package, module, component

**Tool list**:
The one list of every Tool the Installer sets up, which gives each Tool's Install mode and the Tools it needs.
_Avoid_: registry, manifest, tools file

**Exclusion**:
A Tool that a machine leaves out of its Install mode. The Installer skips it and removes nothing.
_Avoid_: skip, disabled Tool, opt-out

**Machine choices**:
A machine's saved Install mode and Exclusions, which every Installer run applies. A machine with none runs Minimal mode with no Exclusions.
_Avoid_: profile, settings, config file

**Install step**:
Putting a Tool's program on the machine.
_Avoid_: setup

**Configure step**:
Applying this repo's settings and plugins to a Tool.
_Avoid_: setup, linking

**Re-run**:
Running the Installer again on a machine to apply a newer Checkout.
_Avoid_: upgrade, update, reinstall

**Tool upgrade**:
Moving an installed Tool to a newer version.
_Avoid_: update, upgrade (on its own)

### Environments

**Dev container**:
A development container built by the VS Code Dev Containers extension, which runs the Installer in it only when its home directory is new.
_Avoid_: devcontainer, container

**Home volume**:
Storage mounted over a Dev container's home directory so that it survives a Rebuild.
_Avoid_: persistent home, home mount

**Rebuild**:
Replacing a Dev container with a new one built from its image, which discards everything outside its Home volume.
_Avoid_: recreate, restart

**Host**:
The machine a Dev container runs on, whose Git identity is copied into the container.
_Avoid_: parent, local machine

**Workstation**:
A machine chosen to run Full mode, such as a laptop, a desktop or a jump server.
_Avoid_: machine, fleet

**Lab server**:
A lab machine, physical or virtual, that runs Minimal mode, such as a hypervisor or one of the virtual machines it runs.
_Avoid_: lab VM, fleet

### Git

**Shared Git config**:
The Git settings this repo tracks and applies the same way on every machine.
_Avoid_: global config, gitconfig

**Git identity**:
A machine's own Git user name, email and signing key, kept outside this repo.
_Avoid_: user config, personal config

**Git host**:
The site a repository is on, which its remotes name: `github.com`, a GitHub Enterprise Cloud `*.ghe.com` tenant, or another such as `gitlab.com`.
_Avoid_: host (on its own, which is a **Dev container**'s **Host**), server, instance, domain

**Branch base**:
The commit where a feature branch left the default branch.
_Avoid_: merge base, base commit

**Rewrite boundary**:
The newest commit that history rewriting leaves alone: the Branch base on a feature branch, the newest tag on the default branch, or none before the first tag, when the whole history may be rewritten.
_Avoid_: scope boundary, gcfuh scope boundary, branch base (when the newest tag is meant)

**Start branch**:
The local branch that a worktree's branch was created from. Unlike the **Branch base**, it is a branch, not a commit, and need not be the default branch.
_Avoid_: base branch, parent branch, target branch

**Land**:
Finishing a linked worktree by putting its branch's commits on the **Start branch** or keeping them as a branch of their own, then removing the worktree.
_Avoid_: ship, merge

**Fixup**:
A commit that corrects an earlier commit on the same branch, its target, and names that target in a subject that starts with fixup!, amend! or squash!. It stays a commit of its own until it is folded.
_Avoid_: autosquash commit

**Fold**:
Making each **Fixup** part of its target while the branch is rewritten. A **Fixup** whose target is not among the rewritten commits stays a commit of its own.
_Avoid_: autosquash (as a verb), meld

**Ship**:
Taking a finished branch through signing, its pull request, opened if it has none and updated if the branch has outgrown it, and that pull request's checks and merge, to its version tag.
_Avoid_: land (what gwtland does with a worktree's branch)

### GitHub

**Label set**:
A named group of GitHub labels, such as the triage labels, with the one color and description each label has in every repository.
_Avoid_: profile, label profile, palette, theme

### Agents

**Global instructions**:
The one set of rules that every coding agent session loads, in every repo.
_Avoid_: CLAUDE.md, custom instructions, agent instructions

**Agent shell**:
A shell that a coding agent runs commands in, set up so that the commits made there are unsigned. Not every shell an agent uses is one.
_Avoid_: AI shell, agent terminal
