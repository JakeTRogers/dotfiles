#!/usr/bin/env bash
# Claude Code and Copilot PreToolUse hook for the Bash tool: refuse
# `gh issue view` and `gh pr view` with --comments and without --json.
#
# When its output is not a terminal, gh then prints only the comments. The title
# and body are left out, and with no comments it prints nothing and exits 0, so
# an agent can take a ticket as read without having seen it.
#
# Both agents send JSON on stdin with the command in `tool_input.command`, and
# both stop the command on exit status 2. The message names the command to run
# instead, and each agent reads it from a different place: Claude Code gives
# Claude the hook's stderr, and Copilot gives its model the JSON on stdout:
#   https://code.claude.com/docs/en/hooks#exit-code-2-behavior
#   https://docs.github.com/en/copilot/reference/hooks-reference
#
# The hook runs before every Bash command, so one without gh, view and -c in it
# never reaches jq. It must not stop a command because of its own failure, and
# Copilot stops one on any status but 0, so only a match exits 2: input that is
# not JSON, a missing jq and a jq error, whose own status may be 2, all exit 0.

input="$(cat)"
[[ "${input}" == *gh*view*-c* ]] || exit 0

# Drop the text that can mention the command without running it: heredoc bodies,
# one per line at a time, since a line can open several, then quoted strings
# (\x27 is a single quote) and comments. A command hidden in a quoted string goes
# with it, and is let through. Then split the rest into simple commands, and test
# each that starts with gh, after any shell keyword or variable assignment. The &
# of 2>&1 and the parentheses of $(...) would split a command before its flag, so
# first drop that & and move each $(...) command to a line of its own.
# shellcheck disable=SC2016
filter='
  def repeat_until_same(f): f as $new | if $new == . then . else $new | repeat_until_same(f) end;
  def flag($names): test("\\s(" + $names + ")(?![\\w-])");
  .tool_input.command
  | gsub("\\\\\n"; " ")
  | repeat_until_same(gsub("(?<!<)<<-?[ \\t]*[\\\\\"\\x27]?(?<tag>(?<=[\"\\x27])[^\"\\x27\\n]+|[^\\s;&|()<>\"\\x27]+)[\"\\x27]?(?<rest>[^\\n]*)\\n([^\\n]*\\n)*?\\t*\\k<tag>(?=\\n|$)"; .rest))
  | gsub("\\$\\x27(\\\\.|[^\\x27\\\\])*\\x27|\\x27[^\\x27]*\\x27|\"(\\\\.|[^\"\\\\])*\"|\\\\.|(?<![^\\s;&|()])#[^\\n]*"; "_")
  | gsub(">&"; ">")
  | repeat_until_same(gsub("\\$\\((?<inner>[^()]*)\\)(?<rest>[^;&|\\n]*)"; "_" + .rest + "\n" + .inner))
  | [splits("[;&|()`\\n]")
     | select(flag("--comments|-c(R\\S*)?") and (flag("--json") | not))
     | capture("^\\s*(([{!]|if|then|elif|else|while|until|do|time|command|\\w+=\\S*)\\s+)*gh\\s+(?<kind>issue|pr)\\s+((-R|--repo)[\\s=]\\s*\\S+\\s+)?view\\s")
     | .kind]
  | unique[]
  | {issue: "gh issue view <n> --json number,title,body,labels,comments",
     pr: "gh pr view <n> --json number,title,body,comments,reviews"}[.]
'
instead="$(jq -r "${filter}" <<<"${input}" 2>/dev/null)"
[ -n "${instead}" ] || exit 0

message="With --comments, gh prints only the comments here: no title or body, and nothing when there are no comments. Run this instead:
${instead}"
printf '%s\n' "${message}" >&2
jq -n --arg reason "${message}" '{permissionDecision: "deny", permissionDecisionReason: $reason}'
exit 2
