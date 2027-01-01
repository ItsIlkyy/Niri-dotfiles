# ❄️ Nord Niri Dotfiles

A minimal, keyboard-driven Arch Linux desktop configured around the **Niri** Wayland compositor with a custom **Quickshell** desktop shell, all styled with the **Nord** color palette.

---

## 📸 Screenshots

| Desktop & Quickshell Bar | Launcher | Dashboard |
| :---: | :---: | :---: |
| ![Desktop](screenshots/desktop1.png) | ![Launcher](screenshots/launcher.png) | ![Dashboard](screenshots/dashboard.png) |

---

## 🖥️ Overview

This is my personal dotfiles repository, designed to give me a clean, tiled Wayland desktop experience with minimal mouse dependency. Everything is orchestrated through Niri as the compositor and Quickshell as the desktop shell, with the Nord theme applied consistently across GTK, terminal, and application styling.

**Daily driver setup:**
- **Compositor:** Niri (scrolling tiling Wayland compositor)
- **Desktop shell:** Quickshell (QML-based bar, dashboard, launcher, lockscreen)
- **Theme:** Nord palette throughout (background: `#2E3440`, accent: `#88C0D0`, foreground: `#ECEFF4`)

---

## 📦 Components

| Area | Tool | What it does |
|---|---|---|
| **Compositor** | Niri | Tiling windows, workspaces, native screenshots |
| **Desktop shell** | Quickshell | QML bar, 3-tab dashboard, launcher, Wi-Fi popups, lockscreen |
| **Notifications** | Quickshell | Floating toasts, dashboard history, DND support |
| **OSD** | SwayOSD | Volume/brightness/popups styled in Nord |
| **Terminal & Shell** | Kitty + Fish | Nord theme, custom aliases, TTY1 Niri autostart |
| **Editor** | Neovim | Lua config with Nord palette, integrated notes |
| **File managers** | nordend + yazi | Wayland GUI + terminal file manager |
| **Media** | mpv + cava + bottom + fastfetch | VA-API accelerated playback, audio visualizer, system monitor, fetch |
| **Theming** | GTK 3/4, nwg-look, xsettingsd | Unified Nord appearance for XWayland/GTK |
| **Portals** | xdg-desktop-portal-gnome | PipeWire screen sharing |
| **Services** | tuned, bluetooth, powertop | Power management and auto-tune |

---

## 📁 Repository Structure

Managed with [GNU Stow](https://www.gnu.org/software/stow/):

```
niri-dotfiles/
├── install.sh                # Automated Arch Linux setup script
├── quickshell/               # Quickshell QML configuration
│   ├── shell.qml             # Root shell, NotificationServer & IPC handlers
│   └── components/           # Bar, Dashboard, Lockscreen, NotifPopups, Launcher, WifiPopup
├── bottom/                   # System monitor config
├── cava/                    # Audio visualizer config
├── desktop/                  # Mime associations
├── fastfetch/               # System fetch layout
├── fish/                    # Fish shell config, aliases, TTY1 launcher
├── gtk-3.0/                 # GTK 3 theme settings
├── gtk-4.0/                 # GTK 4 theme settings
├── kitty/                   # Kitty terminal & Nord color scheme
├── mpv/                     # Video player settings
├── niri/                    # Niri compositor config & keybinds
├── nordend/                 # Nordend file manager config
├── nvim/                    # Neovim Lua configuration
├── nwg-look/                # GTK look settings
├── scripts/                 # Custom user scripts (~/.local/bin)
├── swayosd/                 # SwayOSD Nord GTK CSS
├── walls/                   # Nord wallpapers
├── xdg-desktop-portal/      # Niri screencast portal routing
├── xsettingsd/              # XWayland theme settings
└── yazi/                   # Terminal file manager config
```

---

## 🚀 Installation

### Option 1: Automated (recommended)

The `install.sh` script handles everything on a fresh Arch Linux install:

- Installs official packages (`niri`, `quickshell`, `swayosd`, `pipewire`, etc.) via `pacman`
- Bootstraps `paru` to install AUR packages (`librewolf`, `nordic-theme`)
- Symlinks dotfiles with backup safety
- Configures PAM for lockscreen + `tty1` autologin (boots straight into Niri + Quickshell lockscreen)
- Enables `tuned`, `bluetooth`, `powertop` services
- Sets `fish` as default shell

```sh
git clone https://github.com/Zomboy01/dotfiles.git ~/niri-dotfiles
cd ~/niri-dotfiles
chmod +x install.sh
./install.sh
```

> **Tip:** If using LibreWolf, launch it once to generate your profile, then re-run `./install.sh` to symlink `userChrome.css`.

### Option 2: Manual setup

1. Install dependencies via pacman (see `install.sh` for the full package list)
2. Configure PAM: `printf 'auth include system-auth\n' | sudo tee /etc/pam.d/quickshell`
3. Clone & symlink with Stow:
   ```fish
   git clone https://github.com/Zomboy01/dotfiles.git ~/niri-dotfiles
   cd ~/niri-dotfiles
   rm -f ~/.config/fish/config.fish
   stow -v --ignore='quickshell|screenshots|assets|docs' */
   mkdir -p ~/.config/quickshell ~/.config/quickshell-state
   ln -sfn ~/niri-dotfiles/quickshell/shell.qml ~/.config/quickshell/shell.qml
   ln -sfn ~/niri-dotfiles/quickshell/components ~/.config/quickshell/components
   ln -sfn ~/.config/quickshell-state ~/.config/quickshell/state
   ```
4. Enable system services:
   ```fish
   sudo systemctl enable --now tuned.service bluetooth.service swayosd-libinput-backend.service
   sudo tuned-adm profile powersave
   ```

