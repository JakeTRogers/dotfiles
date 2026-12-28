#!/usr/bin/env bash
# Check the agents Tool's agent hooks, its Configure step and its
# bin/dotfiles run. The agents-test pre-commit hook runs it when agents/,
# bin/dotfiles or the Tool list changes; by hand, from the Checkout:
#
#   agents/test.sh
#
# Pipes the JSON Claude Code sends into each hook, in throwaway repos, and runs
# the Configure step against a throwaway HOME. Needs git, jq and zsh.

set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=bin/test_harness.sh
source "${here%/*}/bin/test_harness.sh"
create="${here}/hooks/worktree_create.sh"
remove="${here}/hooks/worktree_remove.sh"
start="${here}/hooks/session_start.sh"
gh_view="${here}/hooks/gh_view_comments.sh"

# The Shared Git config's relative worktree paths, which the hooks must honour
git config --global worktree.useRelativePaths true

new_repo() {
  local repo="${work}/${1}"
  git init -q --template= "${repo}"
  git -C "${repo}" commit -q --allow-empty -m init
  echo "${repo}"
}

# create_input CWD NAME prints the WorktreeCreate input Claude Code sends
create_input() {
  jq -n --arg cwd "${1}" --arg name "${2}" \
    '{session_id: "s", transcript_path: "/t.jsonl", cwd: $cwd, hook_event_name: "WorktreeCreate", name: $name}'
}

# remove_input CWD PATH prints the WorktreeRemove input Claude Code sends
remove_input() {
  jq -n --arg cwd "${1}" --arg path "${2}" \
    '{session_id: "s", transcript_path: "/t.jsonl", cwd: $cwd, hook_event_name: "WorktreeRemove", worktree_path: $path}'
}

###
# WorktreeCreate
###
repo="$(new_repo create)"
git -C "${repo}" switch -q -c feature
git -C "${repo}" commit -q --allow-empty -m 'feature work'
mkdir "${repo}/sub"
if out="$(create_input "${repo}/sub" bold-oak | "${create}" 2>"${work}/err")"; then
  path="$(printf '%s\n' "${out}" | sed '/^$/d' | tail -n 1)"
  if [ "${path}" != "${repo}/.worktrees/bold-oak" ]; then
    fail "create printed '${path}', not ${repo}/.worktrees/bold-oak"
  elif [ "$(git -C "${path}" branch --show-current)" != bold-oak ]; then
    fail "create did not check out a new bold-oak branch"
  elif [ "$(git -C "${path}" rev-parse HEAD)" != "$(git -C "${repo}" rev-parse feature)" ]; then
    fail "create did not branch from the current HEAD"
  elif [ "$(cat "${path}/.git")" != 'gitdir: ../../.git/worktrees/bold-oak' ]; then
    fail "create ignored worktree.useRelativePaths: $(cat "${path}/.git")"
  elif [ "$(printf '%s\n' "${out}" | sed '/^$/d' | wc -l)" -ne 1 ]; then
    fail "create printed more than the path on stdout: ${out}"
  else
    pass "create makes <repo root>/.worktrees/<name> on a new branch from HEAD"
  fi
else
  fail "create failed: $(cat "${work}/err")"
fi

# expect_create_fails WHAT CWD NAME PATTERN: create exits non-zero, prints
# nothing on stdout, and names the problem on stderr
expect_create_fails() {
  local out status=0
  out="$(create_input "${2}" "${3}" | "${create}" 2>"${work}/err")" || status=$?
  if [ "${status}" -eq 0 ]; then
    fail "create succeeded ${1}"
  elif [ -n "${out}" ]; then
    fail "create printed '${out}' on stdout ${1}"
  elif ! grep -q -- "${4}" "${work}/err"; then
    fail "create's stderr ${1} does not mention '${4}': $(cat "${work}/err")"
  else
    pass "create fails ${1}: $(cat "${work}/err")"
  fi
}

expect_create_fails "when the branch exists" "${repo}" feature 'branch feature already exists'
mkdir -p "${repo}/.worktrees/taken"
expect_create_fails "when the path exists" "${repo}" taken "${repo}/.worktrees/taken already exists"
mkdir "${work}/plain"
expect_create_fails "outside a git repo" "${work}/plain" anywhere 'not inside a git work tree'
expect_create_fails "for a name with a slash" "${repo}" ../escape 'not a valid worktree name'

###
# WorktreeRemove
###
# made_worktree NAME: create a worktree through the hook and print its path
made_worktree() {
  create_input "${repo}" "${1}" | "${create}" 2>/dev/null | tail -n 1
}

# A branch whose commits landed on its start branch is deleted
path="$(made_worktree landed)"
git -C "${path}" commit -q --allow-empty -m 'landed work'
git -C "${repo}" merge -q --ff-only landed
if ! remove_input "${path}" "${path}" | "${remove}" 2>"${work}/err"; then
  fail "remove failed for a landed branch: $(cat "${work}/err")"
elif [ -e "${path}" ]; then
  fail "remove left ${path} behind"
elif git -C "${repo}" show-ref --verify --quiet refs/heads/landed; then
  fail "remove kept the landed branch"
else
  pass "remove deletes the worktree and its landed branch"
fi

# A branch with commits its start branch lacks is kept and reported, even when
# it was merged into some other branch
path="$(made_worktree unlanded)"
git -C "${path}" commit -q --allow-empty -m 'unlanded work'
git -C "${repo}" branch -q elsewhere unlanded
if ! remove_input "${repo}" "${path}" | "${remove}" 2>"${work}/err"; then
  fail "remove failed for an unlanded branch: $(cat "${work}/err")"
elif [ -e "${path}" ]; then
  fail "remove left ${path} behind"
