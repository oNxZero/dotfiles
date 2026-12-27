-- Your choices on top of ~/.config/hypr/variables.lua. An empty "" turns a key off.
return {
    terminal = os.getenv("HOME") .. "/.config/caelestia/terminal", -- kitty, reachable for the Agents tab
    browser = "firefox",
    editor = "kate",
    fileExplorer = "dolphin",
    audioSettings = "systemsettings kcm_pulseaudio",
    cursorTheme = "Bibata-Modern-Ice",
    cursorSize = 24,
    volumeStep = 5,
    windowOpacity = 0.98,
    singleWindowGapsOut = 10, -- A window that is alone sits as close to the edge as two next to each other
    sleepGestureCmd = "systemctl suspend",

    -- Same as KDE
    kbTerminal = "SUPER + Q",
    kbCloseWindow = { "SUPER + W", "ALT + F4" },
    kbWindowBorderedFullscreen = "SUPER + D",
    kbEditor = "SUPER + K",
    kbScreenshotFreeze = "SUPER + SHIFT + S",

    -- Moved out of the way of your KDE keys
    kbBrowser = "SUPER + B",
    kbShowPanels = "SUPER + SHIFT + G", -- Super+G shows all desktops like in KDE
    kbToggleWindowFloating = { "SUPER + T", "SUPER + ALT + Space" },
    kbWindowDecreaseWidth = "SUPER + ALT + Left",
    kbWindowIncreaseWidth = "SUPER + ALT + Right",
    kbWindowDecreaseHeight = "SUPER + ALT + Up",
    kbWindowIncreaseHeight = "SUPER + ALT + Down",

    -- Off: Discord and Spotify are normal windows; recording stays with GPU Screen Recorder. Super+S is in hypr-user.lua
    kbCommunicationWs = "",
    kbMusicWs = "",
    kbSpecialWs = "",
    kbTodoWs = "",
    kbRecord = "",
    kbRecordSound = "",
    kbRecordRegion = "",
    kbSleep = "",

    -- Alt+Tab is the switcher with previews, see hypr-user.lua
    kbWindowCycleNext = "",
    kbWindowCyclePrev = "",
    kbClipboardPasteLatest = "",
}
