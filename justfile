# Recipes for working on this repo. Run `just` to list them.
#   https://just.systems/man/en/

# Every recipe runs from this directory, wherever `just` is started.
set shell := ["bash", "-euo", "pipefail", "-c"]

# List the recipes
default:
    @{{ just_executable() }} --list --unsorted

# Run every check, as the Lint workflow does
lint:
    pre-commit run --all-files

# Run every check in a throwaway container like the Lint workflow's runner
lint-ci:
    #!/usr/bin/env bash
    set -euo pipefail
    # The runner has an older zsh than a Workstation, no GPG key and no
    # terminal. Keep the image on the release ubuntu-latest stands for, and the
    # steps in line with .github/workflows/lint.yml. The packages after
    # python3-venv are ones the hooks use that the runner ships.
    #
    # The container gets a copy of the files as they are, uncommitted changes
    # included: no hook can then change this Checkout, and a linked worktree,
    # whose .git file points outside the mount, works too.
    copy="$(mktemp -d)"
    trap 'rm -rf -- "${copy}"' EXIT
    git ls-files -z --cached --others --exclude-standard --deduplicate |
      while IFS= read -r -d '' file; do
        if [ -e "${file}" ] || [ -L "${file}" ]; then printf '%s\0' "${file}"; fi
      done | tar --create --null --files-from=- | tar --extract --directory="${copy}"
    git -C "${copy}" init -q --template=
    git -C "${copy}" add --all
    podman run --rm --security-opt label=disable -v "${copy}:/dotfiles:Z" -w /dotfiles ubuntu:26.04 sh -c '
      apt-get update -qq
      DEBIAN_FRONTEND=noninteractive apt-get install -y -qq git zsh python3-venv \
        bsdextrautils curl jq shellcheck xz-utils > /dev/null
      python3 -m venv /tmp/pre-commit
      /tmp/pre-commit/bin/pip install -q -r .github/lint/requirements.txt
      /tmp/pre-commit/bin/pre-commit run --all-files --show-diff-on-failure' < /dev/null

# Run the zsh function checks, for every function or only the files named
test *files:
    zsh bin/zsh_function_test {{ files }}

# Run the agents Tool's checks, which change nothing on this machine
test-agents:
    agents/test.sh

# Run the Configure step checks, which change nothing on this machine, for every Tool or only the ones named
test-configure *tools:
    bin/configure_test {{ tools }}

# Run the plugin pin checks, which use local fixture repositories and no network
test-pins:
    bin/pins_test

# List the plugin pins that are behind, e.g. `just pins` or `just pins --cooldown 0 nerdtree`
pins *args:
    bin/pins list {{ args }}

# Rewrite the pin files to the newer commits, for every pin or the ones named, e.g. `just pins-move nerdtree`
pins-move *args:
    bin/pins move {{ args }}

# Run the Installer's checks, which change nothing on this machine
test-installer:
    bin/installer_test

# elevate is sudo, or empty when root, as install.sh sets it. Naming the Tool
# asks for it outright, so this runs one that is an Exclusion on this machine.
# Install and configure one Tool on this machine, e.g. `just tool bat`
tool name:
    PATH="$HOME/.local/bin:$PATH" DOTFILES_LOCATION="$PWD" INSTALL_MODE=full elevate="$([ "$EUID" -eq 0 ] || echo sudo)" ./bin/dotfiles {{ name }}

# Run the Installer in a throwaway container and verify it, e.g. `just smoke full`
smoke mode="" image="ubuntu:26.04":
    #!/usr/bin/env bash
    set -euo pipefail
    # The Workstation enforces SELinux, hence :Z and, since a script runs the
    # container, --security-opt label=disable. An image whose git is older
    # than 2.48 rejects this Checkout's relative worktrees, so mount a fresh
    # clone for one. Every image in the Smoke workflow has a newer git.
    # GETRELEASE_TOKEN, when set, is passed in to raise getRelease's GitHub API
    # rate limit, as the Smoke workflow does.
    podman run --rm --security-opt label=disable -v "$PWD:/dotfiles:Z" -w /dotfiles -e GETRELEASE_TOKEN {{ image }} sh -c '
      # Bootstrap, as in .github/workflows/smoke.yml, which says why it
      # installs nothing else
      if command -v apt-get > /dev/null; then
        apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq git ca-certificates
      elif command -v dnf > /dev/null; then
        dnf install -q -y git ca-certificates
      elif command -v microdnf > /dev/null; then
        microdnf install -y git ca-certificates
      elif command -v zypper > /dev/null; then
        zypper -nq install git ca-certificates
      fi
      ./install.sh {{ mode }} && sh bin/smoke_verify {{ mode }}'