elif ! git -C "${repo}" show-ref --verify --quiet refs/heads/unlanded; then
  fail "remove deleted the unlanded branch"
elif ! grep -q 'kept branch unlanded' "${work}/err"; then
  fail "remove did not report the kept branch: $(cat "${work}/err")"
else
  pass "remove keeps and reports an unlanded branch: $(cat "${work}/err")"
fi

# A worktree with uncommitted or untracked changes is kept, with its branch
for change in uncommitted untracked; do
  path="$(made_worktree "${change}")"
  git -C "${path}" commit -q --allow-empty -m "${change} work"
  git -C "${repo}" merge -q --ff-only "${change}"
  echo "${change}" >"${path}/${change}.txt"
  if [ "${change}" = uncommitted ]; then
    git -C "${path}" add "${change}.txt"
  fi
  if remove_input "${repo}" "${path}" | "${remove}" 2>"${work}/err"; then
    fail "remove succeeded for a worktree with ${change} changes"
  elif [ ! -f "${path}/${change}.txt" ]; then
    fail "remove discarded the ${change} changes in ${path}"
  elif ! git -C "${repo}" show-ref --verify --quiet "refs/heads/${change}"; then
    fail "remove deleted the branch of a worktree with ${change} changes"
  elif ! grep -q "kept ${path} and branch ${change}" "${work}/err"; then
    fail "remove did not name the kept worktree: $(cat "${work}/err")"
  else
    pass "remove keeps a worktree with ${change} changes: $(cat "${work}/err")"
  fi
done

# A worktree started from a detached HEAD has no start branch to land on
git -C "${repo}" switch -q --detach
path="$(made_worktree detached)"
git -C "${repo}" switch -q feature
if ! remove_input "${repo}" "${path}" | "${remove}" 2>"${work}/err"; then
  fail "remove failed for a detached start: $(cat "${work}/err")"
elif [ -e "${path}" ] || ! git -C "${repo}" show-ref --verify --quiet refs/heads/detached; then
  fail "remove did not remove the worktree and keep the branch of a detached start"
else
  pass "remove keeps the branch of a worktree started from a detached HEAD"
fi

###
# SessionStart
###
# A home whose omz functions directory links to this Checkout's, as
# omz/configure.sh makes it, with a quote in its path
start_home="${work}/Jake's start home"
functions_dir="${start_home}/.oh-my-zsh/custom/functions"
mkdir -p "${functions_dir%/*}"
ln -s "${here%/*}/omz/functions" "${functions_dir}"
env_file="${work}/claude_env"

# run_start HOME: run the hook as Claude Code does, appending to env_file, with
# ZSH and ZSH_CUSTOM unset as in a shell that did not export them. The hook does
# not read its input, so jq in a pipe would fail whenever the hook exits first.
run_start() {
  env -u ZSH -u ZSH_CUSTOM HOME="${1}" CLAUDE_ENV_FILE="${env_file}" "${start}" \
    <<<"$(jq -n '{session_id: "s", transcript_path: "/t.jsonl", cwd: "/", hook_event_name: "SessionStart", source: "startup"}')"
}

# The Bash tool's shell: the snapshot's autoload stubs and aliases, then the env
# file, then the command through eval, as Claude Code runs it. Stubs only, like
# the snapshot: the functions need fpath to load.
stub_shell() {
  zsh -f -c "gwtland () { builtin autoload -XUz }
pprint () { builtin autoload -XUz }
_print_help () { builtin autoload -XUz }
_use_color () { builtin autoload -XUz }
alias g=git gst='git status'
source ${env_file@Q}
eval ${1@Q}" 2>&1
}

echo 'export OTHER=1' >"${env_file}"
if ! out="$(run_start "${start_home}" 2>"${work}/err")" || [ -n "${out}" ] || [ -s "${work}/err" ]; then
  fail "SessionStart hook failed or printed something: ${out} $(cat "${work}/err")"
elif [ "$(head -n 1 "${env_file}")" != 'export OTHER=1' ] || [ "$(wc -l <"${env_file}")" -ne 2 ]; then
  fail "SessionStart hook did not append one line to the env file: $(cat "${env_file}")"
else
  pass "SessionStart hook appends one line to the env file, silently"
fi
run_start "${start_home}"
if [ "$(wc -l <"${env_file}")" -ne 2 ]; then
  fail "SessionStart hook appended its line again on a second run: $(cat "${env_file}")"
else
  pass "SessionStart hook does not append its line twice"
fi

# The stubs load from the functions directory: gwtland's help, and pprint
# printing plain text, since the snapshot has no colour variables
if ! out="$(stub_shell 'gwtland --help')" || [[ "${out}" != 'Usage: gwtland '* ]]; then
  fail "gwtland --help after the env file: ${out}"
else
  pass "gwtland --help works from an autoload stub after the env file"
