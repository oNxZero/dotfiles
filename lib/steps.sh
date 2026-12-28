# shellcheck shell=bash
# The actual work. Every function runs through step() from ui.sh.

APP="$HOME/.local/share/caelestia-app"
ENGINE="$HOME/.local/share/caelestia-engine"
BUILD="$HOME/.cache/dotfiles-build"

has() { [[ " $WHAT " == *" $1 "* ]]; }
app() { [[ $'\n'"$APPS"$'\n' == *$'\n'"$1"$'\n'* ]]; }

has_flatpak() { command -v flatpak >/dev/null && flatpak info "$1" >/dev/null 2>&1; }

# Fedora's own Qt version: Quickshell only works with the one it was built with
qt_version() { rpm -q --qf '%{VERSION}' qt6-qtdeclarative 2>/dev/null; }

jobs_n() { # one job per 2 GB of memory, or big files run the PC out of it
    local mem cpu
    mem=$(($(awk '/MemAvailable/{print $2}' /proc/meminfo) / 2000000))
    cpu="$(nproc)"
    if [ "$mem" -lt 1 ]; then mem=1; fi
    echo $((mem < cpu ? mem : cpu))
}

# fetch REPO COMMIT FOLDER: exactly this version, nothing else
fetch() {
    mkdir -p "$3"
    git -C "$3" init -q
    if ! git -C "$3" cat-file -e "$2^{commit}" 2>/dev/null; then
        git -C "$3" fetch --depth 1 "$1" "$2"
    fi
    git -C "$3" checkout -q -f "$2"
    git -C "$3" clean -qfdx -e build
}

ini() { guard "$2"; python3 "$REPO/lib/ini.py" merge "$1" "$2"; }

# ---- packages

add_repos() {
    # includepkgs in there keeps these repos from replacing anything else
    sudo install -m 644 "$REPO/hyprland/hyprland-caelestia.repo" /etc/yum.repos.d/hyprland-caelestia.repo
}

install_packages() {
    local p=()
    mapfile -t p < <(sed 's/#.*//' "$@" | tr -s ' ' '\n' | sed '/^$/d' | sort -u)
    sudo dnf -y install --setopt=install_weak_deps=False "${p[@]}"
}

pkgs_hyprland() { install_packages "$REPO/packages/hyprland" "$REPO/packages/build"; }
pkgs_kde() { install_packages "$REPO/packages/kde"; }
pkgs_look() { install_packages "$REPO/packages/look"; }
pkgs_terminal() { install_packages "$REPO/packages/terminal"; }

# ---- the shell

build_quickshell() {
    local src="$BUILD/quickshell" stamp
    # The patch: microphones made by other apps, like the one of Easy Effects, count as microphones too
    stamp="$QUICKSHELL_COMMIT $(qt_version) $(sha256sum <"$REPO/hyprland/quickshell.patch" | cut -c1-12)"
    if [ -x "$ENGINE/quickshell" ] && [ "$(cat "$ENGINE/built" 2>/dev/null)" = "$stamp" ]; then return; fi
    fetch "$QUICKSHELL_REPO" "$QUICKSHELL_COMMIT" "$src"
    git -C "$src" apply "$REPO/hyprland/quickshell.patch"
    rm -rf "$src/build"
    cmake -S "$src" -B "$src/build" -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo -DDISTRIBUTOR="dotfiles" -DGIT_REVISION="$QUICKSHELL_COMMIT"
    nice cmake --build "$src/build" -j "$(jobs_n)"
    mkdir -p "$ENGINE"
    install -m 755 -s "$src/build/src/quickshell" "$ENGINE/quickshell.new"
    mv "$ENGINE/quickshell.new" "$ENGINE/quickshell"
    ln -sfn quickshell "$ENGINE/qs"
    "$ENGINE/quickshell" --version
    echo "$stamp" >"$ENGINE/built"
    rm -rf "$src/build"
}

