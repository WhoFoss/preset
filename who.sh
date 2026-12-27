#!/usr/bin/env bash
# Template proudly created by (Shell-Base)

#-----------HEADER-------------------------------------------------------------|
# AUTHOR            : WhoFoss
# HOMEPAGE          : https://github.com/WhoFoss/preset
# CREATION DATE     : 2026-10-16
# PROGRAM           : preset (who.sh)
# VERSION           : 2.0
# LICENSE           : GPL3
# DESCRIPTION       : WhoFoss preset installer for Debian: dotfiles,
#                     powerline PS1, Nerd Font, apps and debloat.
#
# CHANGELOG :
#
# 2026-12-27 - WhoFoss
# - Reorganized repository into dotfiles/ and config/.
# - Powerline PS1 with Debian icon and background-colored tip; Nerd Font and
#   block cursor in GNOME Terminal.
#
#------------------------------------------------------------------------------|

set -Eeuo pipefail
export FLATPAK_FANCY_OUTPUT=0
trap 'printf "Error at line %s: %s\n" "$LINENO" "$BASH_COMMAND" >&2' ERR

#--------------------------------- VARIABLES ----------------------------------->

base="https://raw.githubusercontent.com/WhoFoss/preset/refs/heads/main"
abdm_script="https://raw.githubusercontent.com/amir1376/ab-download-manager/master/scripts/install.sh"
gtk_css="${base}/config/gtk-3.0/gtk.css"
fastfetch_cfg="${base}/config/fastfetch/config.jsonc"
fastfetch_logo="${base}/config/fastfetch/logo.txt"

# Colors and styles (tput).
negrito=$(tput bold 2>/dev/null || true)
suave=$(tput dim 2>/dev/null || true)
verde="${negrito}$(tput setaf 2 2>/dev/null || true)"
ciano="${negrito}$(tput setaf 6 2>/dev/null || true)"
vermelho="${negrito}$(tput setaf 1 2>/dev/null || true)"
fecha=$(tput sgr0 2>/dev/null || true)

# Directories holding .desktop shortcuts (native, flatpak and snap).
dirs_desktop=(
    /usr/share/applications
    "${HOME}/.local/share/applications"
    /var/lib/flatpak/exports/share/applications
    "${HOME}/.local/share/flatpak/exports/share/applications"
    /var/lib/snapd/desktop/applications
)

# Dotfiles downloaded to HOME.
declare -A dotfiles=(
    [nanorc]="${base}/dotfiles/.nanorc"
    [bashrc]="${base}/dotfiles/.bashrc"
    [Xresources]="${base}/dotfiles/.Xresources"
)

# Kitty configs.
declare -A kitty_configs=(
    [kitty.conf]="${base}/config/kitty/kitty.conf"
    [current-theme.conf]="${base}/config/kitty/current-theme.conf"
    ["Adwaita dark.conf"]="${base}/config/kitty/Adwaita%20dark.conf"
)

# Flatpaks (friendly name -> id).
declare -A flatpaks=(
    [Thunderbird]="org.mozilla.thunderbird_esr"
    [KeepassXC]="org.keepassxc.KeePassXC"
    [Tuta]="com.tutanota.Tutanota"
    [Obsidian]="md.obsidian.Obsidian"
)

# Apt packages (package|commands that indicate it is already installed).
apt_pkgs=(
    "flatpak|flatpak"
    "lsd|lsd"
    "p7zip-full|7z 7za 7zz"
    "syncthing|syncthing"
    "adb|adb"
    "fastboot|fastboot"
    "papirus-icon-theme|"
    "firefox|firefox firefox-esr"
)

# Apt packages to remove (wildcards allowed); edit to taste.
debloat_pkgs=(
    'libreoffice*'
)

# Config directories to delete along with the removal.
debloat_cfgs=(
    "${HOME}/.config/libreoffice"
)

# Flatpak detection (friendly name -> pattern|possible commands).
declare -A flatpaks_detect=(
    [Thunderbird]="thunderbird|thunderbird"
    [KeepassXC]="keepassxc|keepassxc"
    [Tuta]="tutanota|tutanota-desktop tutanota"
    [Obsidian]="obsidian|obsidian"
)

#------------------------------- END-VARIABLES ---------------------------------<