fi
if out="$(stub_shell 'gwtland --bogus')" || [ "${out}" != "🔴 gwtland: unknown option: --bogus
Run 'gwtland --help' for usage." ]; then
  fail "gwtland --bogus after the env file did not fail through pprint in plain text: ${out}"
else
  pass "pprint loads from its stub and prints plain text without colour variables"
fi

# A function named like a one-letter alias is a parse error in zsh, and a glob
# that matches nothing stops the command. Agents write for bash, where neither is.
if ! out="$(stub_shell 'g() { echo ran; }; g')" || [ "${out}" != ran ]; then
  fail "a function named like a one-letter alias, after the env file: ${out}"
else
  pass "a command can define a function named like a one-letter alias"
fi
if ! out="$(stub_shell 'alias gst')" || [ "${out}" != "gst='git status'" ]; then
  fail "a longer alias after the env file: ${out}"
else
  pass "the env file keeps the longer aliases"
fi
if ! out="$(stub_shell "echo ${work@Q}/nothing*.x")" || [ "${out}" != "${work}/nothing*.x" ]; then
  fail "a glob that matches nothing, after the env file: ${out}"
else
  pass "a glob that matches nothing is passed on as it is, as in bash"
fi

# zsh looks up a command kept in a variable as one long name, and runs a loop
# over a variable once for the whole text. bash splits both into words.
if ! out="$(stub_shell "cmd='printf <%s>'; \$cmd one two")" || [ "${out}" != '<one><two>' ]; then
  fail "a command kept in a variable, after the env file: ${out}"
else
  pass "a command kept in a variable runs with its arguments, as in bash"
fi
if ! out="$(stub_shell "files=\$'one\ntwo\nthree'; for f in \$files; do echo \"<\$f>\"; done")" ||
  [ "${out}" != $'<one>\n<two>\n<three>' ]; then
  fail "a loop over a variable of several lines, after the env file: ${out}"
else
  pass "a loop over a variable of several lines runs once per line, as in bash"
fi
if ! out="$(stub_shell "name='one two'; printf '<%s>' \"\$name\"")" || [ "${out}" != '<one two>' ]; then
  fail "a quoted variable with a space in it, after the env file: ${out}"
else
  pass "a quoted variable with a space in it stays one word"
fi

# Sourcing the env file again leaves the functions directory first on fpath,
# and on it once
if ! out="$(stub_shell "source ${env_file@Q}; print -rl -- \"\${fpath[@]}\"")" ||
  [ "$(head -n 1 <<<"${out}")" != "${functions_dir}" ] ||
  [ "$(grep -cxF -- "${functions_dir}" <<<"${out}")" -ne 1 ]; then
  fail "fpath after sourcing the env file twice: ${out}"
else
  pass "sourcing the env file twice puts the functions directory on fpath once"
fi

# bash and sh source the env file without an error, and keep its other lines.
# sh may be bash, so try a stricter POSIX shell too when there is one.
shells=(bash sh)
command -v dash >/dev/null && shells+=(dash)
command -v busybox >/dev/null && shells+=('busybox sh')
for shell in "${shells[@]}"; do
  read -ra cmd <<<"${shell}"
  if ! out="$("${cmd[@]}" -c ". ${env_file@Q} && printf '%s|%s' \"\${OTHER-}\" \"\${FPATH-}\"" 2>&1)" ||
    [ "${out}" != '1|' ]; then
    fail "${shell} sourcing the env file: ${out}"
  else
    pass "${shell} sources the env file harmlessly"
  fi
done

# No functions directory, as in a Dev container without the omz Tool, or no
# env file: nothing written, nothing printed, exit 0
mkdir "${work}/bare_home"
: >"${env_file}"
if ! out="$(run_start "${work}/bare_home" 2>&1)" || [ -n "${out}" ] || [ -s "${env_file}" ]; then
  fail "SessionStart hook without a functions directory: ${out} $(cat "${env_file}")"
else
  pass "SessionStart hook writes nothing without a functions directory"
fi
if ! out="$(env -u CLAUDE_ENV_FILE HOME="${start_home}" "${start}" </dev/null 2>&1)" || [ -n "${out}" ]; then
  fail "SessionStart hook without CLAUDE_ENV_FILE: ${out}"
else
  pass "SessionStart hook does nothing without CLAUDE_ENV_FILE"
fi
if ! out="$(HOME="${start_home}" CLAUDE_ENV_FILE="${work}/missing/env" "${start}" </dev/null 2>&1)" || [ -n "${out}" ]; then
  fail "SessionStart hook with an env file it cannot write: ${out}"
else
  pass "SessionStart hook exits 0 silently when it cannot write the env file"
fi

###
# PreToolUse: gh view --comments
###
# bash_input COMMAND prints the PreToolUse input Claude Code sends for its Bash tool
bash_input() {
  jq -n --arg command "${1}" \
    '{session_id: "s", transcript_path: "/t.jsonl", cwd: "/", hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: {command: $command, description: "d"}}'
}

# The commands the hook's message must give
issue_json='gh issue view <n> --json number,title,body,labels,comments'
pr_json='gh pr view <n> --json number,title,body,comments,reviews'

# expect_refused WHAT JSON_COMMAND COMMAND: the hook exits 2, the only status
# that stops the command in both agents, and gives JSON_COMMAND on stderr, which
# Claude reads, and the same message as JSON on stdout, which Copilot's model reads
expect_refused() {
  local out reason status=0
  out="$(bash_input "${3}" | "${gh_view}" 2>"${work}/err")" || status=$?
  if [ "${status}" -ne 2 ]; then
    fail "gh view hook did not refuse ${1}: status ${status}, ${out} $(cat "${work}/err")"
  elif ! grep -qF -- "${2}" "${work}/err"; then
    fail "gh view hook's message for ${1} does not give '${2}': $(cat "${work}/err")"
  elif ! reason="$(jq -er 'select(.permissionDecision == "deny").permissionDecisionReason' <<<"${out}" 2>&1)" ||
    [ "${reason}" != "$(cat "${work}/err")" ]; then
    fail "gh view hook's JSON for ${1} does not deny it with the message: ${out}"
  else
    pass "gh view hook refuses ${1}"
  fi
}