build_shell() {
    local src="$BUILD/shell" new="$BUILD/new" stamp site
    stamp="$SHELL_COMMIT $SHAPES_COMMIT $CLI_COMMIT $(qt_version) $(sha256sum <"$REPO/hyprland/shell.patch") $(sha256sum <"$REPO/hyprland/caelestia/colours.txt")"
    if [ -d "$APP" ] && [ "$(cat "$APP/built" 2>/dev/null)" = "$stamp" ]; then return; fi
    fetch "$SHELL_REPO" "$SHELL_COMMIT" "$src"
    git -C "$src" apply "$REPO/hyprland/shell.patch"
    rm -rf "$src/build" "$new"
    cmake -S "$src" -B "$src/build" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib64 \
        -DCMAKE_INSTALL_SYSCONFDIR=/etc -DVERSION="$SHELL_VERSION" -DGIT_REVISION="$SHELL_COMMIT" -DDISTRIBUTOR="dotfiles"
    nice cmake --build "$src/build" -j "$(jobs_n)"
    DESTDIR="$new" cmake --install "$src/build"
    fetch "$SHAPES_REPO" "$SHAPES_COMMIT" "$BUILD/shapes"
    rm -rf "$BUILD/shapes/build"
    cmake -S "$BUILD/shapes" -B "$BUILD/shapes/build" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr -DINSTALL_QMLDIR=lib64/qt6/qml
    nice cmake --build "$BUILD/shapes/build" -j "$(jobs_n)"
    DESTDIR="$new" cmake --install "$BUILD/shapes/build"
    rm -rf "$BUILD/shapes/build"
    test -f "$new/usr/lib64/qt6/qml/M3Shapes/qmldir"
    fetch "$CLI_REPO" "$CLI_COMMIT" "$BUILD/cli"
    site="$new/usr/lib/python3/site-packages"
    mkdir -p "$site"
    cp -r "$BUILD/cli/src/caelestia" "$site/"
    mkdir -p "$site/caelestia/data/schemes/kitty/macchiato"
    cp "$REPO/hyprland/caelestia/colours.txt" "$site/caelestia/data/schemes/kitty/macchiato/dark.txt"
    test -f "$new/etc/xdg/quickshell/caelestia/shell.qml"
    echo "$stamp" >"$new/built"
    rm -rf "$APP.old"
    if [ -d "$APP" ]; then mv "$APP" "$APP.old"; fi
    mkdir -p "$(dirname "$APP")"
    mv "$new" "$APP"
    rm -rf "$src/build"
}

build_in_container() {
    local share="$HOME/.local/share"
    mkdir -p "$APP" "$ENGINE" "$BUILD" "$STATE"
    # Your own user is root in there. It only sees the folders it needs
    # shellcheck disable=SC2016,SC2046
    podman run --rm --security-opt label=disable -e HOME="$HOME" -e IN_CONTAINER=1 -e QT="$(qt_version)" \
        -v "$REPO:$REPO:ro" -v "$share:$share" -v "$BUILD:$BUILD" -v "$STATE:$STATE" \
        "registry.fedoraproject.org/fedora:$(rpm -E %fedora)" bash -euo pipefail -c '
            repo="$1"; shift
            cp "$repo/hyprland/hyprland-caelestia.repo" /etc/yum.repos.d/
            dnf -yq install --setopt=install_weak_deps=False "$@"
            have="$(rpm -q --qf "%{VERSION}" qt6-qtdeclarative)"
            [ "$have" = "$QT" ] || { echo "The container has Qt $have, this PC has $QT. Try again later"; exit 1; }
            exec "$repo/install.sh" --rebuild' bash "$REPO" findutils gawk which $(sed 's/#.*//' "$REPO/packages/build")
}

