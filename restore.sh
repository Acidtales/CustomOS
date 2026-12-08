#!/usr/bin/env bash
# =============================================================================
# CustomOS - restore.sh
# Desplega (o torna a desplegar) la configuració del repo a l'usuari i a root.
# És idempotent: es pot executar tantes vegades com calgui, per exemple després
# d'un parrot-upgrade. Abans de sobreescriure res en fa una còpia a
# ~/.customos-backup/<data>/
#
# Ús:  sudo ./restore.sh [usuari]
#      WALLPAPER=/ruta/imatge.jpg sudo -E ./restore.sh [usuari]
# =============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

log()  { printf '\e[1;34m[CustomOS]\e[0m %s\n' "$*"; }
warn() { printf '\e[1;33m[CustomOS] AVÍS:\e[0m %s\n' "$*" >&2; }
die()  { printf '\e[1;31m[CustomOS] ERROR:\e[0m %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "Executa'l amb sudo: sudo $0 [usuari]"

USER_NAME="${1:-${SUDO_USER:-}}"
{ [ -n "$USER_NAME" ] && [ "$USER_NAME" != "root" ]; } || die "Indica l'usuari: sudo $0 <usuari>"
getent passwd "$USER_NAME" >/dev/null || die "L'usuari $USER_NAME no existeix"
USER_HOME="$(getent passwd "$USER_NAME" | cut -d: -f6)"
USER_GROUP="$(id -gn "$USER_NAME")"
[ -d "$USER_HOME" ] || die "No existeix el directori $USER_HOME"

WALLPAPER="${WALLPAPER:-$USER_HOME/Imágenes/Wallpapers/1.jpg}"
BACKUP_DIR="$USER_HOME/.customos-backup/$(date +%Y%m%d-%H%M%S)"

# --- utilitats ---------------------------------------------------------------

# Còpia de seguretat d'un fitxer abans de tocar-lo (conserva la ruta absoluta)
backup() {
    local src="$1"
    [ -e "$src" ] || [ -L "$src" ] || return 0
    mkdir -p "$BACKUP_DIR$(dirname "$src")"
    cp -a "$src" "$BACKUP_DIR$src"
}

# Directori propietat de l'usuari
user_dir() { install -d -o "$USER_NAME" -g "$USER_GROUP" "$@"; }

# deploy <fitxer del repo> <destí> <mode>
deploy() {
    local src="$REPO_ROOT/$1" dst="$2" mode="$3"
    [ -f "$src" ] || die "Falta $src al repo"
    if [ -f "$dst" ] && cmp -s "$src" "$dst"; then
        chown "$USER_NAME:$USER_GROUP" "$dst"; chmod "$mode" "$dst"
        return 0
    fi
    backup "$dst"
    install -m "$mode" -o "$USER_NAME" -g "$USER_GROUP" "$src" "$dst"
    log "  $dst"
}

# --- 1. Directoris i propietaris ---------------------------------------------
log "Arreglant directoris i propietaris de ~/.config"
user_dir "$USER_HOME/.config"
for d in bspwm bspwm/scripts sxhkd kitty polybar bin; do
    user_dir "$USER_HOME/.config/$d"
done
# Versions antigues de CustomOS.sh copiaven com a root: retornem la propietat
chown -R "$USER_NAME:$USER_GROUP" \
    "$USER_HOME/.config/bspwm" "$USER_HOME/.config/sxhkd" \
    "$USER_HOME/.config/kitty" "$USER_HOME/.config/polybar" \
    "$USER_HOME/.config/bin"
# powerlevel10k clonat com a root impedeix "git pull" (dubious ownership)
[ -d "$USER_HOME/powerlevel10k" ] && chown -R "$USER_NAME:$USER_GROUP" "$USER_HOME/powerlevel10k"

# --- 2. Configuració de l'usuari ---------------------------------------------
log "Desplegant la configuració a $USER_HOME"
deploy bspwmrc                    "$USER_HOME/.config/bspwm/bspwmrc"                    755
deploy bspwm_resize               "$USER_HOME/.config/bspwm/scripts/bspwm_resize"       755
deploy scripts/ethernet_status.sh "$USER_HOME/.config/bspwm/scripts/ethernet_status.sh" 755
deploy scripts/vpn_status.sh      "$USER_HOME/.config/bspwm/scripts/vpn_status.sh"      755
deploy scripts/target_status.sh   "$USER_HOME/.config/bspwm/scripts/target_status.sh"   755
deploy sxhkdrc                    "$USER_HOME/.config/sxhkd/sxhkdrc"                    644
deploy kitty.conf                 "$USER_HOME/.config/kitty/kitty.conf"                 644
deploy color.ini                  "$USER_HOME/.config/kitty/color.ini"                  644
deploy polybar/launch.sh          "$USER_HOME/.config/polybar/launch.sh"                755
deploy polybar/current.ini        "$USER_HOME/.config/polybar/current.ini"              644
deploy polybar/workspace.ini      "$USER_HOME/.config/polybar/workspace.ini"            644
deploy .p10k.zsh                  "$USER_HOME/.p10k.zsh"                                644

# .zshrc: plantilla amb el home de l'usuari (la comparteix root)
TMP_ZSHRC="$(mktemp)"
trap 'rm -f "$TMP_ZSHRC"' EXIT
sed "s|__USER_HOME__|$USER_HOME|g" "$REPO_ROOT/.zshrc" > "$TMP_ZSHRC"
if ! { [ -f "$USER_HOME/.zshrc" ] && cmp -s "$TMP_ZSHRC" "$USER_HOME/.zshrc"; }; then
    backup "$USER_HOME/.zshrc"
    install -m 644 -o "$USER_NAME" -g "$USER_GROUP" "$TMP_ZSHRC" "$USER_HOME/.zshrc"
    log "  $USER_HOME/.zshrc"
fi

# Fitxer de l'objectiu (settarget / polybar)
if [ ! -e "$USER_HOME/.config/bin/target" ]; then
    install -m 644 -o "$USER_NAME" -g "$USER_GROUP" /dev/null "$USER_HOME/.config/bin/target"
fi

# Fons de pantalla
if [ -e "$WALLPAPER" ]; then
    ln -sfn "$WALLPAPER" "$USER_HOME/.config/bspwm/wallpaper"
    chown -h "$USER_NAME:$USER_GROUP" "$USER_HOME/.config/bspwm/wallpaper"
else
    warn "No existeix el fons $WALLPAPER (usa WALLPAPER=/ruta sudo -E $0)"
fi

# Recursos de blue-sky que la polybar necessita (els instal·la CustomOS.sh)
for f in colors.ini scripts/launcher scripts/powermenu_alt; do
    [ -e "$USER_HOME/.config/polybar/$f" ] || warn "Falta ~/.config/polybar/$f (executa CustomOS.sh)"
done

# --- 3. Root -------------------------------------------------------------------
log "Configurant root"
backup /root/.p10k.zsh
install -m 644 "$REPO_ROOT/.p10kroot.zsh" /root/.p10k.zsh

# parrot-core fa "rsync -a /etc/skel/ /root/" a cada actualització i trepitja
# la configuració de root. Instal·lem un hook de dpkg que la torna a enllaçar.
backup /root/.zshrc
backup /root/.config/kitty
install -d -m 755 /usr/local/sbin
install -m 755 /dev/stdin /usr/local/sbin/customos-root-sync <<EOF
#!/bin/sh
# Generat per CustomOS/restore.sh - no editar a mà.
# Torna a enllaçar la configuració de root amb la de l'usuari després de cada
# operació de dpkg (parrot-core sobreescriu /root amb /etc/skel).
USER_HOME="$USER_HOME"

[ -d "\$USER_HOME" ] || exit 0

link() { # link <origen> <destí>
    [ -e "\$1" ] || return 0
    [ "\$(readlink "\$2" 2>/dev/null)" = "\$1" ] && return 0
    mkdir -p "\$(dirname "\$2")"
    rm -rf "\$2"
    ln -s "\$1" "\$2"
}

link "\$USER_HOME/.zshrc"                  /root/.zshrc
link "\$USER_HOME/.config/kitty/kitty.conf" /root/.config/kitty/kitty.conf
link "\$USER_HOME/.config/kitty/color.ini"  /root/.config/kitty/color.ini
exit 0
EOF
install -m 644 /dev/stdin /etc/apt/apt.conf.d/99customos-root-sync <<'EOF'
// CustomOS: torna a enllaçar la configuració de root després de cada actualització
DPkg::Post-Invoke { "if [ -x /usr/local/sbin/customos-root-sync ]; then /usr/local/sbin/customos-root-sync || true; fi"; };
EOF
/usr/local/sbin/customos-root-sync
log "  /root/.zshrc i /root/.config/kitty enllaçats a $USER_HOME"

# Permisos de la completació de bspc (compinit es queixa si no és de root)
[ -e /usr/local/share/zsh/site-functions/_bspc ] && chown root:root /usr/local/share/zsh/site-functions/_bspc

# --- 4. Paquets que falten ---------------------------------------------------
if ! command -v wmname >/dev/null; then
    log "Instal·lant wmname (paquet suckless-tools)"
    apt-get install -y suckless-tools || warn "No s'ha pogut instal·lar suckless-tools"
fi
if ! command -v bat >/dev/null && ! command -v batcat >/dev/null; then
    log "Instal·lant bat"
    apt-get install -y bat || warn "No s'ha pogut instal·lar bat"
fi

# --- Final -----------------------------------------------------------------------
[ -d "$BACKUP_DIR" ] && chown -R "$USER_NAME:$USER_GROUP" "$USER_HOME/.customos-backup" \
    && log "Còpia de seguretat de l'anterior: $BACKUP_DIR"

log "Fet. Per aplicar-ho a la sessió actual:"
log "  super + Escape      -> recarrega sxhkd"
log "  super + shift + r   -> reinicia bspwm (i la polybar)"
log "  exec zsh            -> recarrega la shell"
