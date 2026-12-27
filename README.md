# My Fedora setup

Hyprland with the [Caelestia](https://github.com/caelestia-dots/shell) shell, changed a lot to feel like the KDE desktop I was used to. My KDE layout is in here too. Catppuccin Macchiato with a white accent, and seven more themes that switch with the wallpaper.

![The desktop](pictures/desktop.png)

| | |
|---|---|
| ![A new wallpaper runs over the screen like ink](pictures/ink.webp) | ![All desktops](pictures/overview.png) |
| ![GitHub in the bar](pictures/github.png) | ![Settings](pictures/settings.png) |
| ![All keys](pictures/keys.png) | ![The KDE layout](pictures/kde.png) |

![Right-click menu, screenshots and microphone](pictures/menus.png)

## Install

On Fedora 44 (KDE, Workstation or a minimal install):

```sh
sudo dnf install -y git
git clone https://github.com/oNxZero/dotfiles.git ~/dotfiles
cd ~/dotfiles
./install.sh
```

It asks what you want, shows a plan, and only then starts. Nothing of KDE or GNOME is removed: Hyprland is an extra choice on the login screen.

You can pick any mix of:

| | |
|---|---|
| **Hyprland** | the whole desktop below |
| **KDE layout** | floating taskbar, top bar with dots for the desktops, shortcuts, window rules, Alt+Tab list. Replaces your current KDE panels |
| **Colours and icons** | Catppuccin Macchiato, Colloid icons, Bibata mouse pointer |
| **Terminal** | kitty, fastfetch, cava, btop. In Hyprland they take the colours of the wallpaper, open windows too, and fastfetch shows a piece of it |
| **Tools and shortcuts** | lsd, bat, ripgrep, tmux, jq, gh, cmatrix, pipes, my prompt and a few shortcuts. They go in a file of their own, your `.bashrc` is not replaced |
| **My tools** | [county](https://github.com/oNxZero/county) (countdown), [pinger](https://github.com/oNxZero/pinger) (ping with stats), [snaky](https://github.com/oNxZero/snaky) (snake that plays itself), [dumpy](mytools/dumpy.py) (watches pings coming in and out), [finder](mytools/finder.py) (address of a host) |
| **Apps** | Discord, Spotify, Steam, Easy Effects, KeePassXC, Nextcloud, GPU Screen Recorder |

The installer finds your monitors and asks where they stand. With two, the bar goes on one and the taskbar on the main one. With one, both are on it.

The shell is built on your PC from fixed versions, so it does not break when somebody else updates something. That takes 5 to 30 minutes, depending on your PC.

## Go back

```sh
./install.sh --undo
```

Every file is saved before it changes. This takes back the last run of the installer. If you ran it several times, run undo again to go back further. Installed packages stay.

## Keys

You do not need most of them: the tools button in the bar has every small menu and the quick toggles, and the start menu finds them by name.

| Keys | What |
|---|---|
| Super | start menu with search (apps, files, settings, sums). An app you do not have shows up from Flathub, with a button to install it |
| Right-click on the desktop | screenshot, record, wallpapers, displays, terminal, files, settings |
| Super + Q | terminal |
| Super + W | close window |
| Super + G | all desktops, drag windows between them |
| Super + 1 to 4 | go to a desktop, all monitors switch together |
| Super + drag | move a window. An outline shows where it lands and the others make room. Super can be released |
| Super + drag, then 1 to 4 | bring the window along to that desktop |
| Alt + Tab | switch windows |
| Super + F1 | every key on one page |
| Super + M | sound: volume and device for every app, with tabs for the soundboard and the call you are in |
| Super + Shift + D | displays: brightness, refresh rate, switch a monitor off |
| Super + Shift + N | quick notes in the bar: type, Enter, done |
| Super + Shift + V | the microphone in the sound menu: how loud each one is, who is listening |
| Super + O | quick toggles, or the mouse in the bottom right corner |
| Super + Escape | what uses the memory, processor and graphics card, with a close button |
| Super, then type `20 min pizza` | timer or reminder, also `18:30 call mom` |
| Super + Shift + W | wallpapers and colours |
| Super + V | clipboard history |
| Super + . | emojis |
| Super + Shift + S | screenshot: copy, save, draw on it or copy the text. Drawing has a pen, marker, arrows, shapes, text, numbers, pixels over private things and cutting. Whatever you drew can be moved, resized, recoloured or removed afterwards |
| Super + Shift + B | gallery: all your clips and screenshots, each with a tab. Search clips by name or game and screenshots by the text in them, copy it again, draw on it, drag it into Discord or delete it. The text is read on your PC and stays there. Ones you only copied are gone after you log out |
| Super + Shift + R | record a part of the screen, with the sound of the PC, your voice or neither. Again stops it. Then the clip menu opens: name it, copy it, cut it, make it fit into Discord or turn it into a GIF |
| your own | sounds from the soundboard. Right-click one in its menu, then press the keys you want. Its icon changes there too |
| Super + Shift + T | copy text out of the screen |
| Super + A | minimize, with Shift bring it back |
| Super + S | hide all windows of this desktop, again brings them back as they were. It stays hidden while you are on another one |
| Super + D | maximize |
| Super + Shift + P | the video that plays goes small into the corner and stays on every desktop. Again puts it back |
| Super + arrows | move the window |
| Super + L | lock |
| Ctrl + Super + Alt + R | restart the shell |
| Ctrl + Super + Alt + Z | something broke: restart, go back to the version that worked, or save a report. Works without the bar too |

## Your apps in the bar

An icon only shows up while it matters. All of them are also below the tools button.

| | |
|---|---|
| **Discord** | how long you are in the call, mute and deafen. A tab of the sound menu. If you press the button there, also who is in it and who talks: Discord then asks you once, under the name StreamKit, its own overlay for streamers. The key for that stays in `~/.local/state/caelestia/discord-token` |
| **Spotify** | the Media tab takes the colours of the cover. Like button and queue in the Media tab, straight from your own Spotify. Press "Turn it on" there once, it uses [Spicetify](https://spicetify.app) |
| **OBS** | record, go live, switch scenes. Turn on its remote control once in the menu |
| **Soundboard** | a tab of the sound menu: your Soundux sounds, or files in `~/Music/Soundboard`, with a search box and your most used ones first. Only you hear them until you pick an app, like Discord |
| **Phone** | battery, files, clipboard and ringing over KDE Connect. The menu installs it |
| **Downloads** | tells you when one is finished. Open it, or drag it from the menu into Discord. Copy a video link and Parabolic can save it |
| **GitHub** | your contributions, your latest repos, and new issues, pull requests and failed builds, with an X for the ones you do not care about. Uses the `gh` program and the account you signed in there |
| **Agents** | your Claude Code and Codex chats with their pictures, to read and answer, and how much of the limits is used |
| **Games** | the last games from Steam and Heroic in one row, with buttons for the launchers. Add others in `~/.config/caelestia/games.json`. Each can have its own volume, sound device and input lag setting, they come with the game and go when you close it. The covers show how long you played, with the mouse on them also today and this week, counted on your PC in `~/.local/state/caelestia/playtime.json` |

## After a restart

Your apps open again on the desktops they were on, next to each other like before, and terminals in the folder they were in. Games do not come back. What was open stays on your PC, in `~/.local/state/caelestia/windows.json`. To turn it off, put `restoreWindows = false,` into `~/.config/caelestia/hypr-vars.lua`.

## Wallpapers and colours

Every wallpaper brings its own colours for the menus, window borders, terminal, Discord, Spotify, Firefox and KDE apps like Dolphin: Macchiato (Catppuccin), White, Nord, Kanagawa, Forest, Crimson, Moon and Black. One click on a wallpaper sets both, and the new look runs over the windows of all monitors like ink, starting at the mouse (not over a game in fullscreen). While windows are open the wallpaper behind them is blurred, on every monitor by itself. Both can be changed or switched off in the settings under "Wallpaper & style". The lock screen shows the wallpaper too, and only which apps have something new, not what it says. For your own pictures the closest one is taken, and the Colours button below the row of wallpapers picks another. GTK programs from Flathub that have a `gtk-4.0` folder, like Pinta, get the colours too, the next time they open. The themes and the plain wallpapers are made by `tools/themes.py`. The drawn ones (cat, forest, ink, moon-phases, petals, raiden, red-samurai, starry-night, winter-room) are not mine, they belong to their artists. If one is yours and you want it gone or named, open an issue.

Discord needs [Vencord](https://vencord.dev) or Vesktop with QuickCSS on. Spotify needs [Spicetify](https://spicetify.app) and "Turn it on" in the Media tab. Firefox needs the [Pywalfox](https://addons.mozilla.org/firefox/addon/pywalfox/) add-on, nothing else to set up. KDE apps need nothing, open ones change too. In KDE all of them keep their own look. The Discord colours are based on [Catppuccin for Discord](https://github.com/catppuccin/discord) (MIT).

![Themes](pictures/themes.jpg)

## Make it yours

- `~/.config/caelestia/pc.lua`: monitors, keyboard, autostart of this PC
- `~/.config/caelestia/my.lua`: your own Hyprland lines. The installer never touches it
- `~/.config/caelestia/hypr-vars.lua`: keys and default apps

## More options

```sh
./install.sh --dry-run                          # only show what would happen
./install.sh --yes --only hyprland,look         # no questions
./install.sh --rebuild                          # build the shell again
./install.sh --help
```

The Updates menu installs everything with one click and asks for your password in a window that looks like the rest. If an update breaks something, "Undo" in the same menu brings the old versions back. It checks that this works before it changes anything. A new kernel stays, the old one is in the boot menu. Firmware cannot be undone.

After a Fedora update that brings a new Qt, the shell builds itself again in the background and tells you when it is done. It needs no password for that, it uses a container when the build packages are not installed. The dots in the KDE bar need `./install.sh --only kde` again after a big KDE update.

## For me

After changing something on my PC, `tools/collect.py` copies it into this repo and stops if anything private got in (words from `.private-words`, which stays on my PC). Then commit and push.

## Thanks

- [caelestia-dots](https://github.com/caelestia-dots) for the shell and the Hyprland config this is built on (GPL-3.0)
- [Quickshell](https://quickshell.org)
- [Panel Colorizer](https://github.com/luisbocanegra/plasma-panel-colorizer) and [Kara](https://github.com/dhruv8sh/kara) for the KDE panels, [Kuro](https://github.com/bouteillerAlan/kuro) for the splash screen, [Modern Informative](kde/tabbox/modern_informative) for the Alt+Tab list
- [pipes.sh](https://github.com/pipeseroni/pipes.sh) for the pipes in the terminal
- [Catppuccin](https://github.com/catppuccin), [Colloid](https://github.com/vinceliuice/Colloid-icon-theme), [Bibata](https://github.com/ful1e5/Bibata_Cursor)

Licensed under the GPL-3.0, like the shell.
