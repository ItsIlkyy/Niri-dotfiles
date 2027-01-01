#!/usr/bin/env bash
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

CYAN='\033[0;36m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

info()  { printf "${CYAN}==>${NC} %s\n" "$1"; }
ok()    { printf "${GREEN}  [OK]${NC} %s\n" "$1"; }
warn()  { printf "${YELLOW}  [!]${NC} %s\n" "$1"; }
err()   { printf "${RED}  [ERR]${NC} %s\n" "$1" >&2; }

if [ "$EUID" -eq 0 ]; then
    err "Do not run this script as root. Run as your normal user (sudo will be prompted when needed)."
    exit 1
fi

PACMAN_PKGS=(
    # Wayland compositor, shell & core utilities
    niri quickshell swayosd xwayland-satellite
    xdg-desktop-portal-gnome polkit-gnome wl-clipboard brightnessctl wireplumber
    # Terminal, shell & editor
    kitty fish neovim stow git base-devel
    # File managers, media & system tools
    yazi mpv cava bottom fastfetch zathura zathura-pdf-mupdf
    # Audio & Bluetooth
    pipewire pipewire-pulse pipewire-alsa bluez bluez-utils
    # Power management & theming
    tuned powertop acpi gtk3 gtk4 nwg-look xsettingsd
    ttf-jetbrains-mono-nerd noto-fonts noto-fonts-emoji
)

AUR_PKGS=(
    librewolf
    nordic-theme
)

install_pacman_packages() {
    info "Updating system and installing official Arch packages..."
    sudo pacman -Syu --needed --noconfirm "${PACMAN_PKGS[@]}"
    ok "Official packages installed."
}

install_aur_helper() {
    if command -v paru >/dev/null 2>&1; then
        AUR_HELPER="paru"
    elif command -v yay >/dev/null 2>&1; then
        AUR_HELPER="yay"
    else
        info "Installing paru AUR helper..."
        local tmpdir
        tmpdir="$(mktemp -d)"
        git clone https://aur.archlinux.org/paru-bin.git "$tmpdir/paru-bin"
        (cd "$tmpdir/paru-bin" && makepkg -si --noconfirm)
        rm -rf "$tmpdir"
        AUR_HELPER="paru"
    fi
    ok "Using AUR helper: $AUR_HELPER"
}

install_aur_packages() {
    info "Installing AUR packages..."
    "$AUR_HELPER" -S --needed --noconfirm "${AUR_PKGS[@]}"
    ok "AUR packages installed."
}

stow_dotfiles() {
    info "Symlinking dotfiles via GNU Stow..."
    cd "$DOTFILES_DIR"

    local backup_dir="${HOME}/.config-backup-$(date +%Y%m%d-%H%M%S)"
    local backed_up=0

    for pkg in */; do
        pkg="${pkg%/}"
        case "$pkg" in
            screenshots|assets|docs|.git|quickshell) continue ;;
        esac

        while IFS= read -r -d '' file; do
            rel="${file#"$pkg"/}"
            target="${HOME}/${rel}"
            if [ -e "$target" ] && [ ! -L "$target" ]; then
                mkdir -p "$backup_dir/$(dirname "$rel")"
                mv "$target" "$backup_dir/$rel"
                backed_up=1
            fi
        done < <(find "$pkg" -type f -print0)

        stow -R "$pkg"
        ok "Stowed $pkg"
    done

    if [ -d "$DOTFILES_DIR/quickshell" ]; then
        local qs_dir="${HOME}/.config/quickshell"
        local qs_state="${HOME}/.config/quickshell-state"

        if [ -L "$qs_dir" ]; then
            local legacy_target
            legacy_target="$(readlink -f "$qs_dir" 2>/dev/null || true)"
            if [ -n "$legacy_target" ] && [ -d "$legacy_target/state" ]; then
                mkdir -p "$qs_state"
                cp -an "$legacy_target/state/." "$qs_state/" 2>/dev/null || true
            fi
            rm -f "$qs_dir"
            mkdir -p "$qs_dir"
        fi

        mkdir -p "$qs_dir" "$qs_state"

        local item
        for item in shell.qml components; do
            local target="${qs_dir}/${item}"
            if [ -e "$target" ] && [ ! -L "$target" ]; then
                mkdir -p "$backup_dir/.config/quickshell"
                mv "$target" "$backup_dir/.config/quickshell/" 2>/dev/null || true
                backed_up=1
            fi
        done

        ln -sfn "$DOTFILES_DIR/quickshell/.config/quickshell/shell.qml" "$qs_dir/shell.qml"
        ln -sfn "$DOTFILES_DIR/quickshell/.config/quickshell/components" "$qs_dir/components"

        local state_src="${qs_dir}/state"
        if [ -L "$state_src" ]; then
            rm -f "$state_src"
        elif [ -d "$state_src" ]; then
            if ! cp -an "$state_src/." "$qs_state/" 2>/dev/null; then
                cp -rn "$state_src/." "$qs_state/" 2>/dev/null || true
            fi
            rm -rf "$state_src"
        fi
        ln -sfn "$qs_state" "$state_src"

        ok "Linked Quickshell config from $DOTFILES_DIR/quickshell/.config/quickshell (state -> $qs_state)"
    fi

    if [ "$backed_up" -eq 1 ]; then
        warn "Backed up pre-existing configs to $backup_dir"
    fi
}

