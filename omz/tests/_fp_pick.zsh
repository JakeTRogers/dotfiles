expect "_fp_pick leaves no globals behind" '' \
  "$(_leak_diff '_fp_pick --source ps --binds reload,logs --query x')"
