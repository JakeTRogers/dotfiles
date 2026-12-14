# covers: omz/variables.zsh
#
# variables.zsh sets the 36 colour and text attribute variables the functions
# and pprint read. On a terminal with 256 colours or more it must build them
# without tput, which costs a fork and a program start for each, and still give
# the bytes tput gives. A terminal with fewer colours keeps tput's answers, and
# one without a capability, such as TERM=dumb, gets no variable for it and runs
# no tput. Each probe sources the file in an interactive zsh with a tput first
# on PATH that logs each call to $vars_log before running the real one.
local vars_bin="$scratch/vars-bin" vars_log="$sandbox/tput.log"
mkdir -p "$vars_bin"
{
  print -r -- '#!/bin/sh'
  print -r -- 'echo "tput $*" >> "$VARS_LOG"'
  print -r -- "exec ${(q)commands[tput]} \"\$@\""
} > "$vars_bin/tput"
chmod +x "$vars_bin/tput"

local -a vars_names=(
  bg{Black,Red,Green,Yellow,Blue,Magenta,Cyan,White,Purple,Pink,Orange,DkGrey,Grey,LtGrey}
  fg{Black,Red,Green,Yellow,Blue,Magenta,Cyan,White,Purple,Pink,Orange,DkGrey,Grey,LtGrey}
  tx{Bold,Half,Underline,EndUnder,Reverse,Standout,EndStand,Reset}
)
# What tput gives for each name, in the same order, on the TERM named
_vars_tput() {  # _vars_tput <TERM>: one quoted value per line, or "unset" where tput fails
  local term=$1 n cap value
  local -a cmd
  local -A caps=(bg setab fg setaf)
  local -A attrs=(Bold bold Half dim Underline smul EndUnder rmul Reverse rev Standout smso EndStand rmso Reset sgr0)
  local -A numbers=(Black 0 Red 1 Green 2 Yellow 3 Blue 4 Magenta 5 Cyan 6 White 7 Purple 99 Pink 171 Orange 172 DkGrey 237 Grey 243 LtGrey 249)
  for n in $vars_names; do
    if [[ $n == tx* ]]; then cmd=(${attrs[${n#tx}]}); else cmd=(${caps[${n[1,2]}]} ${numbers[${n[3,-1]}]}); fi
    if value=$(TERM=$term command tput $cmd 2>/dev/null); then print -r -- ${(q+)value}; else print unset; fi
  done
}
local vars_source="source ${(q)repo}/omz/variables.zsh"
_vars_probe() {  # _vars_probe <TERM> <snippet> [NAME=value...]: its output after sourcing variables.zsh
  _vars_zsh "$1" "$vars_source; $2" "${@:3}"
}
_vars_zsh() {  # _vars_zsh <TERM> <snippet> [NAME=value...]: its output in an interactive zsh
  : > "$vars_log"
  ( cd -- "$scratch" &&
    env -i HOME="$scratch" TERM="$1" PATH="$vars_bin:/usr/bin:/bin" VARS_LOG="$vars_log" \
      "${@:3}" "${commands[zsh]}" -f -i -c "$2" 2>&1 < /dev/null )
}
local vars_each='local n; for n in '"$vars_names"'; do if [[ -v $n ]]; then print -r -- ${(q+)${(P)n}}; else print unset; fi; done'

expect "variables.zsh gives tput's values on a 256-colour terminal" \
  "$(_vars_tput xterm-256color)" "$(_vars_probe xterm-256color "$vars_each")"
# cat, not $(<file): under `zsh -n`, zsh 5.9 reads the file for real, with
# $vars_log unset, and the zsh-syntax hook fails. zsh 5.9.2 does not.
expect "variables.zsh runs no tput on a 256-colour terminal" '' "$(cat -- "$vars_log")"
expect "variables.zsh gives tput's values inside tmux" \
  "$(_vars_tput tmux-256color)" "$(_vars_probe tmux-256color "$vars_each")"
expect "variables.zsh exports each variable read-only" 'scalar-readonly-export scalar-readonly-export scalar-readonly-export' \
  "$(_vars_probe xterm-256color 'print -r -- ${(t)fgPurple} ${(t)bgOrange} ${(t)txReset}')"
expect "variables.zsh keeps the values a nested shell inherits" 'inherited' \
  "$(_vars_probe xterm-256color 'print -r -- $fgPurple' fgPurple=inherited)"
expect "variables.zsh leaves no variable behind but its own" '' \
  "$(_vars_zsh xterm-256color 'local -a before=(${(k)parameters}) after; '"$vars_source"'; after=(${(k)parameters})
    print -rl -- ${${after:|before}:#('"${(j:|:)vars_names}"'|_FP_CONTAINER_FORMAT|_FP_IMAGE_FORMAT|before|after)}')"

# A terminal with fewer colours gets what tput gives, as before: tput answers
# colours past its range with sequences of its own, which zsh does not copy.
expect "variables.zsh gives tput's values on an 8-colour terminal" \
  "$(_vars_tput xterm)" "$(_vars_probe xterm "$vars_each")"
expect "variables.zsh gives tput's values on the Linux console" \
  "$(_vars_tput linux)" "$(_vars_probe linux "$vars_each")"
# The probe's output includes stderr, so an error from tput fails this too.
expect "variables.zsh gives the same values, and no error, when TERM is not exported" \
  "$(_vars_tput linux)" "$(_vars_zsh linux "typeset +x TERM; $vars_source; $vars_each")"

# A terminal without colours gets no colour variable, and its attributes come
# from tput, which drops the delays terminfo writes into vt100's.
expect "variables.zsh gives tput's attributes on a terminal without colours" \
  "$(_vars_tput vt100)" "$(_vars_probe vt100 "$vars_each")"
expect "variables.zsh sets nothing and runs no tput under TERM=dumb" \
  "${(pj:\n:)${(@)vars_names/*/unset}}" "$(_vars_probe dumb "$vars_each")"
expect "variables.zsh runs no tput under TERM=dumb" '' "$(cat -- "$vars_log")"
