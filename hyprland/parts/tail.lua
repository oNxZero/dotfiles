-- When you log out, Hyprland leaves its screen settings and its "a desktop is running" mark behind, and KDE programs crash over them
-- if you log in to KDE right after. This waits until Hyprland is gone and clears both
if not os.getenv("CAELESTIA_TEST") then
    hl.on("hyprland.start", function()
        hl.exec_cmd([[systemd-run --user --quiet --collect sh -c 'tail --pid=$(pgrep -n -u $(id -u) -x Hyprland) -f /dev/null; sleep 0.5; pgrep -u $(id -u) -x "Hyprland|kwin_wayland" || { systemctl --user stop hyprland-session.target graphical-session.target; systemctl --user unset-environment DISPLAY WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP QT_QPA_PLATFORMTHEME; }']])
    end)
end

-- Autostart
if not os.getenv("CAELESTIA_TEST") then
    hl.on("hyprland.start", function()
        hl.exec_cmd("/usr/libexec/kf6/baloo_file") -- keeps the file search up to date
        hl.exec_cmd("/usr/libexec/DiscoverNotifier --check-delay 20") -- tells you about updates
        for _, cmd in ipairs(pc.autostart or {}) do hl.exec_cmd(cmd) end
    end)
end

-- Your own extras
local mine = io.open(os.getenv("HOME") .. "/.config/caelestia/my.lua")
if mine then
    mine:close()
    require("my")
end