build_headset() { # Reads the battery of wireless headsets. The one in Fedora does not know the newer ones
    local src="$BUILD/headset"
    if [ ! -x "$ENGINE/headsetcontrol" ] || [ "$(cat "$ENGINE/headset-built" 2>/dev/null)" != "$HEADSET_COMMIT" ]; then
        fetch "$HEADSET_REPO" "$HEADSET_COMMIT" "$src"
        rm -rf "$src/build"
        cmake -S "$src" -B "$src/build" -G Ninja -DCMAKE_BUILD_TYPE=Release -DBUILD_UNIT_TESTS=OFF
        nice cmake --build "$src/build" -j "$(jobs_n)"
        mkdir -p "$ENGINE"
        install -m 755 -s "$src/build/headsetcontrol" "$ENGINE/headsetcontrol"
        "$ENGINE/headsetcontrol" -u | grep -v '^Generating' >"$ENGINE/70-headsets.rules"
        echo "$HEADSET_COMMIT" >"$ENGINE/headset-built"
        rm -rf "$src/build"
    fi
    # Lets you, and not only root, talk to the headset
    sudo install -D -m 644 "$ENGINE/70-headsets.rules" /etc/udev/rules.d/70-headsets.rules
    sudo udevadm control --reload || true
    sudo udevadm trigger --subsystem-match=hidraw || true
}

link_tools() {
    # The night light and the text reader are looked up next to the engine
    mkdir -p "$ENGINE"
    ln -sfn /usr/bin/wlsunset "$ENGINE/wlsunset"
    ln -sfn /usr/bin/tesseract "$ENGINE/tesseract"
    if [ -d "$ENGINE/tessdata" ] && [ ! -L "$ENGINE/tessdata" ]; then rm -rf "$ENGINE/tessdata"; fi
    ln -sfn /usr/share/tesseract/tessdata "$ENGINE/tessdata"
    guard "$HOME/.config/quickshell/caelestia"
    mkdir -p "$HOME/.config/quickshell"
    ln -sfn "$APP/etc/xdg/quickshell/caelestia" "$HOME/.config/quickshell/caelestia"
    put "$REPO/hyprland/bin/caelestia" "$HOME/.local/bin/caelestia"
    put "$REPO/hyprland/bin/caelestia-fix" "$HOME/.local/bin/caelestia-fix"
    chmod +x "$HOME/.local/bin/caelestia" "$HOME/.local/bin/caelestia-fix"
    echo "$REPO" >"$STATE/repo"
}

config_hyprland() {
    local c="$HOME/.config" f
    put "$REPO/hyprland/hypr" "$c/hypr"
    cp "$c/hypr/scheme/default.lua" "$c/hypr/scheme/current.lua"
    sed -i "s|@HOME@|$HOME|" "$c/hypr/xdph.conf"
    for f in hypr-user.lua cli.json colours.txt terminal share; do
        put "$REPO/hyprland/caelestia/$f" "$c/caelestia/$f"
    done
    # You may have changed these two. Then they stay, and the new one lies next to it
    for f in hypr-vars.lua shell.json; do
        if [ ! -e "$c/caelestia/$f" ] || [ "$(sha256sum <"$c/caelestia/$f")" = "$(cat "$STATE/$f.sum" 2>/dev/null)" ]; then
            put "$REPO/hyprland/caelestia/$f" "$c/caelestia/$f"
        else
            put "$REPO/hyprland/caelestia/$f" "$c/caelestia/$f.new"
            echo "$c/caelestia/$f was changed by you and stays. The new one is $f.new"
        fi
    done
    chmod 700 "$c/caelestia/terminal" "$c/caelestia/share"
    # Two or more monitors: the bar goes on the other one, the taskbar stays on the main one
    python3 - "$c/caelestia/shell.json" "$PC" <<'PY'
import json, sys
path, pc = sys.argv[1], json.loads(sys.argv[2])
d = json.load(open(path))
d.setdefault("bar", {})["excludedScreens"] = [pc["main"]] if pc.get("top") else []
json.dump(d, open(path, "w"), indent=4)
PY
    for f in hypr-vars.lua shell.json; do
        [ -e "$c/caelestia/$f.new" ] || sha256sum <"$c/caelestia/$f" >"$STATE/$f.sum"
    done
    if [ ! -e "$c/caelestia/pc.lua" ] || [ "$NEWPC" = 1 ]; then
        guard "$c/caelestia/pc.lua"
        python3 "$REPO/lib/monitors.py" pc "$PC" >"$c/caelestia/pc.lua"
    fi
    if [ ! -e "$c/caelestia/my.lua" ]; then
        guard "$c/caelestia/my.lua"
        printf '%s\n' '-- Your own Hyprland extras. The installer never changes this file.' '-- hl.bind("SUPER + F9", hl.dsp.exec_cmd("kcalc"))' >"$c/caelestia/my.lua"
    fi
    put "$REPO/hyprland/hyprland-portals.conf" "$c/xdg-desktop-portal/hyprland-portals.conf"
    put "$REPO/hyprland/fuzzel.ini" "$c/fuzzel/fuzzel.ini"
    # Files open in the same apps as in KDE. Without this Hyprland takes any app that can, like a game launcher for zip files.
    # What you picked yourself (~/.config/mimeapps.list) still comes first
    f="$HOME/.local/share/applications/hyprland-mimeapps.list"
    if [ -e /usr/share/applications/kde-mimeapps.list ]; then
        guard "$f"
        mkdir -p "$(dirname "$f")"
        ln -sfn /usr/share/applications/kde-mimeapps.list "$f"
    fi
}