expect_refused "gh issue view --comments" "${issue_json}" 'gh issue view 12 --comments'
expect_refused "gh pr view --comments" "${pr_json}" 'gh pr view 12 --comments'
expect_refused "the short form -c" "${issue_json}" 'gh issue view 12 -c'
expect_refused "-c joined to -R" "${issue_json}" 'gh issue view 12 -cR owner/repo'
expect_refused "it after cd x &&" "${issue_json}" 'cd x && gh issue view 12 --comments'
expect_refused "it with -R after the number" "${issue_json}" 'gh issue view 12 -R owner/repo --comments'
expect_refused "it with -R before view" "${pr_json}" 'gh pr -R owner/repo view 12 --comments'
expect_refused "it with a redirect after it" "${issue_json}" 'gh issue view 12 --comments 2>&1 | head -50'
expect_refused "it with a redirect against the flag" "${pr_json}" 'gh pr view 12 --comments>pr.txt'
expect_refused "it with 2>&1 before the flag" "${issue_json}" 'gh issue view 12 2>&1 --comments'
expect_refused "it in a for loop" "${issue_json}" "for n in 1 2; do gh issue view \$n --comments; done"
expect_refused "it after then" "${issue_json}" 'if true; then gh issue view 12 --comments; fi'
expect_refused "it after else" "${pr_json}" 'if false; then :; else gh pr view 12 --comments; fi'
expect_refused "it on a later line" "${issue_json}" "# Read the ticket, which isn't long
cat notes.md
gh issue view 12 --comments"
expect_refused "it over two lines" "${issue_json}" 'gh issue view 12 \
  --comments'
expect_refused "it after a variable" "${issue_json}" "GH_PAGER=cat gh issue view \"\$n\" --comments"
expect_refused "it in a command substitution" "${issue_json}" "ticket=\$(gh issue view 12 --comments)"
expect_refused "it with a command substitution before the flag" "${pr_json}" "gh pr view \$(git branch --show-current) --comments"
expect_refused "it after a heredoc" "${issue_json}" "cat >x <<'EOF'
It's a note
EOF
gh issue view 12 --comments"

# expect_input_let_through WHAT INPUT: given INPUT on stdin, the hook exits 0 and
# prints nothing
expect_input_let_through() {
  local out status=0
  out="$("${gh_view}" <<<"${2}" 2>&1)" || status=$?
  if [ "${status}" -ne 0 ] || [ -n "${out}" ]; then
    fail "gh view hook did not let ${1} through: status ${status}, ${out}"
  else
    pass "gh view hook lets ${1} through"
  fi
}

# expect_let_through WHAT COMMAND: the same, given the input for COMMAND
expect_let_through() {
  expect_input_let_through "${1}" "$(bash_input "${2}")"
}

expect_let_through "gh issue view" 'gh issue view 12'
expect_let_through "--json with the comments" 'gh issue view 12 --json body,comments'
expect_let_through "--comments with --json" 'gh pr view 12 --comments --json body'
expect_let_through "--json after a command substitution" "gh pr view --comments \$(git branch --show-current) --json body"
expect_let_through "another command's -c" 'gh issue view 12 | grep -c TODO; head -c 9 x'
expect_let_through "gh issue list" 'gh issue list && echo view --comments'

# Commands that only mention it
expect_let_through "a heredoc that mentions it" "cat >x.md <<'EOF' && gh issue create --body-file x.md
It's read with:
gh issue view 12 --comments
EOF"
expect_let_through "a heredoc in a quoted --body" "gh issue create --title t --body \"\$(cat <<'EOF'
Don't run \"it\":
gh issue view 12 --comments
EOF
)\""
for delimiter in EOF.1 'END MARK' '!'; do
  expect_let_through "a heredoc up to '${delimiter}' that mentions it" "cat >x.md <<'${delimiter}'
gh issue view 12 --comments
${delimiter}"
done
expect_let_through "a heredoc up to an unquoted EOF.1 that mentions it" 'cat >x.md <<EOF.1
gh issue view 12 --comments
EOF.1'
expect_let_through "the second of two heredocs that mentions it" "cat >a.md <<'A' && cat >b.md <<'B'
first
A
gh issue view 12 --comments
B"
expect_let_through "a quoted --body that mentions it" 'gh issue comment 12 --body "Do not run \"x\";
gh issue view 12 --comments"'
expect_let_through "a single-quoted --body that mentions it" "gh issue comment 12 --body 'First
gh pr view 12 --comments'"
expect_let_through "a \$'...' --body that mentions it" "gh issue comment 12 --body \$'It\\'s read with:
gh issue view 12 --comments'"
expect_let_through "a comment that mentions it" 'ls # not; gh issue view 12 --comments'

# An error in the hook never stops a command
expect_input_let_through "input that is not JSON" 'gh issue view 12 --comments'
expect_input_let_through "empty input" ''
expect_input_let_through "input without a command" '{"tool_input": {"note": "gh issue view 12 --comments"}}'
mkdir "${work}/no_jq"
for tool in bash cat cp grep head install mkdir readlink rm; do
  ln -s "$(command -v "${tool}")" "${work}/no_jq/${tool}"
done
PATH="${work}/no_jq" expect_input_let_through "a command without jq" "$(bash_input 'gh issue view 12 --comments')"

###
# Configure step: copy the instruction file
###
# configure [COPILOT_HOME]: run it in the throwaway home, from ${checkout}
checkout="${here%/*}"
configure() {
  HOME="${work}/home" DOTFILES_LOCATION="${checkout}" COPILOT_HOME="${1-}" "${here}/configure.sh"
}
instructions="${here}/instructions.md"
claude_md="${work}/home/.claude/CLAUDE.md"
copilot_md="${work}/home/.copilot/copilot-instructions.md"

# is_copy FILE: FILE is a regular file with the instruction file's content
is_copy() { [ ! -L "${1}" ] && cmp -s "${instructions}" "${1}"; }

