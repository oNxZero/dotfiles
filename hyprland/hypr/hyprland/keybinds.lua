local vars = require("variables")
local fn   = require("utils.functions")


-- Flags
local locked           = { locked = true }
local mouse            = { mouse = true }
local release          = { release = true }
local repeating        = { repeating = true }
local locked_repeating = { locked = true, repeating = true }

local function normalise_keybind(key)
    return key:gsub("%s+", ""):lower()
end

local function valid_keybind(key)
    return type(key) == "string" and key:match("%S") ~= nil
end

local function repeating_unless_mouse(key)
    return not normalise_keybind(key):find("mouse", 1, true) and repeating or nil
end

local function flatten_keybinds(keybinds, keys)
    keys = keys or {}

    if type(keybinds) == "table" then
        for _, keybind in pairs(keybinds) do
            flatten_keybinds(keybind, keys)
        end
    elseif valid_keybind(keybinds) then
        keys[#keys + 1] = keybinds
    end

    return keys
end

local function create_bind(keybinds, action, flags)
    local get_flags = type(flags) == "function" and flags or function()
        return flags
    end

    for _, key in ipairs(flatten_keybinds(keybinds)) do
        hl.bind(key, action, get_flags(key))
    end
end

local function extend_keybind(base, suffix)
    return valid_keybind(base) and base .. " + " .. suffix or nil
end

-- Launcher
local launcher_default = normalise_keybind("SUPER + SUPER_L")
create_bind(
    vars.kbLauncher,
    hl.dsp.global("caelestia:launcher"),
    function(key)
        return normalise_keybind(key) == launcher_default and release or nil
    end
)

-- Misc
create_bind(vars.kbSession, hl.dsp.global("caelestia:session"))
create_bind(vars.kbShowSidebar, hl.dsp.global("caelestia:sidebar"))
create_bind(vars.kbClearNotifs, hl.dsp.global("caelestia:clearNotifs"), locked)
create_bind(vars.kbShowPanels, hl.dsp.global("caelestia:showall"))
create_bind(vars.kbLock, hl.dsp.global("caelestia:lock"))

-- Restore lock
create_bind(vars.kbRestoreLock, function()
    hl.dispatch(hl.dsp.exec_cmd("caelestia shell -d"))
    hl.dispatch(hl.dsp.global("caelestia:lock"))
end, locked)

-- Kill/restart
create_bind("CTRL + SUPER + SHIFT + R", hl.dsp.exec_cmd("caelestia shell -k"), release)
create_bind("CTRL + SUPER + ALT + R", hl.dsp.exec_cmd("caelestia shell -r -d"), release)

-- Your four desktops. The window stays on its monitor when it goes to another one
-- Dragging a window with Super + mouse, like in KDE. Hyprland's own dragging ends at every key press, so this does it instead: only
-- letting go of the mouse button puts the window down. Super can be released, and 1 to 4 bring the window to another desktop.
-- An outline shows where a tiled window will land. It is a real, empty window of the shell (modules/dropspot), so the others make room
local held -- { address, x, y (where the mouse holds it, 0 to 1), w, h, mx, my (where it was grabbed), lifted, tiled, pinned, spot }
local follow

-- What is being dragged is also in a file: Hyprland may read its settings again meanwhile (the shell does that shortly after you leave a
-- fullscreen game) and forgets everything in here. The window would stay floating and pinned for good
local instance = os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
local held_file = instance and (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/caelestia-held-" .. instance

local function remember()
    local f = held_file and io.open(held_file, "w")
    if not f then return end
    f:write("return {\n")
    for k, v in pairs(held) do
        if type(v) ~= "table" then f:write(("    %s = %s,\n"):format(k, type(v) == "string" and ("%q"):format(v) or tostring(v))) end
    end
    f:write("}\n")
    f:close()
end

local function by(address)
    return address and hl.get_window("address:" .. address)
end

local function on(address, action, args)
    args = args or {}
    args.window = "address:" .. address
    hl.dispatch(hl.dsp.window[action](args))
end

-- Something that would make the mouse jump
local function keep_mouse(action)
    local mouse = hl.get_cursor_pos()
    action()
    if mouse then hl.dispatch(hl.dsp.cursor.move({ x = math.floor(mouse.x), y = math.floor(mouse.y) })) end
end

local function desktop_at_mouse()
    local monitor = hl.get_monitor_at_cursor()
    local ws = monitor and monitor.active_workspace
    return ws and ws.id and ws.id > 0 and ws or nil
end

---- The outline

local function find_spot()
    for _, w in ipairs(hl.get_windows()) do
        if w.title == "caelestia-dropspot" then return w.address end
    end
end

local function hide_spot(address)
    if not by(address) then return end
    on(address, "set_prop", { prop = "no_anim", value = "1" }) -- Gone at once. Otherwise you see it shrink and fade over the windows
    on(address, "float", { action = "enable" })
    on(address, "move", { workspace = "special:dropspot", follow = false })
end

local function outside(win, mouse, gap)
    return math.max(win.at.x - gap - mouse.x, mouse.x - win.at.x - win.size.x - gap, win.at.y - gap - mouse.y, mouse.y - win.at.y - win.size.y - gap, 0)
end

-- The side of an area the mouse is closest to. Near a corner it keeps the one it has, so it doesn't flicker
local function side_at(area, mouse, current)
    local dx = (mouse.x - area.x) / area.w - 0.5
    local dy = (mouse.y - area.y) / area.h - 0.5
    local sides = { l = -dx, r = dx, u = -dy, d = dy }
    local best = "l"
    for side, d in pairs(sides) do
        if d > sides[best] then best = side end
    end
    return current and sides[best] - sides[current] < 0.06 and current or best
end

-- Takes the side of the window below the mouse that is closest to it
local function place_spot(ws, mouse)
    local spot = by(held.spot)
    if not spot then return end
    if not spot.floating then on(held.spot, "float", { action = "enable" }) end
    if not spot.workspace or spot.workspace.id ~= ws.id then
        on(held.spot, "set_prop", { prop = "no_anim", value = "1" })
        on(held.spot, "move", { workspace = ws.id, follow = false })
        local win = by(held.address)
        on(held.spot, "resize", { x = win.size.x, y = win.size.y, relative = false })
        on(held.spot, "move", { x = win.at.x, y = win.at.y, relative = false })
        on(held.spot, "set_prop", { prop = "no_anim", value = "unset" })
    end
    local below, distance
    for _, w in ipairs(hl.get_workspace_windows(ws.id)) do
        if not w.floating and w.address ~= held.spot and w.address ~= held.address then
            local d = outside(w, mouse, 0)
            if not distance or d < distance then below, distance = w, d end
        end
    end
    if below then
        held.area = { x = below.at.x, y = below.at.y, w = below.size.x, h = below.size.y }
        held.side = side_at(held.area, mouse)
        hl.dispatch(hl.dsp.layout("preselect " .. held.side))
    else
        held.area = nil
    end
    on(held.spot, "float", { action = "disable" })
    held.left = nil
end

-- Is the outline still right? It shares an area with the window it was put next to
local function spot_fits(spot, mouse)
    local a = held.area
    if not a then return outside(spot, mouse, 12) == 0 end
    local inside = mouse.x >= a.x - 12 and mouse.x <= a.x + a.w + 12 and mouse.y >= a.y - 12 and mouse.y <= a.y + a.h + 12
    return inside and side_at(a, mouse, held.side) == held.side
end

-- Moves the outline once the mouse is really somewhere else, not when it only brushes past another window
local function follow_spot(now)
    local spot, mouse, ws = held.tiled and by(held.spot), hl.get_cursor_pos(), desktop_at_mouse()
    if not spot or not mouse or not ws then return end
    if ws.has_fullscreen then
        if not spot.floating then hide_spot(held.spot) end
    elseif spot.floating or not spot.workspace or spot.workspace.id ~= ws.id then
        place_spot(ws, mouse)
    elseif spot_fits(spot, mouse) then
        held.left = nil
    else
        held.left = (held.left or 0) + 1
        if now or held.left > 30 then place_spot(ws, mouse) end
    end
end

---- The window

-- Below the mouse, on the monitor where the mouse is. Hyprland shifts a window when it changes desktops, so its real place is checked
local function to_mouse()
    local win, mouse, ws = by(held.address), hl.get_cursor_pos(), desktop_at_mouse()
    if not win or not mouse then return end
    if ws and win.workspace and win.workspace.id ~= ws.id then
        keep_mouse(function()
            on(held.address, "pin", { action = "off" })
            on(held.address, "move", { workspace = ws.id })
            on(held.address, "pin", { action = "on" })
        end)
        win = by(held.address)
        if not win then return end
    end
    local x, y = math.floor(mouse.x - held.x * held.w), math.floor(mouse.y - held.y * held.h)
    if math.abs(win.at.x - x) > 1 or math.abs(win.at.y - y) > 1 then
        on(held.address, "move", { x = x, y = y, relative = false })
    end
end

-- Pinned, so it stays where it is while the desktops slide past behind it
local function lift()
    local win, mouse, ws = by(held.address), hl.get_cursor_pos(), desktop_at_mouse()
    if not win or not mouse then return end
    held.lifted, held.tiled, held.pinned = true, not win.floating, win.pinned
    held.w, held.h = win.size.x, win.size.y
    if held.tiled then
        held.w, held.h = math.floor(held.w * 0.85), math.floor(held.h * 0.85)
        held.spot = find_spot()
    end
    remember()
    if held.tiled then
        local spot = by(held.spot)
        if spot and ws and win.workspace and ws.id == win.workspace.id and not ws.has_fullscreen then
            -- Shares its tile for a moment and then has it alone, so nothing else moves yet
            on(held.spot, "set_prop", { prop = "no_anim", value = "1" })
            if not spot.floating then on(held.spot, "float", { action = "enable" }) end
            on(held.spot, "move", { workspace = ws.id, follow = false })
            on(held.spot, "float", { action = "disable" })
        end
    end
    on(held.address, "set_prop", { prop = "no_anim", value = "1" })
    on(held.address, "float", { action = "enable" })
    on(held.address, "resize", { x = held.w, y = held.h, relative = false })
    to_mouse()
    on(held.address, "pin", { action = "on" })
    if by(held.spot) then on(held.spot, "set_prop", { prop = "no_anim", value = "unset" }) end
end

local function stop_following()
    if follow then follow:set_enabled(false) end
    follow = nil
end

local function put_down()
    stop_following()
    if held and held.lifted and by(held.address) then
        to_mouse() -- Twice: the first one may only have changed the monitor
        to_mouse()
        follow_spot(true)
        if not held.pinned then on(held.address, "pin", { action = "off" }) end
        on(held.address, "set_prop", { prop = "no_anim", value = "unset" })
        local win = by(held.address)
        if held.tiled and win and win.floating then on(held.address, "float", { action = "disable" }) end -- Shares the tile of the outline
    end
    if held and held.spot then hide_spot(held.spot) end -- and now has it alone
    if held and held.lifted and held_file then os.remove(held_file) end
    held = nil
end

local function start_following()
    follow = hl.timer(function()
        if not held or not by(held.address) then
            put_down()
        elseif held.lifted then
            to_mouse()
            follow_spot()
        else
            local now = hl.get_cursor_pos()
            if now and math.abs(now.x - held.mx) + math.abs(now.y - held.my) > 6 then lift() end
        end
    end, { timeout = 2, type = "repeat" })
end

-- The settings were read again in the middle of dragging: go on with it
local kept, before = pcall(dofile, held_file or "")
if kept and type(before) == "table" and before.address then
    held = before
    start_following()
end

local function pick_up()
    put_down()
    local win, mouse = hl.get_active_window(), hl.get_cursor_pos()
    if not win or not mouse or win.size.x < 1 or win.size.y < 1 or outside(win, mouse, 40) > 0 then return end
    if (win.fullscreen or 0) > 0 then return hl.dispatch(hl.dsp.window.drag()) end
    held = {
        address = win.address, mx = mouse.x, my = mouse.y,
        x = math.max(0.02, math.min(0.98, (mouse.x - win.at.x) / win.size.x)),
        y = math.max(0.02, math.min(0.98, (mouse.y - win.at.y) / win.size.y)),
    }
    start_following()
end

local function go(i)
    return function()
        local ws = desktop_at_mouse()
        if held and not held.lifted then lift() end
        if not held or not ws then return fn.wsaction("focus", "", i)() end
        if fn.unhide then fn.unhide(i) end -- Super+S hid that desktop, but you are bringing a window there
        keep_mouse(function()
            hl.dispatch(hl.dsp.focus({ workspace = math.floor((ws.id - 1) / 10) * 10 + i }))
        end)
    end
end

fn.go_to_desktop = go

for i = 1, 4 do
    local key = i
    create_bind(extend_keybind(vars.kbGoToWs, key), go(i))
    create_bind(extend_keybind(vars.kbMoveWinToWs, key), fn.wsaction("move", "", i))
    create_bind(extend_keybind(vars.kbMoveWinToWsSilent, key), fn.wsaction("move_silent", "", i))
end

create_bind("SUPER + mouse:272", pick_up)
create_bind("mouse:272", put_down, { release = true, non_consuming = true, transparent = true, ignore_mods = true })

-- Previous/next desktop
local function step_to(action, step)
    return function()
        local ws = hl.get_active_workspace()
        local id = ws and (ws.id or tonumber((ws.name or ""):match("^hidden%-(%d+)$"))) -- Super+S shows an empty "hidden-1" instead of 1
        local n = id and id > 0 and (id - 1) % 10 + 1 or 1
        local i = (n - 1 + step) % 4 + 1
        if action == "focus" then go(i)() else fn.wsaction(action, "", i)() end
    end
end
create_bind(vars.kbPrevWs, step_to("focus", -1), repeating_unless_mouse)
create_bind(vars.kbNextWs, step_to("focus", 1), repeating_unless_mouse)
create_bind(vars.kbMoveWinToWsNext, step_to("move", 1), repeating_unless_mouse)
create_bind(vars.kbMoveWinToWsPrev, step_to("move", -1), repeating_unless_mouse)

-- Move window to/from special workspace
create_bind(vars.kbMoveWinToWsSpecial, hl.dsp.window.move({ workspace = "special:special" }))
create_bind(vars.kbMoveWinFromWsSpecial, hl.dsp.window.move({ workspace = "e+0" }))

-- Window groups
create_bind(vars.kbWindowCycleNext, hl.dsp.window.cycle_next(), repeating)
create_bind(vars.kbWindowCyclePrev, hl.dsp.window.cycle_next({ next = false }), repeating)
create_bind(vars.kbWindowGroupCycleNext, hl.dsp.group.next(), repeating)
create_bind(vars.kbWindowGroupCyclePrev, hl.dsp.group.prev(), repeating)
create_bind(vars.kbToggleGroup, hl.dsp.group.toggle())
create_bind(vars.kbUngroup, hl.dsp.window.move({ out_of_group = true }))
create_bind(vars.kbGroupLockActive, hl.dsp.group.lock())

-- Window actions
for _, dir in ipairs({ "left", "right", "up", "down" }) do
    -- Super+arrows moves the window like KDE's tiling, Super+Shift+arrows moves focus
    create_bind("SUPER + " .. dir, hl.dsp.window.move({ direction = dir }))
    create_bind("SUPER + SHIFT + " .. dir, hl.dsp.focus({ direction = dir }))
end

create_bind(vars.kbWindowDecreaseWidth, fn.resize_active_window(-10, 0), repeating)
create_bind(vars.kbWindowIncreaseWidth, fn.resize_active_window(10, 0), repeating)
create_bind(vars.kbWindowDecreaseHeight, fn.resize_active_window(0, -10), repeating)
create_bind(vars.kbWindowIncreaseHeight, fn.resize_active_window(0, 10), repeating)

create_bind(vars.kbMoveWindow, hl.dsp.window.drag(), mouse)
create_bind({ vars.kbResizeWindow, "SUPER + mouse:273" }, hl.dsp.window.resize(), mouse)
create_bind(vars.kbCenterWindow, hl.dsp.window.center())
create_bind(vars.kbNormalizeWindow, function()
    hl.dispatch(hl.dsp.window.resize(fn.resize_by_screen(55, 70)))
    hl.dispatch(hl.dsp.window.center())
end)
create_bind(vars.kbWindowPip, function()
    local a = hl.get_active_window()
    if a then
        local pip = fn.move_actions(a) or {}
        if not a.floating then table.insert(pip, 1, hl.dsp.window.float()) end
        table.insert(pip, hl.dsp.window.pin({ action = "on", window = "address:" .. a.address }))

        for _, x in ipairs(pip) do
            hl.dispatch(x)
        end
    end
end)
create_bind(vars.kbPinWindow, hl.dsp.window.pin())
create_bind(vars.kbWindowFullscreen, hl.dsp.window.fullscreen({ mode = "fullscreen" }))
create_bind(vars.kbWindowBorderedFullscreen, hl.dsp.window.fullscreen({ mode = "maximized" }))
create_bind(vars.kbToggleWindowFloating, hl.dsp.window.float())
create_bind(vars.kbCloseWindow, hl.dsp.window.close())

-- Special workspace toggles
create_bind(vars.kbSpecialWs, fn.toggle("specialws"))
create_bind(vars.kbSystemMonitorWs, fn.toggle("sysmon"))
create_bind(vars.kbMusicWs, fn.toggle("music"))
create_bind(vars.kbCommunicationWs, fn.toggle("communication"))
create_bind(vars.kbTodoWs, fn.toggle("todo"))

-- Apps
create_bind(vars.kbTerminal, hl.dsp.exec_cmd(vars.terminal))
create_bind(vars.kbBrowser, hl.dsp.exec_cmd(vars.browser))
create_bind(vars.kbEditor, hl.dsp.exec_cmd(vars.editor))
create_bind(vars.kbFileExplorer, hl.dsp.exec_cmd(vars.fileExplorer))
create_bind(vars.kbAudioSettings, hl.dsp.exec_cmd(vars.audioSettings))

-- Utilities
create_bind(vars.kbScreenshot, hl.dsp.exec_cmd("caelestia screenshot"), locked)
create_bind(vars.kbScreenshotFreeze, hl.dsp.global("caelestia:screenshotFreeze"))
create_bind(vars.kbScreenshotRegion, hl.dsp.global("caelestia:screenshot"))
create_bind(vars.kbRecord, hl.dsp.exec_cmd("caelestia record"))
create_bind(vars.kbRecordSound, hl.dsp.exec_cmd("caelestia record -s"))
create_bind(vars.kbRecordRegion, hl.dsp.exec_cmd("caelestia record -r"))

-- Brightness
create_bind("XF86MonBrightnessUp", hl.dsp.global("caelestia:brightnessUp"), locked)
create_bind("XF86MonBrightnessDown", hl.dsp.global("caelestia:brightnessDown"), locked)

-- Media
create_bind({ vars.kbMediaToggle, "XF86AudioPlay", "XF86AudioPause" }, hl.dsp.global("caelestia:mediaToggle"), locked)
create_bind({ vars.kbMediaNext, "XF86AudioNext" }, hl.dsp.global("caelestia:mediaNext"), locked)
create_bind({ vars.kbMediaPrev, "XF86AudioPrev" }, hl.dsp.global("caelestia:mediaPrev"), locked)
create_bind({ vars.kbMediaStop, "XF86AudioStop" }, hl.dsp.global("caelestia:mediaStop"), locked)

-- Volume
create_bind({ vars.kbVolumeMute, "XF86AudioMute" }, hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), locked)
create_bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), locked)
create_bind(
    "XF86AudioRaiseVolume",
    hl.dsp.exec_cmd(
        "wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; wpctl set-volume -l " ..
        (vars.volumeMax / 100) .. " @DEFAULT_AUDIO_SINK@ " .. vars.volumeStep .. "%+"
    ),
    locked_repeating
)
create_bind(
    "XF86AudioLowerVolume",
    hl.dsp.exec_cmd(
        "wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; wpctl set-volume @DEFAULT_AUDIO_SINK@ " .. vars.volumeStep .. "%-"
    ),
    locked_repeating
)

-- Sleep
create_bind(vars.kbSleep, hl.dsp.exec_cmd(vars.sleepGestureCmd), locked)

-- Clipboard and emoji picker
create_bind(vars.kbClipboard, hl.dsp.global("caelestia:clipboard"))
create_bind(vars.kbClipboardDel, hl.dsp.exec_cmd("pkill fuzzel || caelestia clipboard -d"))
create_bind(vars.kbEmoji, hl.dsp.global("caelestia:emoji"))
create_bind(
    vars.kbClipboardPasteLatest,
    hl.dsp.exec_cmd('sleep 0.5s && ydotool type -d 1 "$(cliphist list | head -1 | cliphist decode)"'),
    locked
)

-- Testing
create_bind(
    "SUPER + ALT + F12",
    hl.dsp.exec_cmd(
        "notify-send -u low -i dialog-information-symbolic 'Test notification' " ..
        [["Here's a really long message to test truncation and wrapping\nYou can middle click or flick this notification to dismiss it!"]] ..
        " -a 'Shell' -A 'Test1=I got it!' -A 'Test2=Another action'"
    )
)
