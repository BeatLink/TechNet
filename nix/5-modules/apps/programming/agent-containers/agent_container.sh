# Starts and stops a coding agent's container with its window, and carries the clipboard across when asked: agent-container <verb> <container>

verb=${1-}
name=${2-}
usage="agent-container start|stop|paste-in|copy-out ${KNOWN_CONTAINERS// /|}"
clipboard_limit_in_bytes=1000000

if [[ -z "$name" || " $KNOWN_CONTAINERS " != *" $name "* ]]; then
    echo "$usage" >&2
    exit 2
fi

unit="container@$name.service"
window_unit="agent-window-$name.service"
window_folder="$XDG_RUNTIME_DIR/agent-containers/$name"

tell() {
    echo "$1" >&2
    notify-send --app-name="Agent containers" "$name" "$1" || true
}

# Runs the compositor with no programs on its path, and nothing of the desktop session but the display it draws its window on.
run_compositor() {
    exec env --ignore-environment \
        PATH=/var/empty \
        HOME="$HOME" \
        DISPLAY="$DISPLAY" \
        XAUTHORITY="${XAUTHORITY-}" \
        XDG_RUNTIME_DIR="$window_folder" \
        XKB_DEFAULT_LAYOUT="$KEYBOARD_LAYOUT" \
        WLR_BACKENDS=x11 \
        WLR_RENDERER=pixman \
        LABWC_UPDATE_ACTIVATION_ENV=0 \
        "$COMPOSITOR" -C "$COMPOSITOR_SETTINGS"
}

# Gives the window a name of its own, since the compositor calls every one the same.
name_window() {
    local window
    for _ in {1..50}; do
        window=$(wmctrl -l | awk '/ wlroots - X11-1$/ { print $1; exit }')
        if [[ -n "$window" ]]; then
            xprop -id "$window" -f WM_CLASS 8s -set WM_CLASS "agent-$name"
            wmctrl -i -r "$window" -T "$name (container)"
            wmctrl -i -r "$window" -b add,maximized_vert,maximized_horz
            return
        fi
        sleep 0.1
    done
}

# Holds the window and the container together: whichever ends first takes the other with it.
hold_window() {
    mkdir -p "$window_folder"
    chmod 0700 "$window_folder"
    rm -f "$window_folder"/wayland-*

    run_compositor &
    compositor=$!
    trap 'kill "$compositor" 2> /dev/null || true; systemctl stop "$unit"' EXIT

    for _ in {1..100}; do
        [[ -S "$window_folder/wayland-0" ]] && break
        sleep 0.1
    done
    if [[ ! -S "$window_folder/wayland-0" ]]; then
        tell "The window did not open."
        return 1
    fi

    name_window || true

    systemctl start --wait "$unit" &
    wait -n || tell "Stopped with an error. See: journalctl -u $unit"
}

case "$verb" in
    start)
        if systemctl --user --quiet is-active "$window_unit"; then
            tell "Already running."
            exit 0
        fi
        # The window belongs to the user's own manager, so closing the menu or switching the system leaves it open.
        exec systemd-run --user --quiet --collect --unit="$window_unit" \
            --description="Window of the $name container" \
            --property=NoNewPrivileges=yes \
            --setenv=DISPLAY --setenv=XAUTHORITY \
            -- "$0" window "$name"
        ;;
    window)
        hold_window
        ;;
    stop)
        systemctl --user stop "$window_unit" 2> /dev/null || true
        systemctl stop "$unit"
        ;;
    paste-in)
        xclip -selection clipboard -out | head --bytes="$clipboard_limit_in_bytes" |
            XDG_RUNTIME_DIR="$window_folder" WAYLAND_DISPLAY=wayland-0 wl-copy --type text/plain
        ;;
    copy-out)
        XDG_RUNTIME_DIR="$window_folder" WAYLAND_DISPLAY=wayland-0 timeout 5 wl-paste --no-newline --type text |
            head --bytes="$clipboard_limit_in_bytes" | xclip -selection clipboard -in
        ;;
    *)
        echo "$usage" >&2
        exit 2
        ;;
esac