setup_librewolf_css() {
    info "Checking LibreWolf userChrome.css..."
    local chrome_dir="$DOTFILES_DIR/librewolf/.config/librewolf/chrome"
    if [ -f "$chrome_dir/userChrome.css" ]; then
        local profile_dir
        profile_dir="$(find "${HOME}/.librewolf" -maxdepth 1 -type d -iname "*.default*" 2>/dev/null | head -n1 || true)"
        if [ -n "$profile_dir" ]; then
            mkdir -p "$profile_dir/chrome"
            ln -sf "$chrome_dir/userChrome.css" "$profile_dir/chrome/userChrome.css"
            if [ -f "$chrome_dir/userContent.css" ]; then
                ln -sf "$chrome_dir/userContent.css" "$profile_dir/chrome/userContent.css"
            fi
            local user_js="$profile_dir/user.js"
            touch "$user_js"
            if ! grep -q 'toolkit.legacyUserProfileCustomizations.stylesheets' "$user_js"; then
                printf '%s\n' 'user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);' >> "$user_js"
            fi
            ok "Linked LibreWolf chrome files into $profile_dir/chrome/ and updated user.js"
        else
            warn "No LibreWolf profile found yet. Launch LibreWolf once, then re-run ./install.sh to link userChrome.css."
        fi
    fi
}

setup_quickshell_lock_and_boot() {
    info "Configuring PAM for Quickshell lockscreen and tty1 autologin..."

    printf '%s\n' \
        'auth include system-auth' \
        | sudo tee /etc/pam.d/quickshell >/dev/null

    sudo systemctl disable ly.service ly@tty1.service ly@tty2.service 2>/dev/null || true

    sudo mkdir -p /etc/systemd/system/getty@tty1.service.d
    printf '%s\n' \
        '[Service]' \
        'ExecStart=' \
        "ExecStart=-/sbin/agetty -o '-p -f -- \\u' --noclear --autologin $USER %I \$TERM" \
        | sudo tee /etc/systemd/system/getty@tty1.service.d/autologin.conf >/dev/null

    sudo systemctl daemon-reload
    sudo systemctl enable getty@tty1.service
    ok "PAM and tty1 autologin configured."
}

setup_services_and_power() {
    info "Enabling system services (tuned, bluetooth, powertop)..."
    sudo systemctl enable --now tuned.service
    sudo tuned-adm profile powersave || true
    sudo systemctl enable --now bluetooth.service

    printf '%s\n' \
        '[Unit]' \
        'Description=PowerTOP auto-tune' \
        '' \
        '[Service]' \
        'Type=oneshot' \
        'RemainAfterExit=yes' \
        'ExecStart=/usr/bin/powertop --auto-tune' \
        '' \
        '[Install]' \
        'WantedBy=multi-user.target' \
        | sudo tee /etc/systemd/system/powertop.service >/dev/null

    sudo systemctl daemon-reload
    sudo systemctl enable --now powertop.service
    ok "Power and system services configured."
}

set_default_shell() {
    local fish_path
    fish_path="$(command -v fish || true)"
    if [ -n "$fish_path" ] && [ "${SHELL:-}" != "$fish_path" ]; then
        info "Setting default login shell to fish..."
        chsh -s "$fish_path"
        ok "Default shell changed to $fish_path"
    fi
}

main() {
    install_pacman_packages
    install_aur_helper
    install_aur_packages
    stow_dotfiles
    setup_librewolf_css
    setup_quickshell_lock_and_boot
    setup_services_and_power
    set_default_shell

    printf "\n${GREEN}Installation complete!${NC} Reboot to launch Niri and your Quickshell lockscreen.\n"
}

main "$@"
