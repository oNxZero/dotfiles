#!/bin/bash
# Sets up a Fedora PC like mine: Hyprland with the Caelestia shell, my KDE layout, or both.
set -uo pipefail
REPO="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
STATE="$HOME/.local/state/dotfiles"
LOG="$STATE/install.log"
YES=0 DRY=0 NEWPC=0 WHAT="" APPS="" MYTOOLS="" MYTOOLS_SET=0 WALLPAPER=default BACKUP="" FAILED=()
PC='{"keyboard": {"layout": "us", "variant": "", "model": ""}}'
. "$REPO/versions.sh"
. "$REPO/lib/ui.sh"
. "$REPO/lib/backup.sh"
. "$REPO/lib/steps.sh"

usage() {
    cat <<'END'
./install.sh                  asks what you want, then does it

Without questions:
  --yes                       take the default answers
  --only LIST                 hyprland,kde,look,terminal,tools (comma between)
  --apps LIST                 Discord,Spotify,Steam,"Easy Effects",KeePassXC,Nextcloud,"GPU Screen Recorder"
  --mytools LIST              county,pinger,snaky,dumpy,finder or none
  --wallpaper FILE            your own picture

Other things:
  --dry-run                   only show what would happen
  --undo                      put all files back to before the last run
  --rebuild                   build the shell again, for example after a big Fedora update
  --help                      this text
END
}

MODE=install
while [ $# -gt 0 ]; do
    case "$1" in
        --yes | -y) YES=1 ;;
        --only) WHAT="${2//,/ }"; shift ;;
        --apps) APPS="$(tr ',' '\n' <<<"$2")"; shift ;;
        --mytools) MYTOOLS_SET=1; [ "${2:-}" = none ] || MYTOOLS="$(tr ',' '\n' <<<"${2:-}")"; shift ;;
        --wallpaper) WALLPAPER="$(realpath -- "$2")" || exit 1; shift ;;
        --dry-run) DRY=1 ;;
        --undo) MODE=undo ;;
        --rebuild) MODE=rebuild ;;
        --help | -h) usage; exit 0 ;;
        *) usage; exit 1 ;;
    esac
    shift || { usage; exit 1; }
done
for w in $WHAT; do [[ " hyprland kde look terminal tools " == *" $w "* ]] || die "--only does not know '$w'."; done
for w in $MYTOOLS; do [[ " county pinger snaky dumpy finder " == *" $w "* ]] || die "--mytools does not know '$w'."; done
[ "$WALLPAPER" = default ] || [ -f "$WALLPAPER" ] || die "There is no picture at $WALLPAPER"

mkdir -p "$STATE"
: >"$LOG"

# ---- can this work here?

[ "$(id -u)" != 0 ] || [ -n "${IN_CONTAINER:-}" ] || die "Run this as your normal user, not as root. It asks for your password when it needs it."

if [ "$MODE" = undo ]; then undo; exit; fi
if [ "$MODE" = rebuild ]; then
    YES=1
    export REPO STATE BACKUP WHAT APPS WALLPAPER PC NEWPC
    # Without the build packages it happens in a container: no password, and nothing extra gets installed
    # shellcheck disable=SC2046
    if [ -z "${IN_CONTAINER:-}" ] && ! rpm -q $(sed 's/#.*//' "$REPO/packages/build") >/dev/null 2>&1; then
        command -v podman >/dev/null || die "Run './install.sh --only hyprland' once, the packages for building are missing."
        step "Building the shell in a container" build_in_container
        exit
    fi
    step "Building Quickshell" build_quickshell && step "Building the shell" build_shell
    exit
fi

. /etc/os-release
[ "${ID:-}" = fedora ] || die "This is made for Fedora. You have ${PRETTY_NAME:-something else}."
[ "$(uname -m)" = x86_64 ] || die "This needs a normal 64-bit PC (x86_64)."
[ ! -e /run/ostree-booted ] || die "This does not work on Silverblue, Kinoite and other image based Fedoras."

if [ -t 1 ]; then clear; fi
printf '%s%s' "$T" "$B"
cat <<'END'

     ·  ━━━  ·  ·
     fedora setup
