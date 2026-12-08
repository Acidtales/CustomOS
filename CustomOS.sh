#!/usr/bin/env bash
# =============================================================================
# CustomOS - instal·lació completa de l'entorn bspwm a ParrotOS
#
#   sudo ./CustomOS.sh [usuari]
#
# Instal·la paquets i compila el que cal; la configuració la desplega
# restore.sh al final (i es pot tornar a executar sol després d'un upgrade).
# Es pot executar més d'un cop: el que ja hi és es salta o s'actualitza.
#
# Variables opcionals:
#   BUILD_DIR      on es clonen/compilen els repos  (per defecte ~/Descargas)
#   KITTY_VERSION  versió de kitty a /opt/kitty      (per defecte 0.36.4)
#   NERD_FONT_VER  versió de Nerd Fonts (Hack)       (per defecte v3.2.1)
#   PICOM_REF      tag/branca de picom a compilar    (per defecte la principal)
#   FORCE_BUILD=1  recompila bspwm/sxhkd/picom encara que ja hi siguin
# =============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

log()  { printf '\n\e[1;34m[CustomOS]\e[0m %s\n' "$*"; }
warn() { printf '\e[1;33m[CustomOS] AVÍS:\e[0m %s\n' "$*" >&2; }
die()  { printf '\e[1;31m[CustomOS] ERROR:\e[0m %s\n' "$*" >&2; exit 1; }
trap 'die "Ha fallat la línia $LINENO: $BASH_COMMAND"' ERR

[ "$(id -u)" -eq 0 ] || die "Aquest script s'ha d'executar amb sudo: sudo $0 [usuari]"

# --- Usuari ------------------------------------------------------------------
USER_NAME="${1:-${SUDO_USER:-}}"
if [ -z "$USER_NAME" ] || [ "$USER_NAME" = "root" ]; then
    read -rp "Introdueix el nom d'usuari: " USER_NAME
fi
getent passwd "$USER_NAME" >/dev/null || die "L'usuari $USER_NAME no existeix"
USER_HOME="$(getent passwd "$USER_NAME" | cut -d: -f6)"
[ -d "$USER_HOME" ] || die "El directori $USER_HOME no existeix"

BUILD_DIR="${BUILD_DIR:-$USER_HOME/Descargas}"
KITTY_VERSION="${KITTY_VERSION:-0.36.4}"
NERD_FONT_VER="${NERD_FONT_VER:-v3.2.1}"
PICOM_REF="${PICOM_REF:-}"
FORCE_BUILD="${FORCE_BUILD:-0}"

as_user() { sudo -u "$USER_NAME" -H "$@"; }
as_user mkdir -p "$BUILD_DIR"

# Clona un repo com a usuari, o l'actualitza si ja hi és
clone_or_update() { # <url> <directori> [git clone args...]
    local url="$1" dir="$2"; shift 2
    if [ -d "$dir/.git" ]; then
        as_user git -C "$dir" pull --ff-only || warn "No s'ha pogut actualitzar $dir (es fa servir el que hi ha)"
    else
        as_user git clone "$@" "$url" "$dir"
    fi
}

# --- 1. Paquets ----------------------------------------------------------------
log "Actualitzant la llista de paquets"
apt-get update

log "Instal·lant paquets"
apt-get install -y \
    build-essential git vim wget curl unzip xz-utils fontconfig \
    libxcb-util0-dev libxcb-ewmh-dev libxcb-randr0-dev libxcb-icccm4-dev \
    libxcb-keysyms1-dev libxcb-xinerama0-dev libxcb-xtest0-dev libxcb-shape0-dev \
    libasound2-dev \
    libconfig-dev libdbus-1-dev libegl-dev libev-dev libgl-dev libepoxy-dev \
    libpcre2-dev libpixman-1-dev libx11-xcb-dev libxcb1-dev libxcb-composite0-dev \
    libxcb-damage0-dev libxcb-glx0-dev libxcb-image0-dev libxcb-present-dev \
    libxcb-render0-dev libxcb-render-util0-dev libxcb-util-dev libxcb-xfixes0-dev \
    meson ninja-build uthash-dev \
    bspwm polybar rofi feh xclip suckless-tools \
    zsh zsh-autocomplete zsh-autosuggestions zsh-syntax-highlighting \
    bat lsd
# El paquet bspwm d'apt es manté perquè aporta la sessió de lightdm
# (/usr/share/xsessions/bspwm.desktop). Els binaris compilats a /usr/local
# tenen prioritat al PATH.

