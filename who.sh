#!/usr/bin/env bash

#-----------HEADER-------------------------------------------------------------|
# AUTHOR            : WhoFoss
# HOMEPAGE          : https://github.com/WhoFoss/preset
# CREATION DATE     : 2026-10-16
# PROGRAM           : preset (who.sh)
# VERSION           : 2.0
# LICENSE           : GPL3
# DESCRIPTION       : WhoFoss preset installer for Debian GNOME: dotfiles,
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

# When run through sudo, user files go to the invoking user, not to /root.
target_user="${SUDO_USER:-root}"
HOME=$(getent passwd "$target_user" | cut -d: -f6)
export HOME

#--------------------------------- VARIABLES ----------------------------------->

base="https://raw.githubusercontent.com/WhoFoss/preset/refs/heads/main"
abdm_script="https://raw.githubusercontent.com/amir1376/ab-download-manager/master/scripts/install.sh"
fastfetch_cfg="${base}/config/fastfetch/config.jsonc"
fastfetch_image="${base}/config/fastfetch/aesthetic.jpg"

# Colors and styles (tput).
bold_on=$(tput bold 2>/dev/null || true)
dim=$(tput dim 2>/dev/null || true)
green="${bold_on}$(tput setaf 2 2>/dev/null || true)"
cyan="${bold_on}$(tput setaf 6 2>/dev/null || true)"
red="${bold_on}$(tput setaf 1 2>/dev/null || true)"
reset=$(tput sgr0 2>/dev/null || true)

# Distinct skip codes so a real process exit never masquerades as "nothing to do".
RC_UNCHANGED=10  # download: destination already matches the remote file
RC_NOOP=11       # install/debloat/detect: nothing to do

# Directories holding .desktop shortcuts (native, flatpak and snap).
desktop_dirs=(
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
    "keepassxc|keepassxc"
    "vlc|vlc"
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
    [Tuta]="tutanota|tutanota-desktop tutanota"
    [Obsidian]="obsidian|obsidian"
)

#------------------------------- END-VARIABLES ---------------------------------<


#---------------------------------- FUNCTIONS ---------------------------------->

# --- Output and abort ---

# Show item being downloaded.
_fetch() { printf "Fetch:%s%s%s %s%s%s\n" "$bold_on" "$1" "$reset" "$dim" "$2" "$reset"; }

# Show item being installed.
_install() { printf "\nInstalling %s%s%s...\n" "$cyan" "$*" "$reset"; }

# Show configuration step.
_config() { printf "Configuring %s%s%s...\n" "$cyan" "$*" "$reset"; }

# Show script completion.
_done() { printf "\n%sDone.%s\n" "$green" "$reset"; }

# Abort with a message.
die() {
    printf "\n%s%s%s\n" "$red" "$*" "$reset" >&2
    exit 1
}

# --- Debloat ---

