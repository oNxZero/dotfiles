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
