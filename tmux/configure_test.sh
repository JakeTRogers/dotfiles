#!/usr/bin/env bash
# Check the tmux Configure step: what it says of the plugins it brings to their
# pins.
#
#   bin/configure_test tmux

set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=bin/configure_harness.sh
source "${here%/*}/bin/configure_harness.sh"

###
# tmux: the line it prints for each pin
###
# The step names a plugin only when the run brought it to a new pin, as the
# omz Configure step does, so a Re-run with the same pins prints nothing. It
# runs from a stand-in Checkout whose one pin is the plugin fixture.
new_plugin_fixture
tmux_checkout="${work}/tmux_checkout"
mkdir -p "${tmux_checkout}/tmux" "${tmux_checkout}/bin"
: > "${tmux_checkout}/tmux/tmux.conf"
cp "${repo}/bin/pin_checkout" "${tmux_checkout}/bin/"

echo "example ${plugin_fixture} ${plugin_first}" > "${tmux_checkout}/tmux/pins"
new_home
checkout="${tmux_checkout}" configure tmux
check_output 'tmux says it brought a plugin to its pin on a first run' "🟢 example is now at its pin, ${plugin_first:0:7}"
checkout="${tmux_checkout}" configure tmux
check_output 'tmux says nothing of a plugin already at its pin' ''
echo "example ${plugin_fixture} ${plugin_second}" > "${tmux_checkout}/tmux/pins"
checkout="${tmux_checkout}" configure tmux
check_output 'tmux says it brought a plugin to a pin that moved' "🟢 example is now at its pin, ${plugin_second:0:7}"

finish_checks 'tmux Configure step'