#---------------------------------- FUNCTIONS ---------------------------------->

# --- Output and abort ---

# Show item being downloaded.
_fetch() { printf "Fetch:%s%s%s %s%s%s\n" "$negrito" "$1" "$fecha" "$suave" "$2" "$fecha"; }

# Show item being installed.
_install() { printf "\nInstalling %s%s%s...\n" "$ciano" "$*" "$fecha"; }

# Show configuration step.
_config() { printf "Configuring %s%s%s...\n" "$ciano" "$*" "$fecha"; }

# Show script completion.
_done() { printf "\n%sDone.%s\n" "$verde" "$fecha"; }

# Abort with a message.
die() {
    printf "\n%s%s%s\n" "$vermelho" "$*" "$fecha" >&2
    exit 1
}

# --- Debloat ---

# Remove packages and configs listed in debloat_pkgs and debloat_cfgs.
_debloat() {
    local padrao cfg
    local instalados=()

    for padrao in "${debloat_pkgs[@]}"; do
        while IFS= read -r pkg; do
            if [[ -n "$pkg" ]]; then
                instalados+=("$pkg")
            fi
        done < <(dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' "$padrao" 2>/dev/null | awk '$1 ~ /^ii/ {print $2}' || true)
    done

    if [[ "${#instalados[@]}" -gt 0 ]]; then
        printf "\nThe following packages will be removed:\n%s\n\n" "${instalados[*]}"
        sudo apt purge -y "${instalados[@]}"
        sudo apt autoremove --purge -y
    fi

    for cfg in "${debloat_cfgs[@]}"; do
        if [[ -e "$cfg" ]]; then
            rm -rf "$cfg"
            _config "removal of ${cfg}"
        fi
    done

    return 0
}

# --- Detection ---

# Look for commands in PATH and ~/.local/bin.
achou_cmd() {
    local c

    for c in "$@"; do
        if command -v "$c" &>/dev/null || [[ -x "${HOME}/.local/bin/${c}" ]]; then
            return 0
        fi
    done
    return 1
}

# Look for a .desktop shortcut whose name contains the text.
achou_desktop() {
    local achado

    achado=$(find "${dirs_desktop[@]}" -maxdepth 1 -iname "*${1}*.desktop" -print -quit 2>/dev/null || true)
    [[ -n "$achado" ]]
}

# Look for a flatpak whose ID contains the text.
achou_flatpak() {
    local lista

    command -v flatpak &>/dev/null || return 1
    lista=$(flatpak list --app --columns=application 2>/dev/null || true)
    [[ "${lista,,}" == *"${1,,}"* ]]
}

# Look for an installed apt package with this exact name.
achou_apt() {
    local estado

    estado=$(dpkg-query -W -f='${db:Status-Abbrev}' "$1" 2>/dev/null || true)
    [[ "$estado" == ii* ]]
}

# Look for a snap whose name contains the text.
achou_snap() {
    local lista

    command -v snap &>/dev/null || return 1
    lista=$(snap list 2>/dev/null || true)
    [[ "${lista,,}" == *"${1,,}"* ]]
}

# Quietly detect whether a program already exists (pattern + possible commands).
detectar() {
    local padrao="$1"
    shift

    achou_cmd "$@" && return 0
    achou_desktop "$padrao" && return 0
    achou_flatpak "$padrao" && return 0
    achou_apt "$padrao" && return 0
    achou_snap "$padrao" && return 0
    return 1
}

# --- Download ---

# Download a file and overwrite the destination.
baixar() {
    local url="$1"
    local destino="$2"
    local tmp

    mkdir -p "$(dirname "$destino")"

    tmp=$(mktemp)
    if ! curl -fsSL "$url" -o "$tmp"; then
        rm -f "$tmp"
        die "Failed to download: ${url}"
    fi

    mv "$tmp" "$destino"
    chmod 644 "$destino"
    _fetch "$(basename "$destino")" "downloaded"
}

# --- Installation ---

# Install only missing apt packages (by command or package name).
install_pkgs() {
    local faltando=()
    local item pkg cmds

    for item in "${apt_pkgs[@]}"; do
        pkg="${item%%|*}"
        cmds="${item#*|}"
        # shellcheck disable=SC2086
        if ! detectar "$pkg" $cmds; then
            faltando+=("$pkg")
        fi
    done

    if [[ "${#faltando[@]}" -eq 0 ]]; then
        return 0
    fi

    printf "\nThe following new packages will be installed:\n%s\n\n" "${faltando[*]}"
    sudo apt update && sudo apt install -y "${faltando[@]}"
}

# --- Configs ---

# Download dotfiles to HOME.
get_dotfiles() {
    local name

    for name in "${!dotfiles[@]}"; do
        baixar "${dotfiles[$name]}" "${HOME}/.${name}"
    done
}

# Download Kitty configs.
get_kitty_configs() {
    local name

    for name in "${!kitty_configs[@]}"; do
        baixar "${kitty_configs[$name]}" "${HOME}/.config/kitty/${name}"
    done
}

# Download gtk.css for the XFCE panel.
get_gtk_css() {
    baixar "$gtk_css" "${HOME}/.config/gtk-3.0/gtk.css"
}

# --- Applications ---

# Install Kitty with the official installer if missing.
kitty_install() {
    local app="${HOME}/.local/kitty.app"
    local desktop="${HOME}/.local/share/applications/kitty.desktop"

    if detectar "kitty" kitty; then
        return 0
    fi

    _install "Kitty"
    curl -fsSL https://sw.kovidgoyal.net/kitty/installer.sh | sh /dev/stdin launch=n

    mkdir -p "${HOME}/.local/bin" "${HOME}/.local/share/applications"
    ln -sf "${app}/bin/kitty" "${HOME}/.local/bin/kitty"
    ln -sf "${app}/bin/kitten" "${HOME}/.local/bin/kitten"
    cp "${app}/share/applications/kitty.desktop" "$desktop"
    sed -i "s|Icon=kitty|Icon=${app}/share/icons/hicolor/256x256/apps/kitty.png|g" "$desktop"
    sed -i "s|Exec=kitty|Exec=${app}/bin/kitty|g" "$desktop"
    _config "kitty"
}

# Install only missing flatpaks.
flatpak_install() {
    local faltando=()
    local name item padrao cmds

    for name in "${!flatpaks[@]}"; do
        item="${flatpaks_detect[$name]}"
        padrao="${item%%|*}"
        cmds="${item#*|}"
        # shellcheck disable=SC2086
        if ! detectar "$padrao" $cmds; then
            faltando+=("$name")
        fi
    done

    if [[ "${#faltando[@]}" -eq 0 ]]; then
        return 0
    fi

    printf "\nThe following new packages will be installed:\n"
    printf "  %s\n" "${faltando[@]}"
    printf "\n"

    sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

    for name in "${faltando[@]}"; do
        _install "$name"
        sudo flatpak install -y flathub "${flatpaks[$name]}"
    done
}

# Install fastfetch (from apt, or the GitHub .deb if unavailable in repos).
fastfetch_install() {
    local url="https://github.com/fastfetch-cli/fastfetch/releases/latest/download/fastfetch-linux-amd64.deb"
    local tmp

    if detectar "fastfetch" fastfetch; then
        return 0
    fi

    _install "fastfetch"

    if apt-cache show fastfetch &>/dev/null; then
        sudo apt install -y fastfetch
        return 0
    fi

    tmp=$(mktemp --suffix=.deb)

    if ! curl -fsSL "$url" -o "$tmp"; then
        rm -f "$tmp"
        die "Failed to download: ${url}"
    fi

    chmod 644 "$tmp"
    sudo apt install -y "$tmp"
    rm -f "$tmp"
}

# Baixa o config.jsonc e o logo do fastfetch.
get_fastfetch_config() {
    baixar "$fastfetch_cfg" "${HOME}/.config/fastfetch/config.jsonc"
    baixar "$fastfetch_logo" "${HOME}/.config/fastfetch/logo.txt"
}

# Install AB Download Manager with the official script if missing.
abdm_install() {
    if detectar "abdownload" ABDownloadManager abdownloadmanager; then
        return 0
    fi

    _install "AB Download Manager"
    bash <(curl -fsSL "$abdm_script")
    _config "ab-download-manager"
}

# --- Fonts and theme ---

# Install JetBrainsMono Nerd Font into ~/.local/share/fonts.
fonte_instalar() {
    local dir="${HOME}/.local/share/fonts/JetBrainsMonoNerd"
    local url="https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip"
    local tmp

    if [[ -d "$dir" ]]; then
        return 0
    fi

    _install "JetBrainsMono Nerd Font"
    tmp=$(mktemp --suffix=.zip)

    if ! curl -fsSL "$url" -o "$tmp"; then
        rm -f "$tmp"
        die "Failed to download: ${url}"
    fi

    mkdir -p "$dir"
    unzip -qo "$tmp" -d "$dir"
    rm -f "$tmp"
    fc-cache -f "$dir"
    _config "JetBrainsMono Nerd Font"
}

# Set Nerd Font as the xfce4-terminal font.
fonte_terminal() {
    local fonte="JetBrainsMono Nerd Font Mono 10"
    local rc="${HOME}/.config/xfce4/terminal/terminalrc"

    command -v xfce4-terminal &>/dev/null || return 0
    mkdir -p "$(dirname "$rc")"

    if [[ ! -f "$rc" ]]; then
        printf "[Configuration]\nFontUseSystem=FALSE\nFontName=%s\n" "$fonte" > "$rc"
    elif grep -q "^FontName=${fonte}$" "$rc"; then
        return 0
    else
        sed -i '/^FontName=/d;/^FontUseSystem=/d' "$rc"
        sed -i "/^\[Configuration\]/a FontUseSystem=FALSE\nFontName=${fonte}" "$rc"
    fi

    _config "xfce4-terminal font"
}

# Set Nerd Font and block cursor in GNOME Terminal.
fonte_gnome_terminal() {
    command -v gsettings &>/dev/null || return 0
    command -v gnome-terminal &>/dev/null || return 0

    local perfil schema
    perfil=$(gsettings get org.gnome.Terminal.ProfilesList default 2>/dev/null | tr -d "'")
    [[ -n "$perfil" ]] || return 0

    schema="org.gnome.Terminal.Legacy.Profile:/org/gnome/terminal/legacy/profiles:/:${perfil}/"
    gsettings set "$schema" use-system-font false
    gsettings set "$schema" font "JetBrainsMono Nerd Font 12"
    gsettings set "$schema" cursor-shape "block"
    _config "GNOME Terminal font and cursor"
}

# Apply the Papirus-Dark icon theme in XFCE.
icones_aplicar() {
    local tema="Papirus-Dark"
    local bus atual

    command -v xfconf-query &>/dev/null || return 0
    if [[ ! -d "/usr/share/icons/${tema}" && ! -d "${HOME}/.icons/${tema}" && ! -d "${HOME}/.local/share/icons/${tema}" ]]; then
        return 0
    fi

    if [[ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
        bus="/run/user/${UID}/bus"
        if [[ ! -S "$bus" ]]; then
            printf "Icons %s: no graphical session found; apply later.\n" "$tema"
            return 0
        fi
        export DBUS_SESSION_BUS_ADDRESS="unix:path=${bus}"
    fi

    atual=$(xfconf-query -c xsettings -p /Net/IconThemeName 2>/dev/null || true)

    if [[ "$atual" == "$tema" ]]; then
        return 0
    fi

    xfconf-query -c xsettings -p /Net/IconThemeName --create -t string -s "$tema"
    _config "icons ${tema}"
}

# --- Checks ---

# Ensure the script runs as a regular user and sudo is available.
nao_root() {
    if [[ "$UID" -eq 0 ]]; then
        die "Do not run as root; run as a regular user (sudo is requested when needed)."
    fi

    if ! command -v sudo &>/dev/null; then
        die "sudo not found."
    fi
}

#-------------------------------- END-FUNCTIONS --------------------------------<


#----------------------------------- TESTS ------------------------------------->

nao_root

#--------------------------------- END-TESTS -----------------------------------<

# Program starts here :)

# Clear the screen only when stdout is a terminal.
if [[ -t 1 ]]; then
    tput clear
fi
printf "%s=========================================%s\n" "$suave" "$fecha"
install_pkgs
fastfetch_install
get_fastfetch_config
fonte_instalar
fonte_terminal
fonte_gnome_terminal
get_dotfiles
_debloat
get_kitty_configs
get_gtk_css
icones_aplicar
kitty_install
flatpak_install
abdm_install
_done