config_wallpaper() {
    local dir="$HOME/Pictures/Wallpapers"
    mkdir -p "$dir"
    if [ "$WALLPAPER" = default ]; then
        [ -e "$dir/macchiato.png" ] || cp "$REPO/look/wallpaper.png" "$dir/macchiato.png"
    fi
    cp --update=none "$REPO"/look/wallpapers/* "$dir/" # some for every colour theme
    if has hyprland; then
        guard "$HOME/.local/state/caelestia/scheme.json"
        guard "$HOME/.local/state/caelestia/wallpaper"
        "$HOME/.local/bin/caelestia" scheme set -n kitty -f macchiato -m dark
        "$HOME/.local/bin/caelestia" wallpaper -f "$(wallpaper_file)"
    fi
}

wallpaper_file() {
    if [ "$WALLPAPER" = default ]; then echo "$HOME/Pictures/Wallpapers/macchiato.png"; else echo "$WALLPAPER"; fi
}

check_hyprland() {
    XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-$(mktemp -d)}" Hyprland --verify-config --config "$HOME/.config/hypr/hyprland.lua" | tee /dev/stderr | grep -q "config ok"
}

login_screen() {
    # A minimal Fedora has none
    if [ ! -e /etc/systemd/system/display-manager.service ]; then
        sudo dnf -y install sddm
        sudo systemctl enable sddm
        sudo systemctl set-default graphical.target
    fi
    login_wait
}

# SDDM and Plasma's login screen can still hold the graphics card when Hyprland starts. With a second one in the PC that ends in a
# black screen, so the login waits for them. Both read this file of your shell first
login_wait() {
    local f
    case "$(basename "$(readlink -f /etc/systemd/system/display-manager.service)")" in
        sddm.service | plasmalogin.service) ;;
        *) return 0 ;;
    esac
    case "$(getent passwd "$(id -u)" | cut -d: -f7)" in
        */bash)
            f="$HOME/.bash_profile"
            # Bash reads only the first of these, so a new .bash_profile would switch the other ones off
            if [ ! -e "$f" ]; then
                if [ -e "$HOME/.bash_login" ]; then f="$HOME/.bash_login"; elif [ -e "$HOME/.profile" ]; then f="$HOME/.profile"; fi
            fi
            ;;
        */zsh) f="$HOME/.zprofile" ;;
        *) return 0 ;;
    esac
    if grep -qs "^# Hyprland login only: wait" "$f"; then return 0; fi
    guard "$f"
    { [ ! -s "$f" ] || echo; cat "$REPO/hyprland/parts/login-wait.sh"; } >>"$f"
}

# ---- colours, icons, mouse pointer

