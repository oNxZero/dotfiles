# shellcheck shell=bash
# Everything you see. Uses gum when it is there, plain questions otherwise.

# Remembered now, because inside $(...) the output is never a terminal
TTY=0
if [ -t 0 ] && [ -t 1 ]; then TTY=1; fi

if [ -t 1 ]; then
    B=$'\e[1m' D=$'\e[38;2;128;135;162m' T=$'\e[38;2;202;211;245m' G=$'\e[38;2;166;218;149m' Y=$'\e[38;2;238;212;159m' E=$'\e[38;2;237;135;150m' N=$'\e[0m'
else
    B='' D='' T='' G='' Y='' E='' N=''
fi

export GUM_CHOOSE_CURSOR_FOREGROUND="#cad3f5" GUM_CHOOSE_SELECTED_FOREGROUND="#a6da95" GUM_CHOOSE_HEADER_FOREGROUND="#cad3f5"
export GUM_CONFIRM_SELECTED_BACKGROUND="#cad3f5" GUM_CONFIRM_SELECTED_FOREGROUND="#24273a" GUM_CONFIRM_PROMPT_FOREGROUND="#cad3f5"
export GUM_INPUT_CURSOR_FOREGROUND="#cad3f5" GUM_INPUT_HEADER_FOREGROUND="#cad3f5"

fancy() { [ "$TTY" = 1 ] && command -v gum >/dev/null; }

title() { printf '\n%s%s%s\n' "$T$B" "$1" "$N"; }
say() { printf '  %s\n' "$*"; }
hint() { printf '  %s%s%s\n' "$D" "$*" "$N"; }
ok() { printf '  %s✓%s %s\n' "$G" "$N" "$*"; }
warn() { printf '  %s!%s %s\n' "$Y" "$N" "$*"; }
die() { printf '\n  %s✗ %s%s\n' "$E" "$*" "$N" >&2; exit 1; }

# ask "Question" y|n
ask() {
    local def="${2:-y}" a
    if [ "$YES" = 1 ]; then [ "$def" = y ]; return; fi
    if fancy; then
        gum confirm "$1" --default="$([ "$def" = y ] && echo true || echo false)"
        a=$?
        [ "$a" -gt 1 ] && die "Stopped. Nothing else was changed."
        return "$a"
    fi
    read -rp "  $1 [$([ "$def" = y ] && echo Y/n || echo y/N)] " a || die "Stopped."
    a="${a:-$def}"
    [[ "$a" == [yYjJ]* ]]
}

# pick "Question" "default" option... : prints the chosen one
pick() {
    local q="$1" def="$2" i=0 o a
    shift 2
    if [ "$YES" = 1 ]; then echo "$def"; return; fi
    if fancy; then
        gum choose --header "$q" --selected "$def" "$@" || die "Stopped. Nothing else was changed."
        return
    fi
    printf '\n  %s\n' "$q" >&2
    for o in "$@"; do i=$((i + 1)); printf '   %s) %s%s\n' "$i" "$o" "$([ "$o" = "$def" ] && echo ' (default)')" >&2; done
    read -rp "  Number: " a || die "Stopped."
    if [[ "$a" =~ ^[0-9]+$ ]] && [ "$a" -ge 1 ] && [ "$a" -le $# ]; then echo "${!a}"; else echo "$def"; fi
}

# picks "Question" "default,default" option... : prints the chosen ones, one per line
picks() {
    local q="$1" def="$2" i=0 o a n
    shift 2
    if [ "$YES" = 1 ]; then tr ',' '\n' <<<"$def" | sed '/^$/d'; return; fi
    if fancy; then
        gum choose --no-limit --height 20 --header "$q  (Space selects, Enter goes on)" --selected "$def" "$@" || die "Stopped. Nothing else was changed."
        return
    fi
    printf '\n  %s\n' "$q" >&2
    for o in "$@"; do i=$((i + 1)); printf '   %s) %s%s\n' "$i" "$o" "$([[ ",$def," == *",$o,"* ]] && echo ' *')" >&2; done
    read -rp "  Numbers with spaces, Enter for the ones with *, 0 for none: " a || die "Stopped."
    if [ -z "$a" ]; then tr ',' '\n' <<<"$def" | sed '/^$/d'; return; fi
    for n in $a; do [[ "$n" =~ ^[0-9]+$ ]] && [ "$n" -ge 1 ] && [ "$n" -le $# ] && echo "${!n}"; done
    return 0
}

# type_in "Question" "default"
type_in() {
    local a
    if [ "$YES" = 1 ]; then echo "$2"; return; fi
    if fancy; then gum input --header "$1" --value "$2" || die "Stopped."; return; fi
    read -rp "  $1 [$2] " a || die "Stopped."
    echo "${a:-$2}"
}

# step "What happens" function: runs it quietly, shows a spinner and the time, and offers a way on when it fails
step() {
    local text="$1" fn="$2" start pid code a frames='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏' i=0
    if [ "$DRY" = 1 ]; then ok "$text ${D}(only shown)$N"; return 0; fi
    while :; do
        start=$SECONDS
        printf '\n=== %s (%s)\n' "$text" "$(date +%T)" >>"$LOG"
        bash "$REPO/lib/run.sh" "$fn" >>"$LOG" 2>&1 </dev/null &
        pid=$!
        if [ -t 1 ]; then
            while kill -0 "$pid" 2>/dev/null; do
                printf '\r  %s%s%s %s %s%ss%s\e[K' "$T" "${frames:i++%10:1}" "$N" "$text" "$D" "$((SECONDS - start))" "$N"
                sleep 0.1
            done
            printf '\r\e[K'
        fi
        wait "$pid" && code=0 || code=$?
        if [ "$code" = 0 ]; then ok "$text ${D}$((SECONDS - start))s$N"; return 0; fi
        printf '  %s✗ %s%s\n' "$E" "$text" "$N"
        tail -n 12 "$LOG" | sed "s/^/    /"
        hint "Everything it said is in $LOG"
        if [ "$YES" = 1 ]; then FAILED+=("$text: did not work"); return "$code"; fi
        a="$(pick "This step did not work" "Try again" "Try again" "Skip it" "Stop here")"
        case "$a" in
            "Skip it") FAILED+=("$text: skipped"); return 1 ;;
            "Stop here") die "Stopped. Run the installer again to go on, finished parts are quick the second time." ;;
        esac
    done
}