END
printf '%s' "$N"
hint "Hyprland with the Caelestia shell, a KDE layout, or both"
[ "$VERSION_ID" = 44 ] || warn "Made and tested on Fedora 44. You have $VERSION_ID, so something may not fit."

if [ "$DRY" = 0 ]; then
    curl -fsI --max-time 15 https://dl.fedoraproject.org >/dev/null || die "No internet."
    [ "$(df --output=avail -BG "$HOME" | tail -1 | tr -dc 0-9)" -ge 8 ] || die "Not enough space: this needs about 8 GB free in your home folder."
    command -v sudo >/dev/null || die "sudo is missing."
    if ! sudo -n true 2>/dev/null; then
        say "Your password is needed to install packages."
        sudo -v || die "That needs an account that may use sudo."
    fi
    while sleep 50; do sudo -n true 2>/dev/null || exit; done &
    trap 'kill %1 2>/dev/null' EXIT
    if [ "$YES" = 0 ] && ! command -v gum >/dev/null; then
        hint "Getting nicer menus..."
        sudo dnf -yq install gum >>"$LOG" 2>&1 || true
    fi
fi

# ---- questions

if [ -z "$WHAT" ]; then
    title "What do you want?"
    # The colours also change KDE, so they are not a default for somebody who uses it
    looks="Colours and icons"
    preset="Hyprland,Terminal,Tools and shortcuts"
    if command -v plasmashell >/dev/null; then looks+=" (KDE gets them too)"; else preset+=",$looks"; fi
    picked="$(picks "Pick as many as you like" "$preset" "Hyprland" "KDE layout" "$looks" "Terminal" "Tools and shortcuts")" || exit 1
    [[ "$picked" == *Hyprland* ]] && WHAT+=" hyprland"
    [[ "$picked" == *"KDE layout"* ]] && WHAT+=" kde"
    [[ "$picked" == *Colours* ]] && WHAT+=" look"
    [[ "$picked" == *Terminal* ]] && WHAT+=" terminal"
    [[ "$picked" == *Tools* ]] && WHAT+=" tools"
    [ -n "$WHAT" ] || die "Nothing picked, nothing done."
fi

MONITORS="$(python3 "$REPO/lib/monitors.py" list)"
MAIN="" TOP="" SIDES="" FLIPPED="" AUTOSTART=""
OLDPC="$HOME/.config/caelestia/pc.lua"
if has hyprland; then
    NEWPC=1
    if [ -e "$OLDPC" ] && ! ask "This PC was set up before. Ask for monitors, keyboard and autostart again?" n; then NEWPC=0; fi
fi
if has hyprland && [ "$NEWPC" = 0 ]; then
    MAIN="$(sed -n 's/^ *main = "\(.*\)",.*/\1/p' "$OLDPC")"
    TOP="$(sed -n 's/^ *top = "\(.*\)",.*/\1/p' "$OLDPC")"
elif has hyprland || has kde; then
    count="$(grep -c . <<<"$MONITORS")"
    names=()
    while IFS='|' read -r n w h hz; do [ -n "$n" ] && names+=("$n  ${w}x${h}$([ "$hz" != 0 ] && echo " $hz Hz")"); done <<<"$MONITORS"
    if [ "$count" -gt 1 ]; then
        title "Monitors"
        MAIN="$(pick "Which one is your main monitor? It gets the taskbar and your four desktops" "${names[0]}" "${names[@]}")" || exit 1
        MAIN="${MAIN%% *}"
        for m in "${names[@]}"; do
            n="${m%% *}"
            [ "$n" = "$MAIN" ] && continue
            side="$(pick "Where is $n, seen from $MAIN?" above above left right below)" || exit 1
            SIDES+="$n $side"$'\n'
            if [ "$side" = above ] && [ "$YES" = 0 ] && ask "Is $n mounted upside down?" n; then FLIPPED+="$n"$'\n'; fi
            [ -n "$TOP" ] || TOP="$n"
        done
        hint "The bar goes on $TOP, the taskbar on $MAIN."
    elif [ "$count" = 1 ]; then
        MAIN="${names[0]%% *}"
    fi