look_icons() {
    local src="$BUILD/colloid"
    if [ ! -d "$HOME/.local/share/icons/Colloid-Dark" ]; then
        [ -d "$src/.git" ] || git clone -q --depth 1 "$COLLOID_REPO" "$src"
        mkdir -p "$HOME/.local/share/icons"
        "$src/install.sh" -d "$HOME/.local/share/icons"
    fi
    pointer
}

pointer() {
    if [ ! -d "$HOME/.icons/Bibata-Modern-Ice" ] && [ ! -d /usr/share/icons/Bibata-Modern-Ice ]; then
        mkdir -p "$HOME/.icons"
        curl -fsSL --retry 3 "$BIBATA_URL" | tar -xJ -C "$HOME/.icons"
    fi
}

look_colours() {
    local c="$HOME/.config" tmp
    put "$REPO/look/CatppuccinMacchiato.colors" "$HOME/.local/share/color-schemes/CatppuccinMacchiato.colors"
    guard "$c/kcminputrc"
    guard "$c/gtk-3.0/settings.ini"
    guard "$c/gtk-4.0/settings.ini"
    tmp="$(mktemp)"
    # The colours themselves have to be in kdeglobals too, that is where apps read them
    { grep -v '^\[General\]' "$REPO/look/CatppuccinMacchiato.colors" | grep -vE '^(ColorScheme|Name|shadeSortColumn)='; cat "$REPO/look/kdeglobals"; } >"$tmp"
    # A fresh Fedora has light toolbar colours in there. These colours have none of their own, so they have to go
    guard "$c/kdeglobals"
    if [ -e "$c/kdeglobals" ]; then python3 "$REPO/lib/ini.py" drop "$c/kdeglobals" '[Colors:Header]'; fi
    ini "$tmp" "$c/kdeglobals"
    printf '[Mouse]\ncursorTheme=Bibata-Modern-Ice\n' >"$tmp"
    ini "$tmp" "$c/kcminputrc"
    printf '[Settings]\ngtk-application-prefer-dark-theme=true\ngtk-icon-theme-name=Colloid-Dark\ngtk-cursor-theme-name=Bibata-Modern-Ice\ngtk-cursor-theme-size=24\n' >"$tmp"
    ini "$tmp" "$c/gtk-3.0/settings.ini"
    ini "$tmp" "$c/gtk-4.0/settings.ini"
    rm -f "$tmp"
}

# ---- KDE

in_plasma() { pgrep -xu "$(id -u)" plasmashell >/dev/null; }

# The dots for the desktops need a compiled part, which has to match the installed KDE
build_kara() {
    local stamp lib="$HOME/.local/lib64"
    stamp="$KARA_COMMIT $(rpm -q --qf '%{version}' kwin) $(rpm -q --qf '%{version}' qt6-qtbase)"
    if [ -f "$lib/qml/org/dhruv8sh/kara/libkaraplugin.so" ] && [ "$(cat "$STATE/kara" 2>/dev/null)" = "$stamp" ]; then return; fi
    install_packages "$REPO/packages/kde-build"
    fetch "$KARA_REPO" "$KARA_COMMIT" "$BUILD/kara"
    rm -rf "$BUILD/kara/build"
    cmake -S "$BUILD/kara" -B "$BUILD/kara/build" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$HOME/.local" -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF
    nice cmake --build "$BUILD/kara/build" -j "$(jobs_n)"
    guard "$lib/libkara.so"
    guard "$lib/qml/org/dhruv8sh/kara"
    cmake --install "$BUILD/kara/build/plugin"
    rm -rf "$BUILD/kara/build"
    test -f "$lib/qml/org/dhruv8sh/kara/libkaraplugin.so"
    echo "$stamp" >"$STATE/kara"
}

