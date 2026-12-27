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
-- Hold a window with Super + mouse and press 1 to 4: it comes along, like in KDE. Hyprland itself lets go of a window at every key
-- press and can only grab it with a new click, so from then on it is moved along with the mouse here, until you let go of the button
local held -- { address, x, y (where the mouse holds it, 0 to 1), w, h, carried, tiled, pinned }
local follow

local function held_window()
    return held and hl.get_window("address:" .. held.address)
end

-- Something that would make the mouse jump
local function keep_mouse(action)
    local mouse = hl.get_cursor_pos()
    action()
    if mouse then hl.dispatch(hl.dsp.cursor.move({ x = math.floor(mouse.x), y = math.floor(mouse.y) })) end
end

-- A pinned window stays where it is while the desktops slide past behind it
local function pin(on)
    hl.dispatch(hl.dsp.window.pin({ action = on and "on" or "off", window = "address:" .. held.address }))
end

-- Below the mouse, on the monitor where the mouse is. Hyprland shifts a window when it changes desktops, so its real place is checked
local function to_mouse()
    local win, mouse, monitor = held_window(), hl.get_cursor_pos(), hl.get_monitor_at_cursor()
    if not win or not mouse then return end
    local here, id = monitor and monitor.active_workspace, "address:" .. held.address
    if here and win.workspace and win.workspace.id ~= here.id then
        keep_mouse(function()
            pin(false)
            hl.dispatch(hl.dsp.window.move({ workspace = here.id, window = id }))
            pin(true)
        end)
        win = held_window()
        if not win then return end
    end
    local x, y = math.floor(mouse.x - held.x * held.w), math.floor(mouse.y - held.y * held.h)
    if math.abs(win.at.x - x) > 1 or math.abs(win.at.y - y) > 1 then
        hl.dispatch(hl.dsp.window.move({ x = x, y = y, relative = false, window = id }))
    end
end

local function stop_following()
    if follow then follow:set_enabled(false) end
    follow = nil
end

-- While Hyprland itself drags the window: remember its size and where the mouse holds it, so nothing jumps when a number is pressed
local function remember()
    local win, mouse = held_window(), hl.get_cursor_pos()
    if not win or not mouse or not win.floating or win.size.x < 1 or win.size.y < 1 then return end
    held.w, held.h = win.size.x, win.size.y
    held.x, held.y = (mouse.x - win.at.x) / held.w, (mouse.y - win.at.y) / held.h
end

local function start_following()
    stop_following()
    follow = hl.timer(function()
        if not held_window() then
            stop_following()
        elseif held.carried then
            to_mouse()
        else
            remember()
        end
    end, { timeout = 4, type = "repeat" })
end

local function go(i)
    return function()
        local win, monitor = held_window(), hl.get_monitor_at_cursor()
        local here = monitor and monitor.active_workspace
        if not win or not here or not here.id or here.id < 1 or (win.fullscreen or 0) > 0 then
            return fn.wsaction("focus", "", i)()
        end
        if not held.carried then
            local id = "address:" .. held.address
            held.carried, held.tiled, held.pinned = true, not win.floating, win.pinned
            held.w, held.h = held.w or math.floor(win.size.x * 0.85), held.h or math.floor(win.size.y * 0.85)
            hl.dispatch(hl.dsp.window.set_prop({ prop = "no_anim", value = "1", window = id }))
            hl.dispatch(hl.dsp.window.float({ action = "enable", window = id }))
            hl.dispatch(hl.dsp.window.resize({ x = held.w, y = held.h, relative = false, window = id }))
            to_mouse()
            pin(true)
        end
        keep_mouse(function()
            hl.dispatch(hl.dsp.focus({ workspace = math.floor((here.id - 1) / 10) * 10 + i }))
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

-- Which window the mouse holds, and where
create_bind("SUPER + mouse:272", function()
    local win, mouse = hl.get_active_window(), hl.get_cursor_pos()
    held = nil
    if not win or not mouse or win.size.x < 1 or win.size.y < 1 then return end
    local dx, dy, near = mouse.x - win.at.x, mouse.y - win.at.y, 40 -- The gap next to a window counts too
    if dx < -near or dy < -near or dx > win.size.x + near or dy > win.size.y + near then return end
    held = { address = win.address, x = math.max(0, math.min(1, dx / win.size.x)), y = math.max(0, math.min(1, dy / win.size.y)) }
    start_following()
end, { non_consuming = true, transparent = true })
create_bind("mouse:272", function()
    stop_following()
    local win = held_window()
    if win and held.carried then
        local id = "address:" .. held.address
        to_mouse() -- Twice: the first one may only have changed the monitor
        to_mouse()
        if not held.pinned then pin(false) end
        hl.dispatch(hl.dsp.window.set_prop({ prop = "no_anim", value = "unset", window = id }))
        if held.tiled then hl.dispatch(hl.dsp.window.float({ action = "disable", window = id })) end
    end
    held = nil
end, { release = true, non_consuming = true, transparent = true, ignore_mods = true })

-- Previous/next desktop
local function step_to(action, step)
    return function()
        local ws = hl.get_active_workspace()
        local n = ws and ws.id and ws.id > 0 and (ws.id - 1) % 10 + 1 or 1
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

create_bind({ vars.kbMoveWindow, "SUPER + mouse:272" }, hl.dsp.window.drag(), mouse)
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
create_bind(vars.kbColorPicker, hl.dsp.exec_cmd("hyprpicker -a"))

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
