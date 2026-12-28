#!/bin/bash
# tools: what there is to use in this terminal. Only shows what is installed.
# tools NAME: how that one is used
if [ "$1" = -h ] || [ "$1" = --help ]; then
    printf '%s\n' "Usage:" "  tools         All tools, with an example" "  tools NAME    How that one is used"
    exit
fi

there() { type -P "$1" >/dev/null || grep -Eqs "^(alias $1=|$1\(\))" ~/.bashrc ~/.bashrc.d/*; }

if [ -n "$1" ]; then
    there "$1" || { echo "There is no '$1' here. Type 'tools' to see all of them." >&2; exit 1; }
    case "$1" in
        finder) echo "Usage: finder ADDRESS, for example: finder google.com" ;;
        matrix) exec cmatrix -h ;;
        resolvefix) echo "Usage: resolvefix VIDEO. Puts a copy next to it that DaVinci Resolve can open." ;;
        caelestia-update) echo "Gets the newest version of the menus and puts your changes back on top. If they don't fit, nothing changes." ;;
        cava|pipes) "$1" -h 2>&1 ;;
        end) echo "Shuts the PC down right away, without asking." ;;
        *) type -P "$1" >/dev/null || { echo "'$1' is a shortcut. Just type it."; exit; }
           "$1" --help 2>&1 </dev/null ;;
    esac
    exit
fi

title=$'\e[1;34m' name=$'\e[1m' quiet=$'\e[90m' off=$'\e[0m'
[ -t 1 ] || title='' name='' quiet='' off=''
group='' gap=''
echo
while IFS='|' read -r cmd what example; do
    case "$cmd" in
        '') continue ;;
        '#'*) group="${cmd#\# }"; continue ;;
    esac
    there "$cmd" || continue
    [ -z "$group" ] || { printf '%s  %s%s%s\n' "$gap" "$title" "$group" "$off"; group='' gap=$'\n'; }
    printf '    %s%-17s%s %-46s %s%s%s\n' "$name" "$cmd" "$off" "$what" "$quiet" "$example" "$off"
done <<'LIST'
# My tools
snaky|snake that plays itself|snaky -s max
county|countdown|county -d 10:00
pinger|ping with stats|pinger google.com
dumpy|watches pings coming in and out|dumpy google.com
finder|all addresses of a website or host|finder google.com
# System
btop|processor, memory, network and programs|btop
fastfetch|your PC at a glance|fastfetch
caelestia-fix|repairs the Hyprland desktop|caelestia-fix ask
caelestia-update|updates the menus and keeps your changes|caelestia-update
end|shuts the PC down right away|end
# Files and videos
ls|files with icons|ls -la
bat|shows a file with colours|bat file.txt
rg|finds text in files|rg "some text"
yt-dlp|downloads videos|yt-dlp LINK
resolvefix|makes a video DaVinci Resolve can open|resolvefix video.mp4
# Just nice to look at
cava|bars that move with your sound|cava
matrix|falling letters|matrix
pipes|pipes that grow over the screen|pipes
LIST
printf '\n  %sHow one of them is used:  tools NAME%s\n\n' "$quiet" "$off"
