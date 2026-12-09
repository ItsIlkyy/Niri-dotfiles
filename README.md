# ❄️ Nord Niri Dotfiles

Minimal, keyboard-driven Arch Linux desktop configuration built around the **Niri** Wayland compositor and a custom **Quickshell** desktop shell, styled with the **Nord** color palette (`#2E3440`, `#88C0D0`, `#ECEFF4`).

## 📸 Preview

| 🖥️ Desktop & Quickshell Bar | 🚀 Launcher & Dashboard |
| :---: | :---: |
| ![Desktop](screenshots/desktop1.png) | ![Launcher](screenshots/launcher.png) |

## 🛠️ Stack Overview

| Component | Tool | Notes |
| :--- | :--- | :--- |
| **Compositor** | 🪟 [Niri](https://github.com/YaLTeR/niri) | Scrollable-tiling Wayland compositor + native screenshots |
| **Desktop Shell** | ⚡ [Quickshell](https://quickshell.outfoxxed.me/) | Custom QML bar, dashboard, launcher, Wi-Fi menu, popups & lockscreen |
| **Login & Lock** | 🔒 `getty@tty1` + `Quickshell` | Direct TTY1 autologin straight into the PAM-backed Nord lockscreen |
| **Notifications** | 🔔 `Quickshell` (`NotifPopups`) | Floating top-right overlay toasts + persistent dashboard history & DND |
| **OSD** | 🔊 [SwayOSD](https://github.com/ErikReider/SwayOSD) | Nord-styled volume, brightness, and lock-key popups |
| **Terminal & Shell** | 🐱 `kitty` / 🐟 `fish` | Nord theme with custom aliases, minimal prompt & TTY1 Niri autostart |
| **Editor** | 📝 [Neovim](https://neovim.io/) | Ground-up Lua config with Nord palette + integrated notes editing |
| **File Managers** | 📂 `nordend` / `yazi` | Native Wayland GUI + terminal file manager |
| **Media & System** | 🎬 `mpv`, `cava`, `bottom`, `fastfetch` | VA-API hardware-accelerated media & system monitoring |
| **Theming** | 🎨 `gtk-3.0`, `gtk-4.0`, `nwg-look`, `xsettingsd` | Unified Nord GTK & XWayland appearance |
| **Portals** | 🖥️ `xdg-desktop-portal-gnome` | PipeWire screen sharing without GTK file-picker overrides |

## ✨ Quickshell Highlights

* **Top Bar & Popups (`Bar.qml`):** Integrated workspace/status bar with interactive **Battery**, **Time/Calendar**, **System Tray**, and **Wi-Fi** popups.
* **5-Tab Dashboard (`Dashboard.qml`):** Keyboard-navigable (`Tab` / `Alt+1..5`) overlay featuring:
  * **Control Center:** Quick toggles (Wi-Fi, DND, Night Light, `tuned` power profiles), PipeWire volume & brightness sliders, and session power controls.
  * **System Monitor:** Live hardware and resource telemetry.
  * **Notifications:** Interactive notification history with `j`/`k` selection, single dismiss (`x`), clear all (`c`), and Do Not Disturb (`d`).
  * **Tasks & Todo:** Persistent JSON checklist manager.
  * **Notes:** Vim-modal (`NORMAL` / `INSERT` / `VISUAL`) Markdown scratchpad with live preview (`m`) and one-key handoff to Neovim (`O`).
* **Direct-to-Lockscreen Boot (`Lockscreen.qml`):** Bypasses traditional display managers via `tty1` autologin into `niri-session`, locking immediately on startup with PAM authentication, battery indicator, DPMS idle timeout, and confirmed power actions.

## 📁 Repository Structure

Managed with [GNU Stow](https://www.gnu.org/software/stow/) (plus local state isolation for Quickshell):

```text
niri-dotfiles/
├── install.sh              # Automated Arch Linux setup, PAM & GNU Stow installer
├── quickshell/             # Custom Quickshell QML configuration
│   ├── shell.qml           # Root shell, shared NotificationServer & IPC handlers
│   └── components/         # Bar, Dashboard tabs, Lockscreen, NotifPopups, Launcher, WifiPopup
├── bottom/                 # System monitor config
├── cava/                   # Audio visualizer config
├── desktop/                # Default application associations (mimeapps.list)
├── fastfetch/              # System fetch layout
├── fish/                   # Fish shell config, aliases, and TTY1 Niri launcher
├── gtk-3.0/                # GTK 3 theme settings
├── gtk-4.0/                # GTK 4 theme settings
├── kitty/                  # Kitty terminal & Nord color scheme
├── mpv/                    # Video player settings
├── niri/                   # Niri compositor config & keybinds
├── nordend/                # Nordend file manager config
├── nvim/                   # Neovim Lua configuration
├── nwg-look/               # GTK look settings
├── scripts/                # Custom user scripts (~/.local/bin)
├── swayosd/                # SwayOSD Nord GTK CSS
├── walls/                  # Nord wallpapers
├── xdg-desktop-portal/     # Niri screencast portal routing
├── xsettingsd/             # XWayland theme settings
└── yazi/                   # Terminal file manager config