config_kde() {
    local c="$HOME/.config" share="$HOME/.local/share" running="" tmp act="" two launchers
    tmp="$(mktemp -d)"
    put "$REPO/kde/plasmoids/luisbocanegra.panel.colorizer" "$share/plasma/plasmoids/luisbocanegra.panel.colorizer"
    put "$REPO/kde/plasmoids/org.dhruv8sh.kara" "$share/plasma/plasmoids/org.dhruv8sh.kara"
    put "$REPO/kde/kara.sh" "$c/plasma-workspace/env/kara.sh"
    put "$REPO/kde/look-and-feel/a2n.kuro" "$share/plasma/look-and-feel/a2n.kuro"
    put "$REPO/kde/tabbox/modern_informative" "$share/kwin/tabbox/modern_informative"

    # Both write their files again when they end, so they have to be gone first
    if in_plasma; then
        running=1
        systemctl --user stop plasma-plasmashell.service || kquitapp6 plasmashell || true
        systemctl --user stop plasma-kglobalaccel.service || true
        sleep 1
    fi

    if [ -e "$c/kactivitymanagerdrc" ]; then act="$(sed -n 's/^\([0-9a-f-]\{36\}\)=.*/\1/p' "$c/kactivitymanagerdrc" | head -1)"; fi
    if [ -z "$act" ]; then
        act="$(cat /proc/sys/kernel/random/uuid)"
        guard "$c/kactivitymanagerdrc"
        printf '[activities]\n%s=Default\n\n[main]\ncurrentActivity=%s\n' "$act" "$act" >"$c/kactivitymanagerdrc"
    fi
    two="$(python3 -c 'import json, sys; print(1 if json.loads(sys.argv[1]).get("top") else 0)' "$PC")"
    launchers="applications:systemsettings.desktop,applications:org.kde.dolphin.desktop,preferred://browser"
    if [ -e /usr/share/applications/kitty.desktop ]; then launchers+=",applications:kitty.desktop"; fi
    if has_flatpak com.spotify.Client; then launchers+=",applications:com.spotify.Client.desktop"; fi
    if has_flatpak com.discordapp.Discord; then launchers+=",applications:com.discordapp.Discord.desktop"; fi
    guard "$c/plasma-org.kde.plasma.desktop-appletsrc"
    sed -e "s|@ACTIVITY@|$act|; s|@TOPSCREEN@|$two|; s|@LAUNCHERS@|$launchers|; s|@WALLPAPER@|$(wallpaper_file | sed 's/[&|\\]/\\&/g')|" \
        "$REPO/kde/panels.template" >"$c/plasma-org.kde.plasma.desktop-appletsrc"
    if [ "$two" = 0 ]; then python3 "$REPO/lib/ini.py" drop "$c/plasma-org.kde.plasma.desktop-appletsrc" '[Containments][142]'; fi
    guard "$c/plasmashellrc"
    python3 "$REPO/lib/ini.py" drop "$c/plasmashellrc" '[PlasmaViews]'
    ini "$REPO/kde/plasmashellrc" "$c/plasmashellrc"
    ini "$REPO/kde/kwinrc" "$c/kwinrc"
    ini "$REPO/kde/breezerc" "$c/breezerc"
    ini "$REPO/kde/krunnerrc" "$c/krunnerrc"
    ini "$REPO/kde/kglobalshortcutsrc" "$c/kglobalshortcutsrc"
    if [ -n "$running" ]; then
        guard "$c/plasma-workspace/env/dotfiles-shortcuts.sh"
        shortcuts_at_login "$c/kglobalshortcutsrc"
    fi
    python3 "$REPO/lib/monitors.py" rules "$PC" "$REPO/kde/kwinrulesrc" >"$tmp/rules"
    ini "$tmp/rules" "$c/kwinrulesrc"
    printf '[KSplash]\nTheme=a2n.kuro\n' >"$tmp/splash"
    ini "$tmp/splash" "$c/ksplashrc"
    rm -rf "$tmp"

    if [ -n "$running" ]; then
        systemctl --user start plasma-kglobalaccel.service || true
        systemctl --user start plasma-plasmashell.service || true
        dbus-send --session --type=method_call --dest=org.kde.KWin /KWin org.kde.KWin.reconfigure || true
    fi
}

# ---- terminal and apps

config_terminal() {
    local f
    for f in kitty/kitty.conf kitty/hyde.conf kitty/theme.conf fastfetch/config.jsonc cava/config cava/shaders btop/btop.conf btop/themes/monochrome.theme; do
        put "$REPO/terminal/$f" "$HOME/.config/$f"
    done
}

