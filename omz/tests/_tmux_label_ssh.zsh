# covers: omz/zshrc tmux/tmux.conf
#
# _tmux_label_ssh stores the machine an ssh command line connects to in its
# tmux pane's @ssh_host, which tmux.conf names the window with while the pane
# runs ssh. zsh calls it as preexec with the line about to run, the third
# argument being the text that runs, and as precmd with nothing. tmux is a
# stand-in that prints the command it is given.
_tls_run() {  # _tls_run <snippet> [arg]...: what the snippet asks of tmux
  TMUX_PANE=%7 _isolated 'tmux() { print -r -- "tmux $*" }; '"$1" "${@:2}"
}
_tls_host() {  # _tls_host <line>: what tmux is asked when the line runs
  _tls_run '_tmux_label_ssh "$1" "$1" "$1"' "$1"
}
local tls_set='tmux set-option -p -t %7 @ssh_host'

expect "_tmux_label_ssh keeps a machine's name up to its first dot" \
  "$tls_set db01" "$(_tls_host 'ssh db01.example.com')"
expect "_tmux_label_ssh drops the user" \
  "$tls_set db01" "$(_tls_host 'ssh admin@db01.example.com')"
expect "_tmux_label_ssh skips options that take no value" \
  "$tls_set fedora" "$(_tls_host 'ssh -vvv -A fedora uptime')"
expect "_tmux_label_ssh skips the value in the next word of an option that takes one" \
  "$tls_set db01" "$(_tls_host 'ssh -p 2222 -i ~/.ssh/key admin@db01.example.com uptime')"
expect "_tmux_label_ssh skips a value in the same word as its option" \
  "$tls_set db01" "$(_tls_host 'ssh -p2222 -oBatchMode=yes db01')"
expect "_tmux_label_ssh skips the next word after a cluster that ends in an option taking a value" \
  "$tls_set db01" "$(_tls_host 'ssh -vp 2222 db01')"
expect "_tmux_label_ssh skips a quoted value" \
  "$tls_set db01" "$(_tls_host 'ssh -o "ProxyJump bastion.example.com" db01')"
expect "_tmux_label_ssh takes the word after -- as the destination" \
  "$tls_set db01" "$(_tls_host 'ssh -v -- db01')"
expect "_tmux_label_ssh reads an ssh:// destination without its port" \
  "$tls_set db01" "$(_tls_host 'ssh ssh://admin@db01.example.com:2222')"
expect "_tmux_label_ssh keeps an IPv4 address whole" \
  "$tls_set 192.0.2.10" "$(_tls_host 'ssh admin@192.0.2.10')"
expect "_tmux_label_ssh keeps an IPv6 address whole" \
  "$tls_set 2001:db8::1" "$(_tls_host 'ssh ssh://[2001:db8::1]:22')"
expect "_tmux_label_ssh reads past assignments and precommand modifiers" \
  "$tls_set db01" "$(_tls_host 'TERM=xterm-256color command ssh db01')"
expect "_tmux_label_ssh reads the text that runs, where aliases are expanded" \
  "$tls_set db01" "$(_tls_run '_tmux_label_ssh "s db01" "ssh db01" "ssh db01"')"
expect "_tmux_label_ssh stores nothing for a line that is not ssh" '' "$(_tls_host 'git push')"
expect "_tmux_label_ssh stores nothing for ssh without a destination" '' "$(_tls_host 'ssh -V && ls')"
expect "_tmux_label_ssh clears the name at the next prompt" \
  $'tmux set-option -p -t %7 @ssh_host db01\ntmux set-option -pu -t %7 @ssh_host' \
  "$(_tls_run '_tmux_label_ssh x x "ssh db01"; _tmux_label_ssh; _tmux_label_ssh')"
expect "_tmux_label_ssh asks nothing of tmux outside it" '' \
  "$(_tls_run 'unset TMUX_PANE; _tmux_label_ssh x x "ssh db01"')"
expect "_tmux_label_ssh leaves only the name it stored behind" '_tmux_ssh_host' \
  "$(TMUX_PANE=%7 _leak_diff 'tmux() { : }; _tmux_label_ssh x x "ssh db01"')"
