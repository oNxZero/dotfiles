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

undo() {
    local dir list kind rel
    dir="$(ls -d "$STATE"/backups/*/ 2>/dev/null | tail -1)"
    [ -n "$dir" ] || die "There is no backup to go back to."
    title "Going back to how it was before $(basename "$dir")"
    say "This puts $(grep -c '^changed' "$dir/list") files back and removes $(grep -c '^new' "$dir/list") that were new."
    hint "Installed packages stay. The backup is deleted afterwards."
    ask "Go back?" y || exit 0
    list="$(tac "$dir/list")"
    while read -r kind rel; do
        [ -n "$rel" ] || continue
        rm -rf "${HOME:?}/$rel"
        if [ "$kind" = changed ]; then
            mkdir -p "$HOME/$(dirname "$rel")"
            cp -a "$dir/files/$rel" "$HOME/$rel"
        fi
    done <<<"$list"
    rm -rf "$dir"
    ok "Done. Log out and in again."
}
