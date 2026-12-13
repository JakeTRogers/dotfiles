# shellcheck shell=bash
# The reader of the Tool list, tools.list at the top of the Checkout, which
# names every Tool the Installer sets up. install.sh and bin/dotfiles source
# this file, call read_tool_list once, and then ask about Tools by name. It
# uses only bash builtins, so it works on a machine with nothing installed.

# The Tools in the order the Tool list names them, then each Tool's command,
# Install mode, repository and needs by its name
declare -ga _tool_names=()
declare -gA _tool_command=() _tool_mode=() _tool_repo=() _tool_needs=()

# read_tool_list FILE reads the Tool list from FILE, which tools.list itself
# describes. The functions below answer from what it read. When it cannot use
# the list, it prints the reason and returns 1.
read_tool_list() {
  local file="${1}" line=0 name command mode repo needs need problem
  local -a needed

  _tool_names=()
  _tool_command=()
  _tool_mode=()
  _tool_repo=()
  _tool_needs=()
  if [[ ! -f "${file}" || ! -r "${file}" ]]; then
    echo "🔴 cannot read the Tool list ${file}" >&2
    return 1
  fi
  while read -r name command mode repo needs || [[ -n "${name}" ]]; do
    line=$((line + 1))
    if [[ -z "${name}" || "${name}" == '#'* ]]; then
      continue
    fi
    problem=''
    read -r -a needed <<< "${needs}"
    if [[ -z "${needs}" ]]; then
      problem='a Tool needs five columns: name, command, mode, repo and needs'
    elif [[ -n "${_tool_mode[${name}]:-}" ]]; then
      problem="${name} is listed twice"
    elif [[ "${mode}" != minimal && "${mode}" != full ]]; then
      problem="${name} has the mode ${mode}, which is not minimal or full"
    elif [[ "${repo}" != - && ! "${repo}" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then
      problem="${name} names the repository ${repo}, which is not owner/repo"
    elif [[ "${repo}" != - && "${command}" == - ]]; then
      problem="${name} names a repository but no command that shows it is installed"
    elif [[ "${needs}" != - ]]; then
      for need in "${needed[@]%:full}"; do
        if [[ -z "${_tool_mode[${need}]:-}" ]]; then
          problem="${name} needs ${need}, which is not a Tool listed above it"
          break
        fi
      done
    fi
    if [[ -n "${problem}" ]]; then
      echo "🔴 ${file} line ${line}: ${problem}" >&2
      return 1
    fi
    if [[ "${command}" == - ]]; then
      command=''
    fi
    if [[ "${repo}" == - ]]; then
      repo=''
    fi
    if [[ "${needs}" == - ]]; then
      needed=()
    fi
    _tool_names+=("${name}")
    _tool_command[${name}]="${command}"
    _tool_mode[${name}]="${mode}"
    _tool_repo[${name}]="${repo}"
    _tool_needs[${name}]="${needed[*]}"
  done < "${file}"
}

# list_tools MODE prints the Tools that the Install mode MODE, minimal or
# full, includes: one per line, in the order the Installer runs them
list_tools() {
  local mode="${1}" name

  for name in "${_tool_names[@]}"; do
    if [[ "${mode}" == full || "${_tool_mode[${name}]}" == minimal ]]; then
      printf '%s\n' "${name}"
    fi
  done
}

# require_tool NAME succeeds when the Tool list names the Tool NAME. When it
# does not, it prints that, with the names the Tool list holds, and returns 1.
require_tool() {
  if [[ -z "${1}" || -z "${_tool_mode[${1}]:-}" ]]; then
    echo "🔴 '${1}' is not a Tool. The Tool list names: ${_tool_names[*]}" >&2
    return 1
  fi
}

# tool_command NAME prints the command that shows the Tool NAME is installed,
# or an empty line for a Tool with no Install step
tool_command() {
  printf '%s\n' "${_tool_command[${1}]}"
}

# tool_repo NAME prints the GitHub repository, as owner/repo, whose release
# getRelease installs as the Install step of the Tool NAME, or an empty line
# for a Tool that getRelease does not install
tool_repo() {
  printf '%s\n' "${_tool_repo[${1}]}"
}

# tool_needs NAME MODE prints the Tools that the Tool NAME needs in the Install
# mode MODE, separated by spaces, or an empty line for a Tool that needs none
tool_needs() {
  local mode="${2}" need
  local -a listed needed=()

  read -r -a listed <<< "${_tool_needs[${1}]}"
  for need in "${listed[@]}"; do
    if [[ "${mode}" == full || "${need}" != *:full ]]; then
      needed+=("${need%:full}")
    fi
  done
  printf '%s\n' "${needed[*]}"
}
