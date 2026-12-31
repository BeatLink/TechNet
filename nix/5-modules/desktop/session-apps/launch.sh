# Raises an app's running copy through its socket, starting its service when it is down, and never starts a second copy.
# The wrapper in session-apps.nix sets unit, description, command, socket, environment, print_options, running_options and separate_options.

# Says on the terminal and the desktop why the launch failed, and ends it.
fail() {
    echo "$unit: $1" >&2
    timeout 5 notify-send "$description" "$1" || true
    exit 1
}

# Tells whether the first argument, without any value after "=", is among the others.
is_among() {
    local wanted=${1%%=*} option
    shift
    for option in "$@"; do
        [[ "$option" != "$wanted" ]] || return 0
    done
    return 1
}

# Environment ########################################################################################################################################

for variable in "${environment[@]}"; do
    export "$variable"
done

# Options ############################################################################################################################################

action=open
for argument in "$@"; do
    if [[ "$argument" == "--" ]]; then
        break
    elif is_among "$argument" "${print_options[@]}"; then
        exec "$command" "$@"
    elif is_among "$argument" "${separate_options[@]}"; then
        action=refuse
    elif is_among "$argument" "${running_options[@]}" && [[ "$action" == open ]]; then
        action=act_on_running_copy
    fi
done
[[ "$action" != refuse ]] || fail "Options that ask for a separate copy are not supported, since the copies would fight each other."

# Service ############################################################################################################################################

if ! systemctl --user is-active --quiet "$unit"; then
    [[ "$action" != act_on_running_copy ]] || exec "$command" "$@"
    systemctl --user start "$unit" || fail "The service could not be started."
fi

# Socket #############################################################################################################################################

is_answered=false
deadline=$((SECONDS + 10))
while ((SECONDS < deadline)); do
    if timeout 1 socat -u /dev/null UNIX-CONNECT:"$socket" 2>/dev/null; then
        is_answered=true
        break
    fi
    sleep 0.2
done
# Load-bearing: the binary starts a second copy when the running one does not answer.
[[ "$is_answered" == true ]] || fail "The running copy does not answer. Restart it with: systemctl --user restart $unit"
(($# > 0)) || exit 0

# Hand-off ###########################################################################################################################################

# The running copy has a working folder of its own, so files are handed over by their full path.
for argument in "$@"; do
    shift
    if [[ "$argument" != /* && -e "$argument" ]]; then
        argument=$PWD/$argument
    fi
    set -- "$@" "$argument"
done
exec "$command" "$@"
