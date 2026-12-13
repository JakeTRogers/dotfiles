# shellcheck shell=bash
# The reader and writer of a machine's Machine choices, which install.sh keeps
# in ${XDG_CONFIG_HOME:-~/.config}/dotfiles/choices. The file holds one
# key=value pair per line, as the record install.sh writes of each run does:
# mode=full is the Install mode. It is written by install.sh and may be edited
# by hand, so every line this file does not change is kept as it is.
# install.sh sources this file, calls read_machine_choices once, and then asks
# for a choice, or saves one, by its key. It uses only bash builtins and
# mkdir, so it works on a machine with nothing installed.

# The file read_machine_choices was given, and each saved choice by its key
_machine_choices_file=''
declare -gA _machine_choices=()

# read_machine_choices FILE reads the Machine choices from FILE. A machine
# that has saved none has no FILE, which is not a failure. When FILE is there
# and cannot be read, it prints the reason and returns 1.
read_machine_choices() {
  local file="${1}" line

  _machine_choices_file="${file}"
  _machine_choices=()
  if [[ ! -e "${file}" ]]; then
    return 0
  fi
  if [[ ! -f "${file}" || ! -r "${file}" ]]; then
    echo "🔴 cannot read the Machine choices in ${file}" >&2
    return 1
  fi
  while IFS= read -r line || [[ -n "${line}" ]]; do
    # A comment or an empty line is no choice. Of two lines with one key, the
    # last is the choice.
    if [[ "${line}" == [!#=]*=* ]]; then
      _machine_choices[${line%%=*}]="${line#*=}"
    fi
  done < "${file}"
}

# machine_choice KEY prints the saved choice KEY, such as mode. It fails when
# the machine has saved none.
machine_choice() {
  [[ -n "${_machine_choices[${1}]+saved}" ]] || return 1
  printf '%s\n' "${_machine_choices[${1}]}"
}

# save_machine_choice KEY VALUE saves KEY=VALUE in the file
# read_machine_choices was given, which it creates when the machine has none.
# The line takes the place of the first one that holds KEY, any later line
# that holds KEY is dropped, and every other line is kept.
save_machine_choice() {
  local key="${1}" value="${2}" file="${_machine_choices_file}" line saved=''
  local -a lines=()

  if [[ -e "${file}" ]]; then
    while IFS= read -r line || [[ -n "${line}" ]]; do
      if [[ "${line}" != "${key}="* ]]; then
        lines+=("${line}")
      elif [[ -z "${saved}" ]]; then
        lines+=("${key}=${value}")
        saved='yes'
      fi
    done < "${file}"
  fi
  if [[ -z "${saved}" ]]; then
    lines+=("${key}=${value}")
  fi
  mkdir -p "${file%/*}" || return 1
  printf '%s\n' "${lines[@]}" > "${file}" || return 1
  _machine_choices[${key}]="${value}"
}
