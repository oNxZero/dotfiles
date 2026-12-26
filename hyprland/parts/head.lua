-- Loaded last. What belongs to this one PC (monitors, keyboard, autostart) is in pc.lua next to this file.
-- Your own extras go into my.lua: the installer never touches that one.
local ok, pc = pcall(require, "pc")
if not ok then
    local there = io.open(os.getenv("HOME") .. "/.config/caelestia/pc.lua")
    if there then -- A typo in there must not go unnoticed
        there:close()
        local why = tostring(pc):gsub("'", ""):sub(1, 300)
        hl.on("hyprland.start", function()
            hl.exec_cmd("sleep 8; notify-send -u critical -a Hyprland 'There is a mistake in ~/.config/caelestia/pc.lua' '" .. why .. "'")
        end)
    end
    pc = {}
end

-- Monitors. Refresh rates you picked in the displays menu (Super+Shift+D) win
local picked, rates = pcall(dofile, (os.getenv("XDG_STATE_HOME") or os.getenv("HOME") .. "/.local/state") .. "/caelestia/displays.lua")
if not picked or type(rates) ~= "table" then rates = {} end
for _, m in ipairs(pc.monitors or {}) do
    m.mode = rates[m.output] or m.mode
    hl.monitor(m)
end
if pc.main then hl.config({ cursor = { default_monitor = pc.main } }) end

-- Four desktops on the main monitor, the one with the bar just has one (5)
for i, name in ipairs({ "Code", "Game", "Goof", "Edit" }) do
    hl.workspace_rule({ workspace = tostring(i), monitor = pc.main, default_name = name, persistent = true, default = i == 1 })
end
if pc.top then
    hl.workspace_rule({ workspace = "5", monitor = pc.top, persistent = true, default = true })
end
