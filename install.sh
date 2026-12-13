#!/usr/bin/env bash

set -euo pipefail

###
# The Installer: runs each Tool's Install step and Configure step
###

# The arguments are this machine's Machine choices to save and then run. One
# may be the Install mode: full for Full mode on Workstations, or minimal for
# Minimal mode on Dev containers and Lab servers. --exclude <tool> adds an
# Exclusion, a Tool the machine leaves out of its Install mode, and
# --include <tool> removes one; both may be repeated. With no argument the run
# applies what is saved. Anything else is refused here, before the run changes
# the machine.
usage='usage: ./install.sh [minimal|full] [--exclude <tool>]... [--include <tool>]...'
chosen_mode=''
# Each --exclude and --include in the order given: what it does, exclude or
# include, and the name it was given
changes=()
changed_tools=()
while [ "$#" -gt 0 ]; do
  case "${1}" in
    minimal | full)
      if [ -n "${chosen_mode}" ]; then
        printf '%s\n' "🔴 more than one Install mode: ${chosen_mode} and ${1}" "${usage}" >&2
        exit 2
      fi
      chosen_mode="${1}"
      ;;
    --exclude | --include)
      if [ "$#" -lt 2 ]; then
        printf '%s\n' "🔴 ${1} needs the name of a Tool" "${usage}" >&2
        exit 2
      fi
      changes+=("${1#--}")
      changed_tools+=("${2}")
      shift
      ;;
    *)
      printf '%s\n' "🔴 unknown argument: ${1}" "${usage}" >&2
      exit 2
      ;;
  esac
  shift
done

# The Checkout is the directory this script is in, wherever the run is started
# from. CDPATH is emptied so that cd goes to that directory and prints nothing.
DOTFILES_LOCATION="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
export DOTFILES_LOCATION

###
# The Install mode of this run: the one the argument chose, or else the one in
# the Machine choices. A machine that has saved none runs Minimal mode, as a
# new Dev container does.
###
source "${DOTFILES_LOCATION}/bin/machine_choices.sh"
choices_file="${XDG_CONFIG_HOME:-${HOME}/.config}/dotfiles/choices"
read_machine_choices "${choices_file}"
if [ -n "${chosen_mode}" ]; then
  mode="${chosen_mode}"
elif ! mode="$(machine_choice mode)"; then
  mode='minimal'
elif [ "${mode}" != 'minimal' ] && [ "${mode}" != 'full' ]; then
  printf '%s\n' "🔴 ${choices_file} has the mode '${mode}', which is not minimal or full" \
    'Correct it there, or save one with ./install.sh minimal or ./install.sh full' >&2
  exit 1
fi

# Each Tool's own scripts read INSTALL_MODE: 'full' in Full mode, and empty in
# Minimal mode
if [ "${mode}" = 'full' ]; then
  export INSTALL_MODE='full'
else
  export INSTALL_MODE=''
fi

# create elevate variable to use sudo if needed
if [ "${EUID}" -eq 0 ]; then
  elevate=''
else
  elevate='sudo'
fi
export elevate

# Some Tools install into ~/.local/bin, which may not be on PATH until zsh
# runs, so add it for this run's post-install checks
export PATH="${HOME}/.local/bin:${PATH}"

###
# The Tools of this run: those the Install mode includes, in the order the
# Tool list, tools.list, names them, without the machine's Exclusions
###
source "${DOTFILES_LOCATION}/bin/tool_list.sh"
read_tool_list "${DOTFILES_LOCATION}/tools.list"
mapfile -t every_tool < <(list_tools)

# The Exclusions are the saved ones, changed by each --exclude and --include.
# A name the Tool list does not hold is refused wherever it comes from: it
# would be an Exclusion that never applies, as a mistyped noevim would be on a
# machine that then gets neovim.
exclusions=()
declare -A is_excluded=()
read -r -a saved_exclusions <<< "$(machine_choice exclude || true)"
for tool in "${saved_exclusions[@]}"; do
  if ! is_tool "${tool}"; then
    printf '%s\n' "🔴 ${choices_file} excludes '${tool}', which is not a Tool. The Tool list names: ${every_tool[*]}" \
      'Correct it there' >&2
    exit 1
  fi
  if [ -z "${is_excluded[${tool}]:-}" ]; then
    exclusions+=("${tool}")
    is_excluded[${tool}]='yes'
  fi