# No targets yet: both copies are made, parent directories included. A second
# run warns of nothing, and a third updates copies an older version made
for run in first second update; do
  if [ "${run}" = update ]; then
    { head -n 1 "${instructions}"; echo old; } | tee "${claude_md}" >"${copilot_md}"
  fi
  if ! configure >"${work}/out" 2>&1; then
    fail "Configure step failed on the ${run} copy run: $(cat "${work}/out")"
  elif ! is_copy "${claude_md}" || ! is_copy "${copilot_md}"; then
    fail "Configure step did not copy to both targets on the ${run} run"
  elif grep -q '⚠️' "${work}/out"; then
    fail "Configure step warned on the ${run} copy run: $(cat "${work}/out")"
  else
    pass "Configure step copies to both targets on the ${run} run"
  fi
done

# Anything else at a target, a regular file or another symlink, is kept with
# a warning that names it
rm -f -- "${claude_md}" "${copilot_md}"
echo mine >"${claude_md}"
echo theirs >"${work}/elsewhere.md"
ln -s "${work}/elsewhere.md" "${copilot_md}"
if ! configure >"${work}/out" 2>&1; then
  fail "Configure step failed with existing targets: $(cat "${work}/out")"
elif [ -L "${claude_md}" ] || [ "$(cat "${claude_md}")" != mine ]; then
  fail "Configure step replaced a regular file at ${claude_md}"
elif [ "$(readlink "${copilot_md}")" != "${work}/elsewhere.md" ]; then
  fail "Configure step replaced another symlink at ${copilot_md}"
elif ! grep -q "⚠️ ${claude_md} exists" "${work}/out" ||
  ! grep -q "⚠️ ${copilot_md} links to" "${work}/out"; then
  fail "Configure step did not warn about both kept targets: $(cat "${work}/out")"
else
  pass "Configure step keeps a regular file and another symlink, with warnings"
fi
rm -f -- "${claude_md}" "${copilot_md}"

# A dangling symlink elsewhere, such as into an unmounted share, is the user's
# too: kept with a warning, not taken for a stale link of ours
ln -s "${work}/unmounted/rules.md" "${claude_md}"
if ! configure >"${work}/out" 2>&1; then
  fail "Configure step failed with a dangling link: $(cat "${work}/out")"
elif [ "$(readlink "${claude_md}")" != "${work}/unmounted/rules.md" ]; then
  fail "Configure step replaced a dangling link to elsewhere at ${claude_md}"
elif ! grep -q "⚠️ ${claude_md} links to" "${work}/out"; then
  fail "Configure step did not warn about a kept dangling link: $(cat "${work}/out")"
else
  pass "Configure step keeps a dangling link to elsewhere, with a warning"
fi
rm -f -- "${claude_md}" "${copilot_md}"

# A link from when this step made links, to a Checkout at another path
# (dangling) or to another Checkout's instructions, is replaced by a copy without
# a warning, and the file it led to is left as it was
mkdir -p "${work}/other/agents"
echo old >"${work}/other/agents/instructions.md"
ln -s "${work}/moved/agents/instructions.md" "${claude_md}"
ln -s "${work}/other/agents/instructions.md" "${copilot_md}"
if ! configure >"${work}/out" 2>&1; then
  fail "Configure step failed with old links: $(cat "${work}/out")"
elif ! is_copy "${claude_md}" || ! is_copy "${copilot_md}"; then
  fail "Configure step did not replace its old links with copies"
elif [ "$(cat "${work}/other/agents/instructions.md")" != old ]; then
  fail "Configure step wrote through an old link"
elif grep -q '⚠️' "${work}/out"; then
  fail "Configure step warned about its own old links: $(cat "${work}/out")"
else
  pass "Configure step replaces its old links with copies"
fi
rm -f -- "${claude_md}" "${copilot_md}"

###
# Configure step: copy Claude Code's /pr command
###
pr_command="${here}/commands/pr.md"
claude_pr="${work}/home/.claude/commands/pr.md"

# No command yet: it is copied, its directory included. A second run warns of
# nothing, and a third updates a copy an older version made
for run in first second update; do
  if [ "${run}" = update ]; then
    { head -n 2 "${pr_command}"; echo old; } >"${claude_pr}"
  fi
  if ! configure >"${work}/out" 2>&1; then
    fail "Configure step failed on the ${run} /pr run: $(cat "${work}/out")"
  elif [ -L "${claude_pr}" ] || ! cmp "${pr_command}" "${claude_pr}" 2>"${work}/err"; then
    fail "Configure step did not copy /pr on the ${run} run: $(cat "${work}/err")"
  elif grep -q '⚠️' "${work}/out"; then
    fail "Configure step warned on the ${run} /pr run: $(cat "${work}/out")"
  else
    pass "Configure step copies /pr on the ${run} run"
  fi
done

# A /pr command of the user's own, a file or a link, dangling or not, is kept
# with a warning that names it
for own in file link dangling; do
  rm -f -- "${claude_pr}"
  echo mine >"${work}/my_pr.md"
  case "${own}" in
    file) cp "${work}/my_pr.md" "${claude_pr}" ;;
    link) ln -s "${work}/my_pr.md" "${claude_pr}" ;;
    dangling) ln -s "${work}/unmounted/pr.md" "${claude_pr}" ;;
  esac
  before="$(readlink "${claude_pr}" || cat "${claude_pr}")"
  if ! configure >"${work}/out" 2>&1; then
    fail "Configure step failed with a /pr ${own} of the user's: $(cat "${work}/out")"
  elif [ "$(readlink "${claude_pr}" || cat "${claude_pr}")" != "${before}" ] || [ "$(cat "${work}/my_pr.md")" != mine ]; then
    fail "Configure step replaced a /pr ${own} of the user's"
  elif ! grep -q "⚠️ ${claude_pr} " "${work}/out"; then
    fail "Configure step did not warn about a kept /pr ${own}: $(cat "${work}/out")"
  else
    pass "Configure step keeps a /pr ${own} of the user's, with a warning"
  fi