fi

# The keyboard you already use
KB="$(sed -n 's/^LayoutList=//p' "$HOME/.config/kxkbrc" 2>/dev/null | cut -d, -f1)"
KBV="$(sed -n 's/^VariantList=//p' "$HOME/.config/kxkbrc" 2>/dev/null | cut -d, -f1)"
if [ -z "$KB" ]; then
    KB="$(localectl status 2>/dev/null | sed -n 's/.*X11 Layout: //p' | cut -d, -f1)"
    KBV="$(localectl status 2>/dev/null | sed -n 's/.*X11 Variant: //p' | cut -d, -f1)"
fi
KB="${KB:-us}"
if [ "$NEWPC" = 1 ]; then
    title "Keyboard"
    found="$KB"
    KB="$(type_in "Keyboard layout, for example us, de, gb, fr" "$KB")" || exit 1
    [ "$KB" = "$found" ] || KBV="" # The variant belonged to the other one
fi

if [ -z "$APPS" ] && [ "$YES" = 0 ]; then
    title "Apps"
    APPS="$(picks "Install some apps too?" "" Discord Spotify Steam "Easy Effects" KeePassXC Nextcloud "GPU Screen Recorder")" || exit 1
fi
if [ "$MYTOOLS_SET" = 0 ]; then
    [ "$YES" = 1 ] || title "My tools"
    MYTOOLS="$(picks "Terminal tools I made: countdown, ping with stats, self-playing snake, live ping watcher, host lookup" "$(has tools && echo county,pinger,snaky,dumpy,finder)" county pinger snaky dumpy finder)" || exit 1
fi
if [ "$NEWPC" = 1 ] && [ "$YES" = 0 ]; then
    have=()
    { app Steam || command -v steam >/dev/null; } && have+=("Steam")
    { app Discord || flatpak info com.discordapp.Discord >/dev/null 2>&1; } && have+=("Discord")
    { app Spotify || flatpak info com.spotify.Client >/dev/null 2>&1; } && have+=("Spotify")
    { app "Easy Effects" || command -v easyeffects >/dev/null; } && have+=("Easy Effects")
    { app Nextcloud || command -v nextcloud >/dev/null; } && have+=("Nextcloud")
    { app "GPU Screen Recorder" || flatpak info com.dec05eba.gpu_screen_recorder >/dev/null 2>&1; } && have+=("GPU Screen Recorder")
    if [ "${#have[@]}" -gt 0 ]; then
        AUTOSTART="$(picks "Which ones should start when you log in?" "" "${have[@]}")" || exit 1
    fi
fi

if [ "$YES" = 0 ] && [ "$WALLPAPER" = default ] && { has hyprland || has kde; }; then
    title "Wallpaper"
    w="$(type_in "Path to your picture, or leave it as it is for a plain dark one" default)" || exit 1
    w="${w/#\~/$HOME}"
    if [ "$w" != default ]; then
        if [ -f "$w" ]; then WALLPAPER="$(realpath "$w")"; else warn "There is no picture there. Taking the plain one."; fi
    fi
fi

PC="$(MONITORS="$MONITORS" MAIN="$MAIN" TOP="$TOP" SIDES="$SIDES" FLIPPED="$FLIPPED" KB="$KB" KBV="$KBV" AUTOSTART="$AUTOSTART" python3 - <<'PY'
import json, os
e = os.environ
cmds = {"Steam": "sleep 3 && steam -silent", "Discord": "flatpak run com.discordapp.Discord --start-minimized", "Spotify": "flatpak run com.spotify.Client",
        "Easy Effects": "easyeffects --gapplication-service", "Nextcloud": "sleep 3 && nextcloud --background", "GPU Screen Recorder": "bash $HOME/.config/quickshell/caelestia/assets/recorder.sh"}
