# Hyprland login only: wait (10 s at most) until the login screen has let go of the graphics card.
# Otherwise Hyprland starts on the built-in graphics, which has no monitor: black screen
if [ "$XDG_SESSION_DESKTOP" = Hyprland ] || [ "$DESKTOP_SESSION" = hyprland ]; then
    if [ -z "$WAYLAND_DISPLAY$DISPLAY$HYPRLAND_INSTANCE_SIGNATURE" ]; then
        _greeter_open() {
            pgrep -u sddm -x kwin_wayland >/dev/null 2>&1 && return 0
            local s
            for s in $(timeout 1 loginctl list-sessions --no-legend 2>/dev/null | awk '{print $1}'); do
                [ "$(timeout 1 loginctl show-session "$s" -p Class --value 2>/dev/null)" = greeter ] && return 0
            done
            return 1
        }
        _start=$SECONDS _tries=0
        while [ $((SECONDS - _start)) -lt 10 ] && _greeter_open; do _tries=$((_tries + 1)); sleep 0.1; done
        [ "$_tries" -gt 0 ] && sleep 0.2
        unset -f _greeter_open; unset _start _tries
    fi
fi
