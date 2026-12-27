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

-- Four desktops over all monitors, like in KDE: 1 to 4 are the parts on the main monitor, 11 to 14 the ones on the next, and so on.
-- Only the main ones have names: the shell finds desktops by name, so no name may be there twice
local halves, last = {}, 0
if pc.main then halves[pc.main] = 0 end
if pc.top and pc.top ~= pc.main then halves[pc.top], last = 10, 10 end
for _, m in ipairs(pc.monitors or {}) do
    if pc.main and not halves[m.output] then
        last = last + 10
        halves[m.output] = last
    end
end
for i, name in ipairs({ "Code", "Game", "Goof", "Edit" }) do
    hl.workspace_rule({ workspace = tostring(i), monitor = pc.main, default_name = name, persistent = true, default = i == 1 })
    for monitor, base in pairs(halves) do
        if base > 0 then hl.workspace_rule({ workspace = tostring(base + i), monitor = monitor, persistent = true, default = i == 1 }) end
    end
end