done
for i in "${!changes[@]}"; do
  tool="${changed_tools[${i}]}"
  if ! is_tool "${tool}"; then
    echo "🔴 '${tool}' is not a Tool. The Tool list names: ${every_tool[*]}" >&2
    exit 2
  fi
  if [ "${changes[${i}]}" = 'exclude' ] && [ -z "${is_excluded[${tool}]:-}" ]; then
    exclusions+=("${tool}")
    is_excluded[${tool}]='yes'
  elif [ "${changes[${i}]}" = 'include' ] && [ -n "${is_excluded[${tool}]:-}" ]; then
    kept=()
    for excluded in "${exclusions[@]}"; do
      if [ "${excluded}" != "${tool}" ]; then
        kept+=("${excluded}")
      fi
    done
    exclusions=("${kept[@]}")
    unset "is_excluded[${tool}]"
  fi
done

mapfile -t tools < <(list_tools "${mode}")

# A Tool this run includes cannot need one of its Exclusions, since the run
# would stop halfway at the Tool with the unmet need. The one case that works
# is an Exclusion whose command is already on the machine, as when the OS
# image provides git. A Tool with no command can never show that. Neither can
# omz, whose command is a zsh function and never on PATH: a machine that
# excludes omz excludes the Tools that need it too. A need for a Tool outside
# the Install mode is not checked: that Tool is not part of the run, whether
# it is an Exclusion or not.
declare -A in_mode=()
for tool in "${tools[@]}"; do
  in_mode[${tool}]='yes'
done
unmet=()
for tool in "${tools[@]}"; do
  if [ -n "${is_excluded[${tool}]:-}" ]; then
    continue
  fi
  read -r -a needs <<< "$(tool_needs "${tool}" "${mode}")"
  for need in "${needs[@]}"; do
    if [ -z "${is_excluded[${need}]:-}" ] || [ -z "${in_mode[${need}]:-}" ]; then
      continue
    fi
    need_command="$(tool_command "${need}")"
    if [ -z "${need_command}" ]; then
      unmet+=("🔴 ${tool} needs ${need}, which is excluded on this machine and has no command that could show it is installed")
    elif ! command -v "${need_command}" > /dev/null 2>&1; then
      unmet+=("🔴 ${tool} needs ${need}, which is excluded on this machine, and its command ${need_command} is not on PATH")
    fi
  done
done
if [ "${#unmet[@]}" -gt 0 ]; then
  printf '%s\n' "${unmet[@]}" \
    'Exclude each Tool that needs an Exclusion too, or remove the Exclusion with --include' >&2
  exit 1
fi

# Save the chosen Machine choices only now, after every check that can refuse
# the run, so that a refused run changes nothing. They are saved before the
# Tools run, so a bare ./install.sh finishes a run that stopped at a failing
# Tool.
if [ -n "${chosen_mode}" ]; then
  save_machine_choice mode "${mode}"
  echo "🟢 Saved ${mode^} mode to the Machine choices in ${choices_file}"
fi
if [ "${#changes[@]}" -gt 0 ]; then
  save_machine_choice exclude "${exclusions[*]}"
  echo "🟢 Saved the Exclusions to the Machine choices in ${choices_file}: ${exclusions[*]:-none}"
fi

# The OS packages of the run's Tools go in first, in one package manager call,
# so that a first run does not start the package manager, and on apt refresh
# its index, once per Tool. When that call fails, as when the machine's
# repositories lack one of them, each Tool installs its own below, one call
# each as before, which names the Tool that fails.
included=()
for tool in "${tools[@]}"; do
  if [ -z "${is_excluded[${tool}]:-}" ]; then
    included+=("${tool}")
  fi
done
if ! "${DOTFILES_LOCATION}/bin/dotfiles" --packages "${included[@]}"; then
  echo '⚠️ the package manager could not install the OS packages of this run together, so each Tool installs its own'
fi

# An Exclusion gets neither its Install step nor its Configure step, and
# nothing of it is removed: a Tool that an earlier run installed stays as it
# is. One for a Tool outside the Install mode has no effect on this run.
applied_exclusions=()
for tool in "${tools[@]}"; do
  if [ -n "${is_excluded[${tool}]:-}" ]; then
    echo "⏭️ ${tool} is excluded on this machine"
    applied_exclusions+=("${tool}")
  else
    "${DOTFILES_LOCATION}/bin/dotfiles" "${tool}"
  fi
done

###
# Record what this run applied: the Checkout's commit, the Install mode, and
# the Exclusions among that Install mode's Tools. omz/checkout_reminder.zsh
# compares the commit with the Checkout at shell start, and names the command
# to run again. bin/smoke_verify leaves out the checks of the Exclusions.
###
if commit="$(git -C "${DOTFILES_LOCATION}" rev-parse HEAD 2> /dev/null)"; then
  state_dir="${XDG_STATE_HOME:-${HOME}/.local/state}/dotfiles"
  mkdir -p "${state_dir}"
  printf 'commit=%s\nmode=%s\nexclude=%s\n' "${commit}" "${mode}" "${applied_exclusions[*]}" > "${state_dir}/installed"
fi

echo "🟢 the Installer finished"
