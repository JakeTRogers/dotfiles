# Without a terminal type there is nothing to set. A zsh that is not
# interactive gets the variables too: the gresign and gwtland commands in
# omz/scripts source this file for the functions they run.
[[ -z "$TERM" ]] && return

# Colours and text attributes for the omz functions and pprint: bg<Colour> and
# fg<Colour> for each colour below, and tx<Attribute> for each attribute. Each
# is exported and read-only, so a nested shell inherits it and sets none.
#
# tput costs a fork and a program start for each of the 36, about a quarter
# of a first shell's start. So on a terminal with 256 colours or more, zsh
# builds them itself: its prompt colours give the bytes tput gives there, and
# $terminfo holds the attributes. A terminal with fewer colours, such as the
# Linux console, still asks tput, so its values stay as they were. Each tput
# call names the terminal type, since a startup file can set TERM without
# exporting it. A terminal that lacks a capability, as TERM=dumb lacks them
# all, gets no variable for it and runs no tput.
zmodload zsh/terminfo
() {
  emulate -L zsh
  # Each colour's name and its number in the 256-colour palette
  local -a colours=(
    Black 0 Red 1 Green 2 Yellow 3 Blue 4 Magenta 5 Cyan 6 White 7
    Purple 99 Pink 171 Orange 172 DkGrey 237 Grey 243 LtGrey 249
  )
  # Each attribute's name and its terminfo capability: bold, half-bright,
  # underline and its end, reverse, standout and its end, reset
  local -a attributes=(
    Bold bold Half dim Underline smul EndUnder rmul
    Reverse rev Standout smso EndStand rmso Reset sgr0
  )
  local -i many_colours=$(( ${terminfo[colors]:-0} >= 256 ))
  local name number prefix capability escape value
  for name number in $colours; do
    for prefix capability escape in bg setab K fg setaf F; do
      [[ -v $prefix$name || -z ${terminfo[$capability]} ]] && continue
      if (( many_colours )); then
        print -v value -P "%$escape{$number}"
      else
        value=$(tput -T "$TERM" $capability $number) || continue
      fi
      typeset -grx "$prefix$name=$value"
    done
  done
  for name capability in $attributes; do
    [[ -v tx$name || -z ${terminfo[$capability]} ]] && continue
    if (( many_colours )); then
      value=${terminfo[$capability]}
    else
      value=$(tput -T "$TERM" $capability) || continue
    fi
    typeset -grx "tx$name=$value"
  done
}

# podman fzf-helper (fp*) table formats, consumed by the autoloaded fp* functions
(( ${+_FP_CONTAINER_FORMAT} )) || typeset -gr _FP_CONTAINER_FORMAT=$'{{.ID}}\t{{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'
(( ${+_FP_IMAGE_FORMAT} ))     || typeset -gr _FP_IMAGE_FORMAT=$'{{.ID}}\t{{.Repository}}:{{.Tag}}\t{{.CreatedSince}}\t{{.Size}}'