# ---- terminal tools and shortcuts

pkgs_tools() { install_packages "$REPO/packages/tools"; }

config_tools() {
    local rc="$HOME/.bashrc"
    put "$REPO/terminal/bat/config" "$HOME/.config/bat/config"
    put "$REPO/terminal/tools.sh" "$HOME/.local/bin/tools" # lists all of them
    chmod 755 "$HOME/.local/bin/tools"
    # In a file of its own, so your .bashrc stays yours
    put "$REPO/terminal/shortcuts.sh" "$HOME/.bashrc.d/dotfiles.sh"
    # Fedora's .bashrc reads that folder already. Others get one line at the end
    if ! grep -qs 'bashrc\.d' "$rc"; then
        guard "$rc"
        printf '\n%s\n' '[ -f ~/.bashrc.d/dotfiles.sh ] && . ~/.bashrc.d/dotfiles.sh' >>"$rc"
    fi
    fetch "$PIPES_REPO" "$PIPES_COMMIT" "$BUILD/pipes"
    put "$BUILD/pipes/pipes.sh" "$HOME/.local/bin/pipes"
    chmod 755 "$HOME/.local/bin/pipes"
}

# ---- my own tools

mytool() { [[ $'\n'"$MYTOOLS"$'\n' == *$'\n'"$1"$'\n'* ]]; }

install_mytools() {
    local t repo commit needs dir
    install_packages "$REPO/packages/mytools"
    if mytool dumpy; then sudo dnf -y install tcpdump; fi
    for t in county pinger snaky dumpy finder; do
        mytool "$t" || continue
        repo="${t^^}_REPO" commit="${t^^}_COMMIT" needs="${t^^}_NEEDS"
        dir="$HOME/.local/share/dotfiles-tools/$t"
        guard "$dir"
        if [ -f "$REPO/mytools/$t.py" ]; then # These two have no repo of their own
            rm -rf "$dir"
            mkdir -p "$dir/lib"
            cp "$REPO/mytools/$t.py" "$dir/"
        else
            fetch "${!repo}" "${!commit}" "$BUILD/$t"
            rm -rf "$dir"
            mkdir -p "$dir/lib"
            cp "$BUILD/$t/$t.py" "$BUILD/$t/LICENSE" "$dir/"
        fi
        # shellcheck disable=SC2086
        if [ -n "${!needs:-}" ]; then python3 -m pip install -q --no-input --disable-pip-version-check --target "$dir/lib" ${!needs}; fi
        guard "$HOME/.local/bin/$t"
        mkdir -p "$HOME/.local/bin"
        rm -f "$HOME/.local/bin/$t"
        printf '#!/bin/sh\nPYTHONPATH="%s" exec python3 "%s" "$@"\n' "$dir/lib" "$dir/$t.py" >"$HOME/.local/bin/$t"
        chmod 755 "$HOME/.local/bin/$t"
    done
}

install_apps() {
    local flat=() rpm=() a
    while read -r a; do
        case "$a" in
            Discord) flat+=(com.discordapp.Discord) ;;
            Spotify) flat+=(com.spotify.Client) ;;
            "GPU Screen Recorder") flat+=(com.dec05eba.gpu_screen_recorder) ;;
            Steam) rpm+=(steam) ;;
            "Easy Effects") rpm+=(easyeffects) ;;
            KeePassXC) rpm+=(keepassxc) ;;
            Nextcloud) rpm+=(nextcloud-client) ;;
        esac
    done <<<"$APPS"
    if app Steam; then
        sudo dnf -y install "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm" \
            "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm"
    fi
    [ "${#rpm[@]}" = 0 ] || sudo dnf -y install "${rpm[@]}"
    if [ "${#flat[@]}" != 0 ]; then
        command -v flatpak >/dev/null || sudo dnf -y install flatpak
        flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
        flatpak install --user -y --noninteractive flathub "${flat[@]}"
    fi
}
