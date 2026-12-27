#!/usr/bin/env bash
# Template orgulhosamente criado por (Shell-Base)

#-----------HEADER-------------------------------------------------------------|
# AUTOR             : WhoFoss
# HOMEPAGE          : https://github.com/WhoFoss/preset
# DATA-DE-CRIAÇÃO   : 2026-10-16
# PROGRAMA          : preset (who.sh)
# VERSÃO            : 2.0
# LICENÇA           : GPL3
# PEQUENA-DESCRIÇÃO : Instalador do preset WhoFoss para Debian: dotfiles,
#                     PS1 powerline, Nerd Font, aplicativos e debloat.
#
# CHANGELOG :
#
# 2026-12-27 - WhoFoss
# - Organização do repositório em dotfiles/ e config/.
# - PS1 powerline com ícone Debian e ponta no fundo; Nerd Font e cursor bloco
#   no GNOME Terminal.
# - Remoção da pasta tinyfetch.
#
#------------------------------------------------------------------------------|

set -Eeuo pipefail
export FLATPAK_FANCY_OUTPUT=0
trap 'printf "Falha na linha %s: %s\n" "$LINENO" "$BASH_COMMAND" >&2' ERR

#--------------------------------- VARIÁVEIS ---------------------------------->

base="https://raw.githubusercontent.com/WhoFoss/preset/refs/heads/main"
abdm_script="https://raw.githubusercontent.com/amir1376/ab-download-manager/master/scripts/install.sh"
gtk_css="${base}/config/gtk-3.0/gtk.css"
fastfetch_cfg="${base}/config/fastfetch/config.jsonc"
fastfetch_logo="${base}/config/fastfetch/logo.txt"

# Cores e estilos (tput).
negrito=$(tput bold 2>/dev/null || true)
suave=$(tput dim 2>/dev/null || true)
verde="${negrito}$(tput setaf 2 2>/dev/null || true)"
ciano="${negrito}$(tput setaf 6 2>/dev/null || true)"
vermelho="${negrito}$(tput setaf 1 2>/dev/null || true)"
fecha=$(tput sgr0 2>/dev/null || true)

# Pastas onde ficam os atalhos .desktop (nativo, flatpak e snap).
dirs_desktop=(
    /usr/share/applications
    "${HOME}/.local/share/applications"
    /var/lib/flatpak/exports/share/applications
    "${HOME}/.local/share/flatpak/exports/share/applications"
    /var/lib/snapd/desktop/applications
)

# Dotfiles baixados para o HOME.
declare -A dotfiles=(
    [nanorc]="${base}/dotfiles/.nanorc"
    [bashrc]="${base}/dotfiles/.bashrc"
    [Xresources]="${base}/dotfiles/.Xresources"
)

# Configs do kitty.
declare -A kitty_configs=(
    [kitty.conf]="${base}/config/kitty/kitty.conf"
    [current-theme.conf]="${base}/config/kitty/current-theme.conf"
    ["Adwaita dark.conf"]="${base}/config/kitty/Adwaita%20dark.conf"
)

# Flatpaks (nome amigável -> id).
declare -A flatpaks=(
    [Thunderbird]="org.mozilla.thunderbird_esr"
    [KeepassXC]="org.keepassxc.KeePassXC"
    [Tuta]="com.tutanota.Tutanota"
    [Obsidian]="md.obsidian.Obsidian"
)

# Pacotes apt (pacote|comandos que indicam que já existe).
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

# Pacotes apt a remover (aceita curingas); edite conforme o que não usa.
debloat_pkgs=(
    'libreoffice*'
)

# Pastas de configuração a apagar junto com a remoção.
debloat_cfgs=(
    "${HOME}/.config/libreoffice"
)

# Detecção dos flatpaks (nome amigável -> padrão|comandos possíveis).
declare -A flatpaks_detect=(
    [Thunderbird]="thunderbird|thunderbird"
    [KeepassXC]="keepassxc|keepassxc"
    [Tuta]="tutanota|tutanota-desktop tutanota"
    [Obsidian]="obsidian|obsidian"
)

#------------------------------- FIM-VARIÁVEIS --------------------------------<


#----------------------------------- FUNÇÕES ---------------------------------->

# --- Saída e aborto ---

# Mostra item sendo baixado.
_fetch() { printf "Baixar:%s%s%s %s%s%s\n" "$negrito" "$1" "$fecha" "$suave" "$2" "$fecha"; }

# Mostra item sendo instalado.
_install() { printf "\nInstalando %s%s%s...\n" "$ciano" "$*" "$fecha"; }

# Mostra etapa de configuração.
_config() { printf "Configurando %s%s%s...\n" "$ciano" "$*" "$fecha"; }

# Mostra fim do script.
_done() { printf "\n%sConcluído.%s\n" "$verde" "$fecha"; }

# Aborta com mensagem.
die() {
    printf "\n%s%s%s\n" "$vermelho" "$*" "$fecha" >&2
    exit 1
}

# --- Debloat ---

# Remove os pacotes e configs listados em debloat_pkgs e debloat_cfgs.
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
        printf "\nOs pacotes a seguir serão removidos:\n%s\n\n" "${instalados[*]}"
        sudo apt purge -y "${instalados[@]}"
        sudo apt autoremove --purge -y
    fi

    for cfg in "${debloat_cfgs[@]}"; do
        if [[ -e "$cfg" ]]; then
            rm -rf "$cfg"
            _config "remoção de ${cfg}"
        fi
    done

    return 0
}

# --- Detecção ---

