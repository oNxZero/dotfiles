# shellcheck shell=bash
# Every file is saved before it changes, so --undo can put it all back.

backup_start() {
    [ "$DRY" = 1 ] && return
    BACKUP="$STATE/backups/$(date +%Y-%m-%d_%H-%M-%S)"
    mkdir -p "$BACKUP/files"
    : >"$BACKUP/list"
}

# guard FILE: remember how it was
guard() {
    local f="$1" rel
    rel="${f#"$HOME"/}"
    if grep -qxF -e "changed $rel" -e "new $rel" "$BACKUP/list"; then return; fi
    if [ -e "$f" ] || [ -L "$f" ]; then
        mkdir -p "$BACKUP/files/$(dirname "$rel")"
        cp -a "$f" "$BACKUP/files/$rel"
        echo "changed $rel" >>"$BACKUP/list"
    else
        echo "new $rel" >>"$BACKUP/list"
    fi
}

# put SOURCE TARGET: a file or a whole folder
put() {
    guard "$2"
    mkdir -p "$(dirname "$2")"
    rm -rf "$2"
    cp -r "$1" "$2"
}

# KWin keeps the shortcuts in memory and writes them again when it ends. So a running KDE gets them at the next login,
# in the short moment before KWin starts. No FILE: there were none before
shortcuts_at_login() {
    local d="$STATE/shortcuts" env="$HOME/.config/plasma-workspace/env/dotfiles-shortcuts.sh"
    rm -rf "$d"
    mkdir -p "$d" "$(dirname "$env")"
    if [ -n "${1:-}" ]; then cp "$1" "$d/kglobalshortcutsrc"; fi
    cat >"$env" <<END
# From the dotfiles, runs once and removes itself
if [ -d "$d" ]; then
    rm -f "$HOME/.config/kglobalshortcutsrc"
    if [ -f "$d/kglobalshortcutsrc" ]; then cp "$d/kglobalshortcutsrc" "$HOME/.config/kglobalshortcutsrc"; fi
    rm -rf "$d"
fi
rm -f "$env"
END
}

undo() {
    local dir list kind rel keys
    dir="$(ls -d "$STATE"/backups/*/ 2>/dev/null | tail -1)"
    [ -n "$dir" ] || die "There is no backup to go back to."
    title "Going back to how it was before $(basename "$dir")"
    say "This puts $(grep -c '^changed' "$dir/list") files back and removes $(grep -c '^new' "$dir/list") that were new."
    hint "Installed packages stay. The backup moves to ~/.local/state/dotfiles/undone."
    ask "Go back?" y || exit 0
    list="$(tac "$dir/list")"
    # Plasma writes its files again when it ends, so it has to be gone first
    local plasma=""
    if grep -qE 'plasma|kglobalshortcutsrc' "$dir/list" && pgrep -xu "$(id -u)" plasmashell >/dev/null; then
        plasma=1
        systemctl --user stop plasma-plasmashell.service || kquitapp6 plasmashell || true
        systemctl --user stop plasma-kglobalaccel.service || true
        sleep 1
    fi
    while read -r kind rel; do
        [ -n "$rel" ] || continue
        rm -rf "${HOME:?}/$rel"
        if [ "$kind" = changed ]; then
            mkdir -p "$HOME/$(dirname "$rel")"
            cp -a "$dir/files/$rel" "$HOME/$rel"
        fi
    done <<<"$list"
    if [ -n "$plasma" ] && grep -q ' \.config/kglobalshortcutsrc$' "$dir/list"; then
        keys="$HOME/.config/kglobalshortcutsrc"
        if [ -f "$keys" ]; then shortcuts_at_login "$keys"; else shortcuts_at_login; fi
    fi
    # Kept, but out of the way: the next undo takes the run before this one
    mkdir -p "$STATE/undone"
    mv "$dir" "$STATE/undone/"
    if [ -n "$plasma" ]; then
        systemctl --user start plasma-kglobalaccel.service || true
        systemctl --user start plasma-plasmashell.service || true
    fi
    ok "Done. Log out and in again."
}
