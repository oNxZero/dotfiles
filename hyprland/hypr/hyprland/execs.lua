local vars = require("variables")
local fn   = require("utils.functions")

hl.on("hyprland.start", function()
    -- Keyring and auth
    hl.exec_cmd("/usr/libexec/pam_kwallet_init")

    -- Programs that others open over D-Bus ("show in folder", file picker) get the colours of the wallpaper too (env.lua).
    -- Taken back as soon as Hyprland is gone, KDE must never see it
    if not os.getenv("CAELESTIA_TEST") then
        hl.exec_cmd([[systemd-run --user --quiet --collect --setenv=XDG_CONFIG_DIRS sh -c 'systemctl --user set-environment "XDG_CONFIG_DIRS=$XDG_CONFIG_DIRS"; tail --pid=$(pgrep -n -u $(id -u) -x Hyprland) -f /dev/null; systemctl --user unset-environment XDG_CONFIG_DIRS']])
    end

    -- Clipboard history
    local clip = "bash " .. os.getenv("HOME") .. "/.local/share/caelestia-app/etc/xdg/quickshell/caelestia/assets/clip.sh"
    hl.exec_cmd("wl-paste --type text --watch " .. clip .. " store")
    hl.exec_cmd("wl-paste --type image --watch " .. clip .. " store")
    hl.exec_cmd("wl-paste --watch " .. clip .. " keep")

    -- Cursors
    hl.exec_cmd("hyprctl setcursor " .. vars.cursorTheme .. " " .. vars.cursorSize)
    hl.exec_cmd("gsettings set org.gnome.desktop.interface cursor-theme " .. vars.cursorTheme)
    hl.exec_cmd("gsettings set org.gnome.desktop.interface cursor-size " .. vars.cursorSize)

    -- Forward bluetooth media commands to MPRIS
    hl.exec_cmd("mpris-proxy")

    -- Start shell
    hl.exec_cmd("caelestia shell -d")

    -- The shell has its own password window. Only when that did not start, the one of KDE helps out
    hl.exec_cmd([[sh -c 'sleep 20; [ "$(caelestia shell password ready)" = true ] || exec /usr/libexec/kf6/polkit-kde-authentication-agent-1']])
end)

-- Resizer listeners
local function apply_resizer_rules(win)
    local match_str = function(pattern, field, exact)
        return function(w)
            return w[field] and string.find(w[field], pattern, 1, exact)
        end
    end
    local match_title = function(pattern, exact) return match_str(pattern, "title", exact) end
    local match_class = function(pattern, exact) return match_str(pattern, "class", exact) end

    local match_tag = function(tag)
        return function(w)
            for _, t in ipairs(w.tags) do
                if t == tag or t == tag .. "*" then
                    return true
                end
            end
            return false
        end
    end

    local float_center = {
        hl.dsp.window.float({ action = "on", window = win }),
        hl.dsp.window.center({ window = win }),
    }
    local pip_actions = fn.move_actions(win) or {}

    -- Bitwarden
    fn.resizer(win, match_class("Bitwarden", true), 20, 54, float_center)                                                -- Native app
    fn.resizer(win, match_title("^Extension: %(Bitwarden Password Manager%) %- Bitwarden", false), 20, 54, float_center) -- Firefox
    fn.resizer(win, match_class("nngceckbapebfimnlniiiahkandclblb", true), 20, 54, float_center)                         -- Chromium

    -- Picture in picture
    fn.resizer(win, match_title("^Picture[- ]in[- ][Pp]icture$", false), 0, 0, pip_actions)

    -- Tags, because window rules are unreliable
    fn.resizer(win, match_tag("float_60_70"), 60, 70, float_center)
    fn.resizer(win, match_tag("float_70_80"), 70, 80, float_center)
    fn.resizer(win, match_tag("float_50_60"), 50, 60, float_center)
end

hl.on("window.class", apply_resizer_rules)
hl.on("window.title", apply_resizer_rules)
hl.on("window.open", apply_resizer_rules)


-- Tag shenanigans, there is no way to only detect when a window's tags change
local lastTags = {}

local function tag_key(tags)
    local copy = {}
    for _, tag in ipairs(tags) do
        copy[#copy + 1] = tag:gsub("%*$", "")
    end
    table.sort(copy)
    return table.concat(copy, "\0")
end

hl.on("window.update_rules", function(win)
    local id = win.stable_id
    local key = tag_key(win.tags)
    if lastTags[id] == key then
        return
    end
    lastTags[id] = key
    apply_resizer_rules(win)
end)

hl.on("window.close", function(win)
    lastTags[win.stable_id] = nil
end)
