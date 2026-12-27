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

-- Super+S hides all windows of a desktop on both monitors, until it is pressed there again or you pick one of its windows.
-- The windows stay where they are: every monitor only shows an empty desktop ("hidden-1" instead of 1) that knows which one belongs there
local gone, gone_file = {}, (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/caelestia-hidden-" .. (os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or "0")
local list = io.open(gone_file) -- Still known after Hyprland read its settings again
if list then
    for n in list:read("a"):gmatch("%d+") do gone[tonumber(n)] = true end
    list:close()
end
local function set_gone(n, value)
    if gone[n] == value then return end
    gone[n] = value
    local f = io.open(gone_file, "w")
    if not f then return end
    for k in pairs(gone) do f:write(k, "\n") end
    f:close()
end
require("utils.functions").unhide = function(n) set_gone(n, nil) end -- For a window you carry there (keybinds.lua)

local function put_away(ws) return ws and tonumber((ws.name or ""):match("^hidden%-(%d+)$")) end
-- Which desktop is that, 1 to 4, and is it the empty one
local function desk(ws)
    local empty = put_away(ws)
    local id = empty or ws and ws.id
    if id and id > 0 then return (id - 1) % 10 + 1, empty ~= nil end
end
local function shown()
    local m = hl.get_monitor("DP-2") or hl.get_monitors()[1]
    return desk(m and m.active_workspace)
end
-- Shows desktop n on a monitor, or the empty one in its place
local function show(m, n)
    local base = halves[m.name]
    local now, empty = desk(m.active_workspace)
    if not base or now == n and empty == (gone[n] or false) then return end
    m:set_workspace(gone[n] and "name:hidden-" .. base + n or base + n)
end

-- Not like going to another desktop: the windows sink towards the taskbar and fade, like minimizing in KDE, and rise again.
-- Only hiding and bringing back looks like that. From one desktop to another it slides sideways like always
local changed -- "up" or "side" while the look is not the normal one
local function looks(what, style, speed)
    changed = what
    hl.animation({ leaf = "workspaces", enabled = true, speed = speed or 5, bezier = "standard", style = style })
end
local function sideways(from, to) looks("side", to > from and "slidefade -100%" or "slidefade 100%") end

-- One monitor goes to another desktop: the others follow, whatever started it (keys, dots, Alt+Tab, all desktops)
hl.on("workspace.active", function(ws)
    if not ws or ws.special or not ws.monitor or not halves[ws.monitor.name] then return end
    local n, empty = desk(ws)
    if not n or n > 4 then return end
    if not empty then set_gone(n, nil) end -- Something went to one of its windows
    for _, m in ipairs(hl.get_monitors()) do
        if m.name ~= ws.monitor.name and m.active_workspace then show(m, n) end
    end
    if changed == "side" then
        looks()
    elseif changed == "up" then
        hl.timer(function()
            if changed == "up" then looks() end
        end, { timeout = 350, type = "oneshot" })
    end
end)

-- Everything that goes to a desktop or a window asks for this first, so here is known where it goes
local focus = hl.dsp.focus
hl.dsp.focus = function(to)
    local from, empty = shown()
    if not from or type(to) ~= "table" then return focus(to) end
    local id, picked = tonumber(to.workspace), false
    if not id and to.window then
        local win = type(to.window) == "string" and hl.get_window(to.window) or to.window
        id = type(win) ~= "string" and win.workspace and win.workspace.id
        picked = true
    end
    if not id or id < 1 or id > 14 then return focus(to) end
    local n = (id - 1) % 10 + 1
    if picked then set_gone(n, nil) end
    if gone[n] then
        for name, base in pairs(halves) do
            local m = base + n == id and hl.get_monitor(name)
            if m then
                if n ~= from then sideways(from, n) end
                show(m, n)
                return focus({ monitor = name })
            end
        end
    elseif empty then
        if n == from then looks("up", "slidefadevert -20%", 3) else sideways(from, n) end
    end
    return focus(to)
end

local function bring_back()
    local n, empty = shown()
    if not empty then return false end
    set_gone(n, nil)
    looks("up", "slidefadevert -20%", 3)
    for _, m in ipairs(hl.get_monitors()) do show(m, n) end
    return true
end
hl.bind("SUPER + S", function()
    if bring_back() then return end
    local n = shown()
    local any = false
    for _, w in ipairs(hl.get_windows()) do
        any = any or (w.workspace and w.workspace.id or 0) > 0 and desk(w.workspace) == n
    end
    if not any or n > 4 then return end
    set_gone(n, true)
    looks("up", "slidefadevert 20%", 3)
    for _, m in ipairs(hl.get_monitors()) do show(m, n) end
end)
-- A window that opens while everything is hidden, or comes back from being minimized, belongs to the real desktop
local function not_here(win)
    local id = win and put_away(win.workspace)
    if not id then return end
    hl.dispatch(hl.dsp.window.move({ workspace = id, window = "address:" .. win.address, follow = false }))
    bring_back()
    hl.dispatch(hl.dsp.focus({ window = "address:" .. win.address }))
end
hl.on("window.open", not_here)
hl.on("window.move_to_workspace", not_here)

-- Minimize: Super+A hides a window, Super+Shift+A brings the last hidden one back
local hidden = {}
hl.bind("SUPER + A", function()
    local win = hl.get_active_window()
    if not win then return end
    hidden[#hidden + 1] = win.address
    hl.dispatch(hl.dsp.window.move({ workspace = "special:minimized", follow = false }))
end)
hl.bind("SUPER + SHIFT + A", function()
    local open = {}
    for _, w in ipairs(hl.get_windows()) do
        if w.workspace and w.workspace.name == "special:minimized" then open[w.address] = true end
    end
    local address
    while #hidden > 0 and not address do
        local a = table.remove(hidden)
        if open[a] then address = a end
    end
    address = address or next(open) -- still works after a config reload
    local ws = hl.get_active_workspace()
    if address and ws then
        local desk = put_away(ws) or ws.id
        bring_back()
        hl.dispatch(hl.dsp.window.move({ workspace = desk, window = "address:" .. address }))
        hl.dispatch(hl.dsp.focus({ window = "address:" .. address }))
    end
end)

-- Super opens the start menu (Caelestia's own launcher key), Super+Space the Caelestia launcher
hl.bind("SUPER + Space", hl.dsp.global("caelestia:apps"))

-- Super+F1: all keys, Super+M: sound, Super+Shift+W: wallpapers
hl.bind("SUPER + F1", hl.dsp.global("caelestia:keys"))
hl.bind("SUPER + M", hl.dsp.global("caelestia:mixer"))
hl.bind("SUPER + SHIFT + W", hl.dsp.global("caelestia:wallpaperPicker"))
-- Super+Shift+D: displays, Super+Shift+N: quick notes
hl.bind("SUPER + SHIFT + D", hl.dsp.global("caelestia:displays"))
hl.bind("SUPER + SHIFT + N", hl.dsp.global("caelestia:notes"))
hl.bind("SUPER + SHIFT + B", hl.dsp.global("caelestia:shots")) -- Newest screenshots
hl.bind("SUPER + SHIFT + V", hl.dsp.global("caelestia:mic")) -- Microphone
-- Super+Escape: what uses the PC
hl.bind("SUPER + Escape", hl.dsp.global("caelestia:usage"))
-- Super+O: quick toggles, also with the mouse in the bottom right corner
hl.bind("SUPER + O", hl.dsp.global("caelestia:utilities"))

-- Super+Shift+P: the video that plays goes small into the corner, and back
hl.bind("SUPER + SHIFT + P", hl.dsp.exec_cmd("caelestia shell pin toggle"))
-- Something broke: works without the shell too
hl.bind("CTRL + SUPER + ALT + Z", hl.dsp.exec_cmd("$HOME/.local/bin/caelestia-fix ask"), { locked = false })

-- Super+G: all four desktops, like the grid view in KDE
hl.bind("SUPER + G", hl.dsp.global("caelestia:overview"))

-- Alt+Tab, the same list as in KDE. Letting go of Alt switches, whatever was pressed in between
hl.bind("ALT + TAB", hl.dsp.global("caelestia:switchNext"), { repeating = true })
hl.bind("ALT + SHIFT + TAB", hl.dsp.global("caelestia:switchPrev"), { repeating = true })
-- The key left of 1: only windows of the app you are in
hl.bind("ALT + code:49", hl.dsp.global("caelestia:switchApp"), { repeating = true })
-- By the key itself: "ALT_L" stays silent when Alt is up before Tab, and the list would stay open
hl.bind("code:64", hl.dsp.global("caelestia:switchDone"), { release = true, transparent = true, non_consuming = true, ignore_mods = true })
hl.bind("ALT + ALT_L", hl.dsp.global("caelestia:switchDone"), { release = true, transparent = true, non_consuming = true })
hl.bind("ALT + SHIFT + ALT_L", hl.dsp.global("caelestia:switchDone"), { release = true, transparent = true, non_consuming = true })

-- Games Caelestia does not know by itself (matters for the lower input lag switch)
hl.window_rule({ match = { class = "(?i).*(minecraft|lunarclient|sober).*" }, immediate = true })

-- If the shell ever crashes it restarts by itself. Its crash report waits in the taskbar instead of popping up over a game
hl.window_rule({ match = { class = "org.quickshell", initial_title = "quickshell" }, workspace = "special:minimized silent", no_initial_focus = true })

-- KDE open/save windows float in the middle
hl.window_rule({ match = { class = "org.freedesktop.impl.portal.desktop.kde" }, float = true, center = true, size = { 1150, 760 } })

-- Zoom
local zoom = 1
local function set_zoom(z)
    zoom = math.max(1, math.min(8, z))
    hl.config({ cursor = { zoom_factor = zoom } })
end
for _, key in ipairs({ "plus", "equal", "KP_Add" }) do -- Where + needs Shift, the = key does it
    hl.bind("SUPER + " .. key, function() set_zoom(zoom * 1.25) end, { repeating = true })
end
hl.bind("SUPER + minus", function() set_zoom(zoom / 1.25) end, { repeating = true })
hl.bind("SUPER + 0", function() set_zoom(1) end)

-- Volume in small steps, and the microphone, like in KDE
hl.bind("SHIFT + XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 1%+"), { repeating = true, locked = true })
hl.bind("SHIFT + XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 1%-"), { repeating = true, locked = true })
hl.bind("SUPER + XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true })

-- Copy text from the screen: drag over it, and it is in the clipboard
hl.bind("SUPER + SHIFT + T", hl.dsp.global("caelestia:screenshotText"))

-- Record a part of the screen, the same key again stops it
hl.bind("SUPER + SHIFT + R", hl.dsp.global("caelestia:record"))

-- Click a window to kill it
hl.bind("CTRL + SUPER + Escape", hl.dsp.exec_cmd("hyprctl kill"))

-- Menus over the whole screen: open and close softly. Small cards grow a little, full-screen ones only fade
hl.layer_rule({ match = { namespace = "caelestia-(clipboard|emoji|keys)" }, animation = "popin 92%" })
hl.layer_rule({ match = { namespace = "caelestia-(overview|switcher)" }, animation = "fade" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 3, bezier = "emphasizedDecel", style = "slide" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 2, bezier = "standard", style = "slide" })
hl.animation({ leaf = "fadeLayersIn", enabled = true, speed = 2, bezier = "emphasizedDecel" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 2, bezier = "standard" })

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
