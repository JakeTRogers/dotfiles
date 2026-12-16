# _use_color decides for every function that prints color whether it may.
# _isolated runs it with no terminal and _isolated_terminal on one.
_use_color_says() {  # _use_color_says <isolated runner> <call>: yes or no
  "$1" "$2 && print yes || print no" | tr -d '\r'
}
expect "_use_color says yes in a terminal" yes "$(_use_color_says _isolated_terminal _use_color)"
expect "_use_color says no with NO_COLOR" no "$(NO_COLOR=1 _use_color_says _isolated_terminal _use_color)"
expect "_use_color says yes when NO_COLOR is empty" yes "$(NO_COLOR='' _use_color_says _isolated_terminal _use_color)"
expect "_use_color says no in a dumb terminal" no "$(_use_color_says _isolated_terminal 'TERM=dumb; _use_color')"
expect "_use_color says no in a terminal of no known type" no "$(_use_color_says _isolated_terminal 'unset TERM; _use_color')"
expect "_use_color says no when stdout is no terminal" no "$(_use_color_says _isolated 'TERM=xterm-256color; _use_color')"
expect "_use_color --color says yes when stdout is no terminal" yes "$(_use_color_says _isolated '_use_color --color')"
expect "_use_color --color says no with NO_COLOR" no "$(NO_COLOR=1 _use_color_says _isolated '_use_color --color')"
expect "_use_color leaves no globals behind" '' "$(_leak_diff '_use_color; _use_color --color')"
