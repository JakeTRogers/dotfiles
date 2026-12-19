# covers: bin/zsh_function_test
#
# The runner must start no test file on a terminal. A commit or push from a
# terminal hands its hooks that terminal, and a zsh that a check starts finds it
# as /dev/tty whatever its streams are: zshrc's nested Agent shell check hung a
# push forever so. The runner runs in a Checkout of its own, under script for a
# terminal, with a harness that says whether its test file can open /dev/tty.
local runner_dir="$sandbox/checkout"
mkdir -p "$runner_dir"/{bin,omz/{functions,tests}}
cp -- "$repo/bin/zsh_function_test" "$runner_dir/bin/"
print -r -- 'if { : > /dev/tty } 2>/dev/null; then print -r -- "  🔴 ${1:t} has a terminal"; exit 1; fi
print -r -- "  ✅ ${1:t} has no terminal"' > "$runner_dir/omz/tests/harness.zsh"
: > "$runner_dir/omz/tests/probe.zsh"

expect "the runner starts no test file on a terminal" '  ✅ probe.zsh has no terminal' \
  "$(SHELL=/bin/sh script -qec "zsh ${(qq)runner_dir}/bin/zsh_function_test" /dev/null < /dev/null |
    tr -d '\r' | grep -E '^  (✅|🔴) probe')"
