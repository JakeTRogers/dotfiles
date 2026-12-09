# _is_trunk_branch: the one list of trunk names. gitrebaseall and gpushstack
# leave these branches alone, and git_find_branch_base falls back on them.
_isolated '_is_trunk_branch master'
expect "_is_trunk_branch accepts a trunk name" 0 "$?"
_isolated '_is_trunk_branch trunk trunk'
expect "_is_trunk_branch accepts the default branch it is given" 0 "$?"
_isolated '_is_trunk_branch feature trunk'
expect "_is_trunk_branch rejects any other branch" 1 "$?"