mons = [[n, int(w), int(h), int(hz)] for n, w, h, hz in (l.split("|") for l in e["MONITORS"].splitlines() if l)]
print(json.dumps({
    "monitors": mons, "main": e["MAIN"], "top": e["TOP"],
    "sides": dict(l.split() for l in e["SIDES"].splitlines() if l), "flipped": e["FLIPPED"].split(),
    "keyboard": {"layout": e["KB"], "variant": e["KBV"], "model": ""},
    "autostart": [cmds[a] for a in e["AUTOSTART"].splitlines() if a in cmds]}))
PY
)"

# ---- last look

title "This is the plan"
has hyprland && say "Hyprland with the Caelestia shell, as an extra choice on the login screen"
has kde && say "KDE: panels, shortcuts, window rules and Alt+Tab. ${Y}This replaces your current KDE panels.$N"
has look && say "Colours (Catppuccin Macchiato), Colloid icons, Bibata mouse pointer$(command -v plasmashell >/dev/null && echo ". ${Y}KDE gets them too.$N")"
has terminal && say "kitty, fastfetch, cava and btop"
has tools && say "Terminal tools (lsd, bat, ripgrep, tmux, jq, gh, cmatrix, pipes), the prompt and shortcuts"
[ -n "$MYTOOLS" ] && say "My tools: $(paste -sd, <<<"$MYTOOLS" | sed 's/,/, /g')"
[ -n "$APPS" ] && say "Apps: $(paste -sd, <<<"$APPS" | sed 's/,/, /g')"
hint "Every file that changes is saved first. './install.sh --undo' puts them back."
has hyprland && hint "The shell is built on your PC. That can take 5 to 30 minutes."
[ "$DRY" = 1 ] || ask "Start?" y || { say "Nothing was changed."; exit 0; }

# ---- go

export REPO STATE BACKUP WHAT APPS MYTOOLS WALLPAPER PC NEWPC

title "Setting up"
backup_start
export BACKUP
SHELL_OK=1
if has hyprland; then
    step "Adding the package sources for Hyprland" add_repos &&
        step "Installing Hyprland and what it needs" pkgs_hyprland &&
        step "Building Quickshell" build_quickshell &&
        step "Building the shell" build_shell || SHELL_OK=0
fi
if has look; then
    step "Installing the look packages" pkgs_look
    step "Getting icons and mouse pointer" look_icons
    step "Setting the colours" look_colours
fi
if has terminal; then
    step "Installing the terminal apps" pkgs_terminal
    step "Setting up the terminal" config_terminal
fi
if has tools; then
    step "Installing the terminal tools" pkgs_tools
    step "Setting up the shortcuts" config_tools
fi
if [ -n "$MYTOOLS" ]; then step "Getting my own tools" install_mytools; fi
if [ -n "$APPS" ]; then step "Installing your apps" install_apps; fi
if has hyprland; then
    if [ "$SHELL_OK" = 1 ]; then
        has look || step "Getting the mouse pointer" pointer
        step "Setting up Hyprland" config_hyprland
        step "Connecting the shell" link_tools
        step "Reading headset batteries" build_headset || true
        step "Setting the wallpaper" config_wallpaper
        step "Checking the Hyprland config" check_hyprland
        step "Checking the login screen" login_screen
    else
        FAILED+=("Hyprland is not set up, because the shell is not there")
    fi
fi
if has kde; then
    step "Installing the KDE packages" pkgs_kde
    has hyprland || step "Setting the wallpaper" config_wallpaper
    step "Building the desktop dots for KDE" build_kara || true
    step "Setting up KDE" config_kde
fi

title "$([ "${#FAILED[@]}" = 0 ] && echo Done || echo "Done, but not everything worked")"
for f in "${FAILED[@]}"; do warn "$f"; done
if has hyprland && [ "$SHELL_OK" = 1 ]; then
    say "Log out. On the login screen, switch the session to Hyprland, then log in."
    hint "Super opens the start menu. Super+Q terminal, Super+G all desktops, Super+V clipboard, Alt+Tab windows."
fi
has kde && say "KDE: log out and in once, so the shortcuts and window rules apply."
has tools && say "Open a new terminal for the new prompt and shortcuts."
hint "Undo: $REPO/install.sh --undo"
[ "${#FAILED[@]}" = 0 ]