done
rm -f -- "${claude_pr}"

###
# Configure step: merge the hooks and claude_settings.json into Claude Code's
# user settings
###
# A Checkout with a claude_settings.json of its own, so these checks name every
# value they expect, and stay as they are when a default in the real one changes
checkout="${work}/checkout"
mkdir -p "${checkout}/agents" "${work}/home/.claude"
ln -s "${here}/hooks" "${here}/commands" "${here}/instructions.md" "${here}/copilot_hooks.json" "${checkout}/agents"
cat >"${checkout}/agents/claude_settings.json" <<'EOF'
{
  "theme": "auto",
  "attribution": {"commit": "", "pr": "", "sessionUrl": false},
  "env": {"GOFLAGS": "-trimpath", "OURS": "1"},
  "modelSettings": {
    "model-a": {"effortLevel": "xhigh"},
    "model-b": {"effortLevel": "low"}
  },
  "permissions": {"allow": ["Bash(gh pr view *)", "Bash(gh pr list *)"]},
  "skillOverrides": {"ours": "off"}
}
EOF
cat >"${work}/home/.claude/settings.json" <<'EOF'
{
  "model": "opus",
  "theme": "dark",
  "modelSettings": {
    "model-a": {"effortLevel": "low", "autoCompactWindow": 500000},
    "model-c": {"effortLevel": "high"}
  },
  "permissions": {"allow": ["Bash(gh pr list *)", "Bash(git status)"], "deny": ["Bash(sudo *)"]},
  "skillOverrides": {"mine": "name-only"},
  "hooks": {
    "PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "echo pre"}]}],
    "SessionStart": [{"matcher": "startup", "hooks": [{"type": "command", "command": "echo hello"}]}],
    "WorktreeRemove": [
      {"hooks": [{"type": "command", "command": "'/old/checkout/agents/hooks/worktree_remove.sh'"}]},
      {"hooks": [{"type": "command", "command": "'/older/checkout/agents/hooks/worktree_remove.sh'"}, {"type": "command", "command": "echo cleanup"}]}
    ]
  },
  "attribution": {"commit": "Co-Authored-By: Claude"},
  "env": {"DISABLE_TELEMETRY": "1", "GOFLAGS": "-mod=mod"},
  "worktree": {"baseRef": "fresh", "symlinkDirectories": ["node_modules"]}
}
EOF
# The expected result, written out by hand. Kept: every key, model, skill and
# permission rule that claude_settings.json does not name, a variable env sets
# already, and the user's own PreToolUse and SessionStart hooks. Changed: what
# claude_settings.json names takes its value, its missing permission rules are
# added, a stale entry from an old Checkout path is replaced, and commits are
# unsigned
# shellcheck disable=SC2016
create_cmd='\"$HOME\"/.claude/hooks/dotfiles/worktree_create.sh'
# shellcheck disable=SC2016
remove_cmd='\"$HOME\"/.claude/hooks/dotfiles/worktree_remove.sh'
# shellcheck disable=SC2016
start_cmd='\"$HOME\"/.claude/hooks/dotfiles/session_start.sh'
# shellcheck disable=SC2016
gh_view_cmd='\"$HOME\"/.claude/hooks/dotfiles/gh_view_comments.sh'
expected="$(jq -S . <<EOF
{
  "model": "opus",
  "theme": "auto",
  "modelSettings": {
    "model-a": {"effortLevel": "xhigh", "autoCompactWindow": 500000},
    "model-b": {"effortLevel": "low"},
    "model-c": {"effortLevel": "high"}
  },
  "permissions": {
    "allow": ["Bash(gh pr list *)", "Bash(git status)", "Bash(gh pr view *)"],
    "deny": ["Bash(sudo *)"]
  },
  "skillOverrides": {"mine": "name-only", "ours": "off"},
  "hooks": {
    "PreToolUse": [
      {"matcher": "Bash", "hooks": [{"type": "command", "command": "echo pre"}]},
      {"matcher": "Bash", "hooks": [{"type": "command", "command": "${gh_view_cmd}"}]}
    ],
    "SessionStart": [
      {"matcher": "startup", "hooks": [{"type": "command", "command": "echo hello"}]},
      {"hooks": [{"type": "command", "command": "${start_cmd}"}]}
    ],
    "WorktreeCreate": [{"hooks": [{"type": "command", "command": "${create_cmd}"}]}],
    "WorktreeRemove": [
      {"hooks": [{"type": "command", "command": "echo cleanup"}]},
      {"hooks": [{"type": "command", "command": "${remove_cmd}"}]}
    ]
  },
  "attribution": {"commit": "", "pr": "", "sessionUrl": false},
  "env": {
    "DISABLE_TELEMETRY": "1", "GOFLAGS": "-mod=mod", "OURS": "1",
    "GIT_CONFIG_COUNT": "1", "GIT_CONFIG_KEY_0": "commit.gpgsign", "GIT_CONFIG_VALUE_0": "false"
  },
  "worktree": {"baseRef": "fresh", "symlinkDirectories": ["node_modules"]}
}
EOF
)"
for run in first second; do
  if ! configure >"${work}/out" 2>&1; then
    fail "Configure step failed on the ${run} run: $(cat "${work}/out")"
  elif [ "$(jq -S . "${work}/home/.claude/settings.json")" != "${expected}" ]; then
    fail "settings after the ${run} run: $(cat "${work}/home/.claude/settings.json")"
  else
    pass "Configure step merges the settings on the ${run} run"
  fi
done

