local vars = require("variables")

-- Themes
-- hypr/bin has btop, cava and fastfetch in the colours of the wallpaper. Each folder only once, or this grows with every reload
local path = os.getenv("PATH") or "/usr/local/bin:/usr/bin"
for _, dir in ipairs({ "/.config/hypr/bin", "/.local/bin" }) do
    dir = os.getenv("HOME") .. dir
    if not (":" .. path .. ":"):find(":" .. dir .. ":", 1, true) then path = dir .. ":" .. path end
end
hl.env("PATH", path)
hl.env("QT_QPA_PLATFORMTHEME", "kde") -- keeps KDE apps looking like they do in KDE
hl.env("XDG_MENU_PREFIX", "plasma-")
-- Dolphin and other KDE apps get the colours of the wallpaper from here (assets/theme.py). KDE itself never looks there
local mine = (os.getenv("XDG_STATE_HOME") or os.getenv("HOME") .. "/.local/state") .. "/caelestia/kde"
local dirs = os.getenv("XDG_CONFIG_DIRS") or ""
if dirs == "" then dirs = "/etc/xdg" end
if not (":" .. dirs .. ":"):find(":" .. mine .. ":", 1, true) then dirs = mine .. ":" .. dirs end
hl.env("XDG_CONFIG_DIRS", dirs)
hl.env("KITTY_CONFIG_DIRECTORY", os.getenv("HOME") .. "/.config/hypr/kitty") -- the same for a kitty that another program opens
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("QT_AUTO_SCREEN_SCALE_FACTOR", "1")
hl.env("XCURSOR_THEME", vars.cursorTheme)
hl.env("XCURSOR_SIZE", vars.cursorSize)

-- Toolkit backends
hl.env("GDK_BACKEND", "wayland,x11")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("SDL_VIDEODRIVER", "wayland,x11,windows")
hl.env("CLUTTER_BACKEND", "wayland")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")

-- XDG specifications
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")

-- Others
hl.env("_JAVA_AWT_WM_NONREPARENTING", "1")
