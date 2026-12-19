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

# Run every check in a throwaway container like the Lint workflow's runner, unless these files passed in the last day; `--force` runs them anyway
lint-ci *args:
    bin/lint_ci {{ args }}

# Run the zsh function checks, for every function or only the files named
test *files:
    zsh bin/zsh_function_test {{ files }}

# Run the agents Tool's checks, which change nothing on this machine
test-agents:
    agents/test.sh

# Run the Configure step checks, which change nothing on this machine, for every Tool or only the ones named
test-configure *tools:
    bin/configure_test {{ tools }}

# Run the checks of the shared pre-push hook, which use local repositories and throwaway keys
test-pre-push:
    git/pre_push_test.sh

# Run the checks of the shared post-checkout hook, which use throwaway repositories
test-post-checkout:
    git/post_checkout_test.sh

# Run the plugin pin checks, which use local fixture repositories and no network
test-pins:
    bin/pins_test

# List the plugin pins that are behind, e.g. `just pins` or `just pins --cooldown 0 nerdtree`
pins *args:
    bin/pins list {{ args }}

# Rewrite the pin files to the newer commits, for every pin or the ones named, e.g. `just pins-move nerdtree`
pins-move *args:
    bin/pins move {{ args }}

# Run the checks of lint-ci itself, which use a stand-in podman and start no container
test-lint-ci:
    bin/lint_ci_test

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
    # rate limit, as the Smoke workflow does. Full mode needs one that can read
    # rtm-cli's private repository:
    # GETRELEASE_TOKEN="$(gh auth token)" just smoke full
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
