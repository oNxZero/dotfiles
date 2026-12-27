-- When you log out, Hyprland leaves its screen settings and its "a desktop is running" mark behind, and KDE programs crash over them
-- if you log in to KDE right after. This waits until Hyprland is gone and clears both
if not os.getenv("CAELESTIA_TEST") then
    hl.on("hyprland.start", function()
        hl.exec_cmd([[systemd-run --user --quiet --collect sh -c 'tail --pid=$(pgrep -n -u $(id -u) -x Hyprland) -f /dev/null; sleep 0.5; pgrep -u $(id -u) -x "Hyprland|kwin_wayland" || { systemctl --user stop hyprland-session.target graphical-session.target; systemctl --user unset-environment DISPLAY WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP QT_QPA_PLATFORMTHEME; }']])
    end)
end

-- Discord has the colours of the wallpaper only here. It gets its own back when Hyprland is gone, also when the PC shuts down
if not os.getenv("CAELESTIA_TEST") then
    hl.on("hyprland.start", function()
        hl.exec_cmd([[systemd-run --user --quiet --collect -p "ExecStopPost=/usr/bin/python3 $HOME/.config/quickshell/caelestia/assets/theme.py discord off" sh -c 'tail --pid=$(pgrep -n -u $(id -u) -x Hyprland) -f /dev/null']])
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

-- After a restart your windows come back to where they were. Off with restoreWindows = false in hypr-vars.lua
if not os.getenv("CAELESTIA_TEST") and require("variables").restoreWindows ~= false then
    hl.on("hyprland.start", function()
        hl.exec_cmd("python3 $HOME/.config/quickshell/caelestia/assets/session.py start")
    end)
end

-- On French and Belgian keyboards the digits need Shift, so the desktops use the keys themselves there
if ({ fr = true, be = true })[(pc.keyboard or {}).layout or ""] then
    local vars, fn = require("variables"), require("utils.functions")
    for i = 1, 4 do
        local key = " + code:" .. (9 + i)
        hl.bind(vars.kbGoToWs .. key, fn.go_to_desktop(i))
        hl.bind(vars.kbMoveWinToWs .. key, fn.wsaction("move", "", i))
        hl.bind(vars.kbMoveWinToWsSilent .. key, fn.wsaction("move_silent", "", i))
    end
end

-- Your own extras
local mine = io.open(os.getenv("HOME") .. "/.config/caelestia/my.lua")
if mine then
    mine:close()
    require("my")
end