# Remove packages and configs listed in debloat_pkgs and debloat_cfgs.
_debloat() {
    local pattern cfg
    local installed=()

    for pattern in "${debloat_pkgs[@]}"; do
        while IFS= read -r pkg; do
            if [[ -n "$pkg" ]]; then
                installed+=("$pkg")
            fi
        done < <(dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' "$pattern" 2>/dev/null | awk '$1 ~ /^ii/ {print $2}' || true)
    done

    if [[ "${#installed[@]}" -eq 0 ]]; then
        local present=0
        for cfg in "${debloat_cfgs[@]}"; do
            [[ -e "$cfg" ]] && present=1
        done
        ((present)) || return "$RC_NOOP"
    fi

    if [[ "${#installed[@]}" -gt 0 ]]; then
        printf "\nThe following packages will be removed:\n%s\n\n" "${installed[*]}"
        apt purge -y "${installed[@]}"
        apt autoremove --purge -y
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
has_cmd() {
    local c

    for c in "$@"; do
        if command -v "$c" &>/dev/null || [[ -x "${HOME}/.local/bin/${c}" ]]; then
            return 0
        fi
    done
    return 1
}

# Look for a .desktop shortcut whose name contains the text.
has_desktop() {
    local found

    found=$(find "${desktop_dirs[@]}" -maxdepth 1 -iname "*${1}*.desktop" -print -quit 2>/dev/null || true)
    [[ -n "$found" ]]
}

# Look for a flatpak whose ID contains the text.
has_flatpak() {
    local list

    command -v flatpak &>/dev/null || return 1
    list=$(flatpak list --app --columns=application 2>/dev/null || true)
    [[ "${list,,}" == *"${1,,}"* ]]
}

# Look for an installed apt package with this exact name.
has_apt() {
    local state

    state=$(dpkg-query -W -f='${db:Status-Abbrev}' "$1" 2>/dev/null || true)
    [[ "$state" == ii* ]]
}

# Look for a snap whose name contains the text.
has_snap() {
    local list

    command -v snap &>/dev/null || return 1
    list=$(snap list 2>/dev/null || true)
    [[ "${list,,}" == *"${1,,}"* ]]
}

# Quietly detect whether a program already exists (pattern + possible commands).
detect() {
    local pattern="$1"
    shift

    has_cmd "$@" && return 0
    has_desktop "$pattern" && return 0
    has_flatpak "$pattern" && return 0
    has_apt "$pattern" && return 0
    has_snap "$pattern" && return 0
    return 1
}

# --- Download ---

# Download a file and overwrite the destination.
download() {
    local url="$1"
    local dest="$2"
    local tmp

    mkdir -p "$(dirname "$dest")"

    tmp=$(mktemp)
    if ! curl -fsSL "$url" -o "$tmp"; then
        rm -f "$tmp"
        die "Failed to download: ${url}"
    fi

    if cmp -s "$tmp" "$dest"; then
        rm -f "$tmp"
        return "$RC_UNCHANGED"
    fi

    mv "$tmp" "$dest"
    chmod 644 "$dest"
    _fetch "$(basename "$dest")" "downloaded"
}

# --- Installation ---

# Install only missing apt packages (by command or package name).
install_pkgs() {
    local missing=()
    local item pkg cmds

    for item in "${apt_pkgs[@]}"; do
        pkg="${item%%|*}"
        cmds="${item#*|}"
        # shellcheck disable=SC2086
        if ! { has_cmd $cmds || has_apt "$pkg"; }; then
            missing+=("$pkg")
        fi
    done

    if [[ "${#missing[@]}" -eq 0 ]]; then
        return "$RC_NOOP"
    fi

    printf "\nThe following new packages will be installed:\n%s\n\n" "${missing[*]}"
    apt update && apt install -y "${missing[@]}"
}

# --- Configs ---

# Download dotfiles to HOME.
get_dotfiles() {
    local name

    for name in "${!dotfiles[@]}"; do
        download "${dotfiles[$name]}" "${HOME}/.${name}"
    done
}

# Download Kitty configs.
get_kitty_configs() {
    local name

    for name in "${!kitty_configs[@]}"; do
        download "${kitty_configs[$name]}" "${HOME}/.config/kitty/${name}"
    done
}

# --- Applications ---

# Install the kitty shell wrapper that shows fastfetch on startup.
kitty_shell_install() {
    local dest="${HOME}/.local/bin/kitty-shell"
    local rc=0

    mkdir -p "$(dirname "$dest")"
    download "${base}/dotfiles/kitty-shell" "$dest" || rc=$?
    (( rc == 0 )) && chmod 755 "$dest"
    return "$rc"
}

# Install Kitty with the official installer if missing.
kitty_install() {
    local app="${HOME}/.local/kitty.app"
    local desktop="${HOME}/.local/share/applications/kitty.desktop"

    if detect "kitty" kitty; then
        return "$RC_NOOP"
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
    local missing=()
    local name item pattern cmds

    for name in "${!flatpaks[@]}"; do
        item="${flatpaks_detect[$name]}"
        pattern="${item%%|*}"
        cmds="${item#*|}"
        # shellcheck disable=SC2086
        if ! detect "$pattern" $cmds; then
            missing+=("$name")
        fi
    done

    if [[ "${#missing[@]}" -eq 0 ]]; then
        return "$RC_NOOP"
    fi

    printf "\nThe following new packages will be installed:\n"
    printf "  %s\n" "${missing[@]}"
    printf "\n"

    flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

    for name in "${missing[@]}"; do
        _install "$name"
        flatpak install --user -y flathub "${flatpaks[$name]}"
    done
}

# Install fastfetch (from apt, or the GitHub .deb if unavailable in repos).
fastfetch_install() {
    local url="https://github.com/fastfetch-cli/fastfetch/releases/latest/download/fastfetch-linux-amd64.deb"
    local tmp

    if detect "fastfetch" fastfetch; then
        return "$RC_NOOP"
    fi

    _install "fastfetch"

    if apt-cache show fastfetch &>/dev/null; then
        apt install -y fastfetch
        return 0
    fi

    tmp=$(mktemp --suffix=.deb)

    if ! curl -fsSL "$url" -o "$tmp"; then
        rm -f "$tmp"
        die "Failed to download: ${url}"
    fi

    chmod 644 "$tmp"
    apt install -y "$tmp"
    rm -f "$tmp"
}

# Download fastfetch's config.jsonc and image logo.
get_fastfetch_config() {
    download "$fastfetch_cfg" "${HOME}/.config/fastfetch/config.jsonc"
    download "$fastfetch_image" "${HOME}/.config/fastfetch/aesthetic.jpg"
}

# Install AB Download Manager with the official script if missing.
abdm_install() {
    if detect "abdownload" ABDownloadManager abdownloadmanager; then
        return "$RC_NOOP"
    fi

    _install "AB Download Manager"
    bash <(curl -fsSL "$abdm_script")
    _config "ab-download-manager"
}

# --- Fonts and theme ---

# Install JetBrainsMono Nerd Font into ~/.local/share/fonts.
font_install() {
    local dir="${HOME}/.local/share/fonts/JetBrainsMonoNerd"
    local url="https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip"
    local tmp

    if compgen -G "$dir/*.ttf" >/dev/null; then
        return "$RC_NOOP"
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

# Set Nerd Font and block cursor in GNOME Terminal.
font_gnome_terminal() {
    command -v gsettings &>/dev/null || return 0
    command -v gnome-terminal &>/dev/null || return 0

    local profile schema
    profile=$(gsettings get org.gnome.Terminal.ProfilesList default 2>/dev/null | tr -d "'")
    [[ -n "$profile" ]] || return 0

    schema="org.gnome.Terminal.Legacy.Profile:/org/gnome/terminal/legacy/profiles:/:${profile}/"
    if [[ "$(gsettings get "$schema" font)" == "'JetBrainsMono Nerd Font 12'" &&
          "$(gsettings get "$schema" use-system-font)" == false &&
          "$(gsettings get "$schema" cursor-shape)" == "'block'" ]]; then
        return "$RC_NOOP"
    fi

    gsettings set "$schema" use-system-font false
    gsettings set "$schema" font "JetBrainsMono Nerd Font 12"
    gsettings set "$schema" cursor-shape "block"
    _config "GNOME Terminal font and cursor"
}

# Apply the Papirus-Dark icon theme in GNOME.
icons_apply() {
    local theme="Papirus-Dark"
    local schema="org.gnome.desktop.interface"

    command -v gsettings &>/dev/null || return "$RC_NOOP"
    [[ -d "/usr/share/icons/${theme}" ]] || die "Icon theme not installed: ${theme}"

    if [[ "$(gsettings get "$schema" icon-theme)" == "'${theme}'" ]]; then
        return "$RC_NOOP"
    fi

    gsettings set "$schema" icon-theme "$theme"
    _config "icons ${theme}"
}

# Enable VLC dark palette (Qt interface).
vlc_dark_theme() {
    local conf="${HOME}/.config/vlc/vlcrc"

    mkdir -p "$(dirname "$conf")"

    if [[ -f "$conf" ]] && grep -qx 'qt-dark-palette=1' "$conf"; then
        return "$RC_NOOP"
    fi

    if [[ -f "$conf" ]] && grep -qE '^#?qt-dark-palette=' "$conf"; then
        sed -i 's/^#\?qt-dark-palette=.*/qt-dark-palette=1/' "$conf"
    else
        printf '%s\n' 'qt-dark-palette=1' >> "$conf"
    fi

    _config "VLC dark theme"
}

# --- Checks ---

# Ensure the script runs as root.
check_root() {
    if [[ "$UID" -ne 0 ]]; then
        die "Run as root: sudo bash who.sh"
    fi
}

# Run a function as the target user, so files and settings belong to them.
as_user() {
    if [[ "$target_user" == root ]]; then
        "$@"
        return
    fi
    local uid
    uid=$(id -u "$target_user")
    runuser -u "$target_user" -- env HOME="$HOME" \
        XDG_RUNTIME_DIR="/run/user/${uid}" \
        DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/${uid}/bus" \
        bash -c "set -Eeuo pipefail
$(declare -p base abdm_script bold_on dim green cyan red reset RC_UNCHANGED RC_NOOP desktop_dirs flatpaks flatpaks_detect)
$(declare -f)
\"\$@\"" _ "$@"
}

#-------------------------------- END-FUNCTIONS --------------------------------<


#----------------------------------- TESTS ------------------------------------->

check_root

#--------------------------------- END-TESTS -----------------------------------<

# Program starts here :)

# --- UI (same look as termux-preset) ---

G=$'\e[1;32m'; B=$'\e[1m'; D=$'\e[2m'; R=$'\e[1;31m'; N=$'\e[0m'
errors=0
log=$(mktemp /tmp/preset.XXXXXX)

# Adaptive padding (minimum 28), computed from every step label before rendering.
_step_labels=(
    "apt packages" "fastfetch" "config.jsonc" "aesthetic.jpg" "Nerd Font"
    "terminal font" "debloat" "kitty-shell" "icons" "vlc dark theme" "kitty" "flatpaks" "AB Download Manager"
)
for _label in "${!dotfiles[@]}";     do _step_labels+=(".${_label}"); done
for _label in "${!kitty_configs[@]}"; do _step_labels+=("${_label}"); done
PAD=28
for _label in "${_step_labels[@]}"; do
    (( ${#_label} + 10 > PAD )) && PAD=$(( ${#_label} + 10 ))
done
unset _step_labels _label

ui_line() {
    local label="$1" color="$2" status="$3" dots width
    width=$((PAD - ${#label}))
    (( width < 1 )) && width=1
    printf -v dots '%*s' "$width" ''
    printf '%s%s%s %s%s%s %s%s%s\n' "$B" "$label" "$N" "$D" "${dots// /.}" "$N" "$color" "$status" "$N"
}

# step "name" command [args]: run quietly (output goes to the log), print ok/skip/ERRO.
step() {
    local label="$1" rc
    shift
    set +e
    (set -e; "$@") >>"$log" 2>&1 </dev/null
    rc=$?
    set -e
    if ((rc == 0)); then
        ui_line "$label" "$G" "ok"
    elif ((rc == RC_UNCHANGED || rc == RC_NOOP)); then
        ui_line "$label" "$D" "skip"
    else
        ui_line "$label" "$R" "ERRO"
        errors=$((errors + 1))
    fi
}

main() {
    local label
    trap 'printf "\e[?25h"' EXIT
    if [[ -t 1 ]]; then
        printf '\e[?25l'
        clear
    fi
    printf '%spreset%s %s— bootstrap%s\n\n' "$B" "$N" "$D" "$N"
    trap - ERR

    step "apt packages" install_pkgs
    step "fastfetch" fastfetch_install
    step "config.jsonc" as_user download "$fastfetch_cfg" "${HOME}/.config/fastfetch/config.jsonc"
    step "aesthetic.jpg" as_user download "$fastfetch_image" "${HOME}/.config/fastfetch/aesthetic.jpg"
    step "Nerd Font" as_user font_install
    step "terminal font" as_user font_gnome_terminal
    for label in "${!dotfiles[@]}"; do
        step ".${label}" as_user download "${dotfiles[$label]}" "${HOME}/.${label}"
    done
    step "debloat" _debloat
    for label in "${!kitty_configs[@]}"; do
        step "$label" as_user download "${kitty_configs[$label]}" "${HOME}/.config/kitty/${label}"
    done
    step "kitty-shell" as_user kitty_shell_install
    step "icons" as_user icons_apply
    step "vlc dark theme" as_user vlc_dark_theme
    step "kitty" as_user kitty_install
    step "flatpaks" as_user flatpak_install
    step "AB Download Manager" as_user abdm_install

    if ((errors == 0)); then
        printf '\n%s+%s Done.\n' "$G" "$N"
        rm -f "$log"
    else
        printf '\n%s-%s Done with %d error(s). Log: %s\n' "$R" "$N" "$errors" "$log"
    fi
}

main "$@"
