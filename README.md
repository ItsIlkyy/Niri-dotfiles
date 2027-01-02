<div align="center">

# ❄️ Nord Niri Dotfiles

A calm, keyboard-driven Arch Linux desktop — **Niri** + a custom **Quickshell** shell, wrapped in the **Nord** palette.

<img src="https://img.shields.io/badge/Arch_Linux-1793D1?style=flat-square&logo=archlinux&logoColor=white" alt="Arch Linux">
<img src="https://img.shields.io/badge/Wayland-FFBC00?style=flat-square&logo=wayland&logoColor=black" alt="Wayland">
<img src="https://img.shields.io/badge/Niri-2e3440?style=flat-square" alt="Niri">
<img src="https://img.shields.io/badge/Quickshell-2e3440?style=flat-square" alt="Quickshell">
<img src="https://img.shields.io/badge/Theme-Nord-88c0d0?style=flat-square" alt="Nord">
<img src="https://img.shields.io/badge/Shell-Fish-4c566a?style=flat-square" alt="Fish">
<img src="https://img.shields.io/badge/Editor-Neovim-57A143?style=flat-square&logo=neovim&logoColor=white" alt="Neovim">

[**Screenshots**](#-screenshots) · [**Features**](#-features) · [**Keybinds**](#-keybinds) · [**Installation**](#-installation)

</div>

---

## 📸 Screenshots

| Desktop — Quickshell bar + frame | Launcher |
| :---: | :---: |
| <img src="screenshots/desktop1.png" width="480" alt="Desktop with Quickshell bar and frame"> | <img src="screenshots/launcher.png" width="480" alt="Quickshell launcher"> |
| **Dashboard — Control Center** | **System Monitor** |
| <img src="screenshots/dashboard.png" width="480" alt="Dashboard control center"> | <img src="screenshots/monitor.png" width="480" alt="System monitor dashboard"> |

---

## ✨ Features

**Niri compositor**
- Scrolling tiling layout with Nord borders, 20px gaps, smooth animations and a configured overview.
- Native screenshot bindings, floating/tiling toggle, column presets and monitor-aware focus/move actions.

**Custom Quickshell shell**
- Left vertical bar with clock/date, cava visualizer, tray drawer, audio, brightness, Bluetooth, Wi-Fi and battery.
- Soft elevation shadows (`RectangularShadow`), inner frame ambient shadow and seamless merged-card joins around the screen frame.
- Launcher with four tabs — Apps, Files, System, Hidden — plus `>` command mode and recent run history.
- 3-tab dashboard: Control Center, System Monitor, Notifications.
- Clipboard history manager with pinned entries, search and image-preview support.
- Live wallpaper managed in-shell: image/video playback, random selection, picker and automatic pause on battery.
- Projector/display popup, battery popup, clock/calendar popup, Wi-Fi and Bluetooth panels, tray drawer.
- Lockscreen with PAM auth, idle auto-lock, DPMS off, auto-suspend, lid/sleep auto-lock, battery status and power controls.
- Notification toasts + history + Do Not Disturb; native Quickshell OSD for volume, microphone, brightness, media keys, keyboard backlight and Caps Lock.

**Terminal & apps**
- Kitty + Fish (aliases and TTY1 autostart), Neovim Lua config, nordend + yazi, Zathura, mpv, cava, bottom, fastfetch.

**Theming & power**
- Nord palette across GTK 3/4, xsettingsd, Kitty, Neovim, LibreWolf `userChrome.css`, Quickshell shell and wallpapers.
- `tuned` + `powertop` auto-tune and battery-aware wallpaper pausing.

---

## 🖥️ Overview

This repository contains my daily-driver Arch Linux setup: Niri for scrollable tiling on Wayland, and Quickshell for the entire desktop shell (bar, frame, launcher, dashboard, popups and lockscreen). Everything shares the Nord palette (`#2E3440` base, `#88C0D0` accent, `#ECEFF4` foreground) so the compositor, shell and applications feel like one desktop.

Dotfiles are managed with GNU Stow. `install.sh` automates package installation, stowing, PAM setup, tty1 autologin and service configuration.

---

## 📦 Components

| Area | Tool | Role |
|---|---|---|
| **Compositor** | Niri | Scrolling tiling, workspaces, overview, screenshots |
| **Desktop shell** | Quickshell | Bar, frame, launcher, dashboard, popups, OSD, lockscreen |
| **Clipboard** | Quickshell + cliphist | History, pins, search, image previews |
| **Wallpaper** | Quickshell | Image/video backgrounds, picker, random, battery pause |
| **Notifications** | Quickshell | Toasts, history, DND, dashboard tab |
| **OSD** | Quickshell | Volume, mic, brightness, media and Caps Lock overlay |
| **Terminal & shell** | Kitty + Fish | Nord terminal, aliases, TTY1 launcher |
| **Editor** | Neovim | Lua configuration with Nord palette |
| **File managers** | nordend + yazi | GUI and terminal file management |
| **Media & monitoring** | mpv, Zathura, cava, bottom, fastfetch | Playback, PDFs, visualizer, system stats |
| **Theming** | GTK 3/4, nwg-look, xsettingsd, LibreWolf | Consistent Nord look |
| **Portals** | xdg-desktop-portal-gnome | Screen sharing via PipeWire |
| **Services** | tuned, bluetooth, powertop | Power, wireless and auto-tune services |

---

## ⌨️ Keybinds

Mod = **Super** (all bindings from `niri/.config/niri/config.kdl`).

| Shortcut | Action | Shortcut | Action |
| :---: | --- | :---: | --- |
| `Mod+Space` | Dashboard — Control Center | `Mod+S` | Dashboard — System Monitor |
| `Mod+N` | Dashboard — Notifications | `Mod+A` | Launcher |
| `Mod+O` | Random wallpaper | `Mod+Shift+O` | Wallpaper picker |
| `Mod+M` | Battery popup | `Mod+C` | Clock / calendar popup |
| `Mod+W` | Wi-Fi popup | `Mod+P` | Projector / display popup |
| `Mod+V` | Clipboard history | `Mod+Shift+B` | Toggle bar |
| `Mod+X` | Lock session | `Mod+Return` | Terminal |
| `Mod+B` | Browser | `Mod+E` | Files |
| `Mod+Shift+S` | Screenshot | `Mod+Tab` | Overview |
| `Mod+Shift+Slash` | Hotkey overlay | `Mod+Shift+P` | Power off monitors |

---

## 📁 Repository Structure

```
niri-dotfiles/
├── install.sh                 # Automated Arch Linux setup
├── screenshots/               # README captures (1920×1080)
├── quickshell/.config/quickshell/
│   ├── shell.qml              # Shell root, notification server, IPC
│   ├── components/
│   │   ├── Bar.qml            # Left vertical bar
│   │   ├── ScreenFrame.qml    # Frame + ambient inner shadow
│   │   ├── MergedCardBg.qml   # Seamless card-to-frame joins
│   │   ├── CardShadow.qml     # Soft blurred elevation shadows
│   │   ├── Launcher.qml       # 4-tab launcher + command mode
│   │   ├── Lockscreen.qml     # PAM lockscreen + power HUD
│   │   ├── ClipboardMenu.qml  # Clipboard history & pins
│   │   ├── Wallpaper.qml      # Live wallpaper manager
│   │   ├── ProjectMenu.qml    # Display / projector popup
│   │   ├── NotifPopups.qml    # Notification toasts
│   │   ├── OsdPopup.qml       # OSD / media feedback
│   │   ├── BatteryMonitor.qml # Battery notifications
│   │   ├── bar/               # Audio, battery, wifi, bluetooth, time, tray popups
│   │   └── dashboard/         # Dashboard tabs (Control, Monitor, Notifications)
│   └── state/                 # Runtime state (wallpaper, hidden apps)
├── niri/.config/niri/         # Niri config, animations, keybinds
├── kitty/                     # Kitty terminal config
├── fish/                      # Fish config, aliases, TTY1 launcher
├── nvim/                      # Neovim Lua config
├── gtk-3.0/ gtk-4.0/          # GTK theme settings
├── xsettingsd/ nwg-look/      # XWayland / GTK look
├── librewolf/                 # LibreWolf userChrome.css
├── nordend/ yazi/ zathura/    # File managers and PDF viewer
├── mpv/ cava/ bottom/ fastfetch/
├── walls/                     # Wallpapers
├── scripts/                   # Helper scripts (~/.local/bin)
├── desktop/                   # MIME associations
├── xdg-desktop-portal/        # Portal routing
└── hypr/ mako/ tofi/ waybar/  # Additional configs
```

---

## 🚀 Installation

### Option 1 — Automated (recommended)

On a fresh Arch Linux install, `install.sh`:

- Installs official packages via `pacman` (`niri`, `quickshell`, `pipewire`, `kitty`, `neovim`, `yazi`, `zathura`, `tuned`, `powertop`, …)
- Bootstraps `paru` (or uses `yay`) to install `librewolf` and `nordic-theme`
- Stows dotfiles with backups, links `userChrome.css` into LibreWolf profiles
- Configures `/etc/pam.d/quickshell`, tty1 autologin and disables old display managers
- Enables `tuned`, `bluetooth` and a `powertop --auto-tune` systemd unit
- Sets Fish as the default shell

```sh
git clone https://github.com/Zomboy01/dotfiles.git ~/niri-dotfiles
cd ~/niri-dotfiles
chmod +x install.sh
./install.sh
```

> **Tip:** Launch LibreWolf once to create its profile, then re-run `./install.sh` to link `userChrome.css`.

### Option 2 — Manual

1. Install dependencies from `install.sh` (`pacman` list + AUR packages).
2. Configure PAM for the lockscreen:
   ```fish
   echo 'auth include system-auth' | sudo tee /etc/pam.d/quickshell
   ```
3. Clone and stow dotfiles (Quickshell is linked separately so runtime state stays outside the repo):
   ```fish
   git clone https://github.com/Zomboy01/dotfiles.git ~/niri-dotfiles
   cd ~/niri-dotfiles
   rm -f ~/.config/fish/config.fish
   stow -v --ignore='quickshell|screenshots|assets|docs' */
   mkdir -p ~/.config/quickshell ~/.config/quickshell-state
   ln -sfn ~/niri-dotfiles/quickshell/.config/quickshell/shell.qml ~/.config/quickshell/shell.qml
   ln -sfn ~/niri-dotfiles/quickshell/.config/quickshell/components ~/.config/quickshell/components
   ln -sfn ~/.config/quickshell-state ~/.config/quickshell/state
   ```
4. Enable services and power profile:
   ```fish
   sudo systemctl enable --now tuned.service bluetooth.service
   sudo tuned-adm profile powersave
   ```
   See `install.sh` for the `powertop --auto-tune` unit and tty1 autologin setup.
5. Log in on tty1 (or reboot) to start Niri and Quickshell.

---

<div align="center">

*Built for a calmer desktop · Nord forever*

</div>