# --- 2. bspwm i sxhkd (compilats) ----------------------------------------------
for prog in bspwm sxhkd; do
    if [ "$FORCE_BUILD" = 1 ] || [ ! -x "/usr/local/bin/$prog" ]; then
        log "Compilant $prog"
        clone_or_update "https://github.com/baskerville/$prog.git" "$BUILD_DIR/$prog"
        as_user make -C "$BUILD_DIR/$prog"
        make -C "$BUILD_DIR/$prog" install
    else
        log "$prog ja és a /usr/local/bin (FORCE_BUILD=1 per recompilar)"
    fi
done

# --- 3. picom (compilat) ---------------------------------------------------------
# libconfig ja ve d'apt (libconfig-dev): no cal compilar-la a mà.
if [ "$FORCE_BUILD" = 1 ] || [ ! -x /usr/local/bin/picom ]; then
    log "Compilant picom"
    clone_or_update https://github.com/yshui/picom.git "$BUILD_DIR/picom"
    [ -n "$PICOM_REF" ] && as_user git -C "$BUILD_DIR/picom" checkout "$PICOM_REF"
    as_user meson setup --reconfigure --buildtype=release "$BUILD_DIR/picom/build" "$BUILD_DIR/picom" \
        || as_user meson setup --buildtype=release "$BUILD_DIR/picom/build" "$BUILD_DIR/picom"
    as_user ninja -C "$BUILD_DIR/picom/build"
    ninja -C "$BUILD_DIR/picom/build" install
else
    log "picom ja és a /usr/local/bin (FORCE_BUILD=1 per recompilar)"
fi

# --- 4. Fonts ----------------------------------------------------------------------
if ! fc-list | grep -qi 'Hack Nerd Font'; then
    log "Instal·lant Hack Nerd Font $NERD_FONT_VER"
    tmp="$(mktemp -d)"
    wget -qO "$tmp/Hack.zip" "https://github.com/ryanoasis/nerd-fonts/releases/download/$NERD_FONT_VER/Hack.zip"
    install -d /usr/local/share/fonts
    unzip -o -q "$tmp/Hack.zip" -d /usr/local/share/fonts
    rm -rf "$tmp"
    fc-cache -f
else
    log "Hack Nerd Font ja instal·lada"
fi

# --- 5. kitty a /opt/kitty -------------------------------------------------------
if [ ! -x /opt/kitty/bin/kitty ]; then
    log "Instal·lant kitty $KITTY_VERSION a /opt/kitty"
    tmp="$(mktemp -d)"
    wget -qO "$tmp/kitty.txz" \
        "https://github.com/kovidgoyal/kitty/releases/download/v$KITTY_VERSION/kitty-$KITTY_VERSION-x86_64.txz"
    install -d /opt/kitty
    tar -xf "$tmp/kitty.txz" -C /opt/kitty
    rm -rf "$tmp"
else
    log "kitty ja és a /opt/kitty"
fi

# --- 6. Polybar: tema blue-sky (fonts, colors, launcher, powermenu) -----------
log "Instal·lant el tema blue-sky de la polybar"
clone_or_update https://github.com/VaughnValle/blue-sky.git "$BUILD_DIR/blue-sky"
as_user mkdir -p "$USER_HOME/.config/polybar"
# Només el que falti: no trepitgem res que ja hi hagi (restore.sh hi posa els nostres .ini)
as_user cp -r --update=none "$BUILD_DIR/blue-sky/polybar/." "$USER_HOME/.config/polybar/"
cp -r --update=none "$BUILD_DIR/blue-sky/polybar/fonts/." /usr/share/fonts/truetype/
fc-cache -f

# --- 7. zsh: plugin sudo i powerlevel10k -----------------------------------------
log "Instal·lant plugins de zsh"
if [ ! -f /usr/share/zsh-sudo/sudo.plugin.zsh ]; then
    install -d /usr/share/zsh-sudo
    wget -qO /usr/share/zsh-sudo/sudo.plugin.zsh \
        https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/plugins/sudo/sudo.plugin.zsh
fi

log "Instal·lant powerlevel10k (usuari i root)"
clone_or_update https://github.com/romkatv/powerlevel10k.git "$USER_HOME/powerlevel10k" --depth=1
if [ -d /root/powerlevel10k/.git ]; then
    git -C /root/powerlevel10k pull --ff-only || warn "No s'ha pogut actualitzar /root/powerlevel10k"
else
    git clone --depth=1 https://github.com/romkatv/powerlevel10k.git /root/powerlevel10k
fi

log "Posant zsh com a shell de $USER_NAME i root"
usermod --shell /usr/bin/zsh "$USER_NAME"
usermod --shell /usr/bin/zsh root

# --- 8. Configuració -----------------------------------------------------------------
log "Desplegant la configuració (restore.sh)"
"$REPO_ROOT/restore.sh" "$USER_NAME"

log "Instal·lació completada. Tanca la sessió i entra a la sessió «bspwm»."