# A Dev container that bind mounts ~/.claude sees it under another home: the hook
# commands must run from there too, even when its path needs quoting
other_home="${work}/Jake's other home"
mkdir "${other_home}"
cp -R "${work}/home/.claude" "${other_home}"
hooks_ok=1
for hook in WorktreeCreate:worktree_create WorktreeRemove:worktree_remove SessionStart:session_start PreToolUse:gh_view_comments; do
  command="$(jq -r --arg event "${hook%%:*}" '.hooks[$event][-1].hooks[0].command' "${other_home}/.claude/settings.json")"
  hook="${hook#*:}"
  path="$(HOME="${other_home}" sh -c "printf '%s\n' ${command}")"
  if [ "${path}" != "${other_home}/.claude/hooks/dotfiles/${hook}.sh" ] || [ ! -x "${path}" ] ||
    ! cmp -s "${path}" "${here}/hooks/${hook}.sh"; then
    fail "${hook} hook command does not lead to its script in another home: '${path}'"
    hooks_ok=0
  fi
done
[ "${hooks_ok}" -eq 1 ] && pass "Configure step's hook commands work when ~/.claude is mounted in another home"

# No settings file yet: the Configure step creates one, here from the real
# claude_settings.json, with nothing in it but that, the hooks and the
# commit.gpgsign pair
rm "${work}/home/.claude/settings.json"
if checkout="${here%/*}" configure >"${work}/out" 2>&1 &&
  [ "$(jq -c '[(.hooks | keys), .attribution, .env.GIT_CONFIG_KEY_0]' "${work}/home/.claude/settings.json")" = '[["PreToolUse","SessionStart","WorktreeCreate","WorktreeRemove"],{"commit":"","pr":"","sessionUrl":false},"commit.gpgsign"]' ] &&
  [ "$(jq -S 'del(.hooks, .env.GIT_CONFIG_COUNT, .env.GIT_CONFIG_KEY_0, .env.GIT_CONFIG_VALUE_0)' "${work}/home/.claude/settings.json")" = "$(jq -S . "${here}/claude_settings.json")" ]; then
  pass "Configure step creates a missing settings file"
else
  fail "Configure step did not create the settings file: $(cat "${work}/out")"
fi

# The commit.gpgsign pair goes after the GIT_CONFIG_* pairs env already has,
# and env is left as it is when one of them sets commit.gpgsign already
pairs_after() { # pairs_after <env JSON>: env's pairs once the Configure step has merged it
  printf '{"env": %s}\n' "${1}" >"${work}/home/.claude/settings.json"
  configure >"${work}/out" 2>&1 &&
    jq -cS '.env | with_entries(select(.key | startswith("GIT_CONFIG_")))' "${work}/home/.claude/settings.json"
}
pairs='{"GIT_CONFIG_COUNT": "1", "GIT_CONFIG_KEY_0": "push.default", "GIT_CONFIG_VALUE_0": "simple"}'
expected='{"GIT_CONFIG_COUNT":"2","GIT_CONFIG_KEY_0":"push.default","GIT_CONFIG_KEY_1":"commit.gpgsign","GIT_CONFIG_VALUE_0":"simple","GIT_CONFIG_VALUE_1":"false"}'
if [ "$(pairs_after "${pairs}")" = "${expected}" ]; then
  pass "Configure step appends its pair after the GIT_CONFIG_* pairs in env"
else
  fail "env after merging into other GIT_CONFIG_* pairs: $(cat "${work}/home/.claude/settings.json")"
fi
pairs='{"GIT_CONFIG_COUNT": "1", "GIT_CONFIG_KEY_0": "commit.gpgSign", "GIT_CONFIG_VALUE_0": "true"}'
if [ "$(pairs_after "${pairs}")" = "$(jq -cS . <<<"${pairs}")" ]; then
  pass "Configure step keeps a commit.gpgsign pair already in env"
else
  fail "env after merging into a commit.gpgsign pair: $(cat "${work}/home/.claude/settings.json")"
fi

# Settings that are not valid JSON are left alone with a warning
printf '{ "model": ' >"${work}/home/.claude/settings.json"
if configure >"${work}/out" 2>&1 && grep -q '⚠️' "${work}/out" &&
  [ "$(cat "${work}/home/.claude/settings.json")" = '{ "model": ' ]; then
  pass "Configure step leaves invalid settings alone: $(grep '⚠️' "${work}/out")"
else
  fail "Configure step on invalid settings: $(cat "${work}/out")"
fi

###
# Configure step: install the gh view hook for Copilot
###
# Where Copilot looks when COPILOT_HOME is not set
copilot_dir="${work}/home/.copilot"

# run_copilot_hook COPILOT_HOME COMMAND: give the registered command the input
# for COMMAND, as Copilot does, which sends Claude Code's fields to a hook
# registered under Claude Code's event name. Not through a pipe, since without
# its script the command exits before it reads. Leaves its status in ${status},
# its stdout in ${out} and its stderr in ${work}/err.
run_copilot_hook() {
  local registered
  registered="$(jq -r '.hooks.PreToolUse[0].command' "${1:-${copilot_dir}}/hooks/dotfiles.json")"
  status=0
  out="$(HOME="${work}/home" COPILOT_HOME="${1}" sh -c "${registered}" <<<"$(bash_input "${2}")" 2>"${work}/err")" || status=$?
}

# was_let_through: the command run_copilot_hook last ran exited 0 and printed
# nothing
was_let_through() { [ "${status}" -eq 0 ] && [ -z "${out}" ] && [ ! -s "${work}/err" ]; }