# Procura os comandos no PATH e em ~/.local/bin.
achou_cmd() {
    local c

    for c in "$@"; do
        if command -v "$c" &>/dev/null || [[ -x "${HOME}/.local/bin/${c}" ]]; then
            return 0
        fi
    done
    return 1
}

# Procura um atalho .desktop cujo nome contém o texto.
achou_desktop() {
    local achado

    achado=$(find "${dirs_desktop[@]}" -maxdepth 1 -iname "*${1}*.desktop" -print -quit 2>/dev/null || true)
    [[ -n "$achado" ]]
}

# Procura um flatpak cujo ID contém o texto.
achou_flatpak() {
    local lista

    command -v flatpak &>/dev/null || return 1
    lista=$(flatpak list --app --columns=application 2>/dev/null || true)
    [[ "${lista,,}" == *"${1,,}"* ]]
}

# Procura um pacote apt instalado com esse nome exato.
achou_apt() {
    local estado

    estado=$(dpkg-query -W -f='${db:Status-Abbrev}' "$1" 2>/dev/null || true)
    [[ "$estado" == ii* ]]
}

# Procura um snap cujo nome contém o texto.
achou_snap() {
    local lista

    command -v snap &>/dev/null || return 1
    lista=$(snap list 2>/dev/null || true)
    [[ "${lista,,}" == *"${1,,}"* ]]
}

# Detecta em silêncio se um programa já existe (padrão + comandos possíveis).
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

# Baixa um arquivo e sobrescreve o destino.
baixar() {
    local url="$1"
    local destino="$2"
    local tmp

    mkdir -p "$(dirname "$destino")"

    tmp=$(mktemp)
    if ! curl -fsSL "$url" -o "$tmp"; then
        rm -f "$tmp"
        die "Falha ao baixar: ${url}"
    fi

    mv "$tmp" "$destino"
    chmod 644 "$destino"
    _fetch "$(basename "$destino")" "baixado"
}

# --- Instalação ---

# Instala só os pacotes apt que ainda faltam (por comando ou pacote).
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

    printf "\nOs novos pacotes a seguir serão instalados:\n%s\n\n" "${faltando[*]}"
    sudo apt update && sudo apt install -y "${faltando[@]}"
}

# --- Configurações ---

# Baixa dotfiles para o HOME.
get_dotfiles() {
    local name

    for name in "${!dotfiles[@]}"; do
        baixar "${dotfiles[$name]}" "${HOME}/.${name}"
    done
}

# Baixa configs do kitty.
get_kitty_configs() {
    local name

    for name in "${!kitty_configs[@]}"; do
        baixar "${kitty_configs[$name]}" "${HOME}/.config/kitty/${name}"
    done
}

# Baixa o gtk.css do painel do XFCE.
get_gtk_css() {
    baixar "$gtk_css" "${HOME}/.config/gtk-3.0/gtk.css"
}

# --- Aplicativos ---

# Instala o kitty com o instalador oficial, se ainda não existir.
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

# Instala só os flatpaks que ainda faltam.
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

    printf "\nOs novos pacotes a seguir serão instalados:\n"
    printf "  %s\n" "${faltando[@]}"
    printf "\n"

    sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

    for name in "${faltando[@]}"; do
        _install "$name"
        sudo flatpak install -y flathub "${flatpaks[$name]}"
    done
}

# Instala o fastfetch (apt; se não existir no repositório, usa o .deb do GitHub).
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
        die "Falha ao baixar: ${url}"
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

# Instala o AB Download Manager com o script oficial, se ainda não existir.
abdm_install() {
    if detectar "abdownload" ABDownloadManager abdownloadmanager; then
        return 0
    fi

    _install "AB Download Manager"
    bash <(curl -fsSL "$abdm_script")
    _config "ab-download-manager"
}

# --- Fontes e tema ---

# Instala a JetBrainsMono Nerd Font em ~/.local/share/fonts.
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
        die "Falha ao baixar: ${url}"
    fi

    mkdir -p "$dir"
    unzip -qo "$tmp" -d "$dir"
    rm -f "$tmp"
    fc-cache -f "$dir"
    _config "fonte JetBrainsMono Nerd Font"
}

# Define a Nerd Font como fonte do xfce4-terminal.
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

    _config "fonte do xfce4-terminal"
}

# Define a Nerd Font e cursor bloco no GNOME Terminal.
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
    _config "fonte e cursor do gnome-terminal"
}

# Aplica o tema de ícones Papirus-Dark no XFCE.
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
            printf "Ícones %s: sessão gráfica não encontrada; aplique depois.\n" "$tema"
            return 0
        fi
        export DBUS_SESSION_BUS_ADDRESS="unix:path=${bus}"
    fi

    atual=$(xfconf-query -c xsettings -p /Net/IconThemeName 2>/dev/null || true)

    if [[ "$atual" == "$tema" ]]; then
        return 0
    fi

    xfconf-query -c xsettings -p /Net/IconThemeName --create -t string -s "$tema"
    _config "ícones ${tema}"
}

# --- Verificações ---

# Verifica se o script roda como usuário comum e se o sudo existe.
nao_root() {
    if [[ "$UID" -eq 0 ]]; then
        die "Não rode como root; rode como usuário comum (o sudo é pedido quando preciso)."
    fi

    if ! command -v sudo &>/dev/null; then
        die "sudo não encontrado."
    fi
}

#--------------------------------- FIM-FUNÇÕES --------------------------------<


#---------------------------------- TESTES ------------------------------------>

nao_root

#--------------------------------- FIM-TESTES ---------------------------------<

# Programa começa aqui :)

# Limpa a tela só se a saída for um terminal.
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
