expect "k8 flapping leaves no globals behind" '' "$(_leak_diff 'k8 flapping -n somewhere')"