# expect_copilot_hook WHAT COPILOT_HOME: the script and its registration are
# installed there, or under ~/.copilot when it is empty, and the registered
# command refuses gh issue view --comments and nothing else
expect_copilot_hook() {
  local hooks="${2:-${copilot_dir}}/hooks"
  if [ -L "${hooks}/dotfiles/gh_view_comments.sh" ] || ! cmp "${hooks}/dotfiles/gh_view_comments.sh" "${gh_view}" 2>"${work}/err"; then
    fail "Configure step did not copy the Copilot hook's script ${1}: $(cat "${work}/err" "${work}/out")"
    return
  elif [ -L "${hooks}/dotfiles.json" ] ||
    [ "$(jq -c '[.version, (.hooks | map_values(map([.type, .matcher])))]' "${hooks}/dotfiles.json" 2>"${work}/err")" != '[1,{"PreToolUse":[["command","Bash"]]}]' ]; then
    fail "Configure step did not register the Copilot hook ${1}: $(cat "${work}/err" "${work}/out")"
    return
  fi
  run_copilot_hook "${2}" 'gh issue view 12 --comments'
  if [ "${status}" -ne 2 ] ||
    ! jq -e --arg json "${issue_json}" '.permissionDecision == "deny" and (.permissionDecisionReason | contains($json))' <<<"${out}" >/dev/null 2>&1; then
    fail "the registered command did not refuse gh issue view --comments ${1}: status ${status}, ${out} $(cat "${work}/err")"
    return
  fi
  run_copilot_hook "${2}" 'echo hi'
  if ! was_let_through; then
    fail "the registered command did not let echo hi through ${1}: status ${status}, ${out} $(cat "${work}/err")"
  else
    pass "Configure step installs a working Copilot hook ${1}"
  fi
}

rm -rf -- "${copilot_dir}" "${work}/home/.claude/settings.json"
configure >"${work}/out" 2>&1 || fail "Configure step failed: $(cat "${work}/out")"
expect_copilot_hook "under ~/.copilot" ''

# With COPILOT_HOME set, even to a path that needs quoting, only there
rm -rf -- "${copilot_dir}"
other_copilot="${work}/Jake's copilot"
configure "${other_copilot}" >"${work}/out" 2>&1 || fail "Configure step failed with COPILOT_HOME: $(cat "${work}/out")"
expect_copilot_hook "under COPILOT_HOME" "${other_copilot}"
if [ -e "${copilot_dir}" ]; then
  fail "Configure step wrote to ~/.copilot with COPILOT_HOME set"
else
  pass "Configure step leaves ~/.copilot alone with COPILOT_HOME set"
fi

# What keeps the Configure step from Claude Code's settings does not keep it
# from installing this hook
if ! PATH="${work}/no_jq" configure >"${work}/out" 2>&1 || ! grep -q '⚠️ jq is missing' "${work}/out"; then
  fail "Configure step without jq: $(cat "${work}/out")"
fi
expect_copilot_hook "without jq" ''
rm -rf -- "${copilot_dir}"
printf '{ "model": ' >"${work}/home/.claude/settings.json"
if ! configure >"${work}/out" 2>&1 || ! grep -q '⚠️ .* is not valid JSON' "${work}/out"; then
  fail "Configure step on invalid settings, for the Copilot hook: $(cat "${work}/out")"
fi
expect_copilot_hook "when Claude Code's settings are not valid JSON" ''

# A second run leaves the same files, and the user's own as they were
echo '{"version": 1, "hooks": {"preToolUse": [{"type": "command", "bash": "true"}]}}' >"${copilot_dir}/hooks/mine.json"
echo 'echo mine' >"${copilot_dir}/hooks/dotfiles/mine.sh"
echo '{"model":"gpt", "hooks": {}}' >"${copilot_dir}/settings.json"
cp -R "${copilot_dir}" "${work}/copilot_before"
if ! configure >"${work}/out" 2>&1; then
  fail "Configure step failed on a second run: $(cat "${work}/out")"
elif ! diff -r "${work}/copilot_before" "${copilot_dir}" >"${work}/out" 2>&1; then
  fail "Configure step changed ~/.copilot on a second run: $(cat "${work}/out")"
else
  pass "Configure step leaves ~/.copilot as it was on a second run, with the user's own hooks and settings"
fi

# Copilot refuses every command when a hook fails, so a missing script must not
rm -- "${copilot_dir}/hooks/dotfiles/gh_view_comments.sh"
run_copilot_hook '' 'gh issue view 12 --comments'
if ! was_let_through; then
  fail "the registered command without its script: status ${status}, ${out} $(cat "${work}/err")"
else
  pass "Copilot's registered command lets every command through without its script"
fi

###
# bin/dotfiles agents: no Install step, so no package manager and no ⚪ line
###
# elevate prefixes every package manager command, so this stub records any
cat >"${work}/elevate" <<EOF
#!/bin/sh
echo "\$*" >>"${work}/elevated"
EOF
chmod +x "${work}/elevate"
if ! HOME="${work}/dotfiles_home" DOTFILES_LOCATION="${here%/*}" INSTALL_MODE='' elevate="${work}/elevate" COPILOT_HOME='' \
  "${here%/*}/bin/dotfiles" agents >"${work}/out" 2>&1; then
  fail "bin/dotfiles agents failed: $(cat "${work}/out")"
elif [ -e "${work}/elevated" ]; then
  fail "bin/dotfiles agents ran the package manager: $(cat "${work}/elevated")"
elif grep -q '⚪' "${work}/out"; then
  fail "bin/dotfiles agents printed an Install step: $(cat "${work}/out")"
elif ! grep -qx '🔵 Configuring agents' "${work}/out" || ! is_copy "${work}/dotfiles_home/.claude/CLAUDE.md"; then
  fail "bin/dotfiles agents did not run the Configure step: $(cat "${work}/out")"
else
  pass "bin/dotfiles agents runs only the Configure step"
fi

finish_checks agents
