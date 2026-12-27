#!/bin/bash

# Installateur GeoLith pour Batocera : aucune sauvegarde de l'overlay.
# Conserver le dossier system/configs/emulationstation a cote de ce script.

set -e

if [ "${GEOLITH_WORKER:-}" != "1" ]; then
    SCRIPT_PATH="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
    SESSION_DIR="$(mktemp -d /tmp/geolith-install.XXXXXX)"
    export GEOLITH_STATUS="$SESSION_DIR/success" GEOLITH_WORKER=1
    trap 'rm -rf "$SESSION_DIR"' EXIT

    export DISPLAY="${DISPLAY:-:0.0}"
    if [ -n "${WAYLAND_DISPLAY:-}" ] && command -v foot >/dev/null 2>&1; then
        foot --fullscreen --title="Installation Geolith" "$SCRIPT_PATH" || true
    elif [ -n "${WAYLAND_DISPLAY:-}" ] && command -v weston-terminal >/dev/null 2>&1; then
        weston-terminal --fullscreen --shell="$SCRIPT_PATH" || true
    elif command -v xterm >/dev/null 2>&1 && [ -n "$DISPLAY" ]; then
        xterm -fullscreen -bg black -fg green -fa "Monospace" -fs 14 \
            -title "Installation Geolith" -e "$SCRIPT_PATH" || true
    elif command -v fbterm >/dev/null 2>&1; then
        fbterm -s 24 -- "$SCRIPT_PATH" || true
    else
        "$SCRIPT_PATH" || true
        if command -v zenity >/dev/null 2>&1 && [ -f /tmp/geolith-install.log ]; then
            zenity --text-info --title="Installation Geolith" --width=750 --height=500 \
                --filename=/tmp/geolith-install.log --timeout=8 2>/dev/null || true
        fi
    fi

    if [ -f "$GEOLITH_STATUS" ]; then
        echo "Redemarrage d'EmulationStation..."
        batocera-es-swissknife --restart
    else
        echo "[ERREUR] Installation incomplete. Consultez /tmp/geolith-install.log." >&2
        exit 1
    fi
    exit 0
fi

LOG_FILE="/tmp/geolith-install.log"
exec > >(tee "$LOG_FILE") 2>&1
on_exit() {
    local result=$?
    if [ -n "${STAGE:-}" ]; then
        rm -rf "$STAGE"
    fi
    if [ "$result" -ne 0 ]; then
        echo "[ERREUR] Installation interrompue (code $result). Voir /tmp/geolith-install.log."
        sleep 8
    fi
}
trap on_exit EXIT

echo "============================================================"
echo "  INSTALLATION DE GEOLITH SUR BATOCERA - SANS OVERLAY"
echo "============================================================"

if [ "$(id -u)" -ne 0 ]; then
    echo "[ERREUR] Lancez ce script en tant que root."
    exit 1
fi
for command_name in batocera-services batocera-settings-get batocera-es-swissknife unzip flock; do
    if ! command -v "$command_name" >/dev/null 2>&1; then
        echo "[ERREUR] Commande requise introuvable : $command_name"
        exit 1
    fi
done

ARCH="$(uname -m)"
case "$ARCH" in
    x86_64)        LIBRETRO_ARCH="x86_64" ;;
    aarch64|arm64) LIBRETRO_ARCH="aarch64" ;;
    armv7l)        LIBRETRO_ARCH="armv7-neon-hf" ;;
    i686|i386)     LIBRETRO_ARCH="x86" ;;
    *)
        echo "[ERREUR] Architecture non prise en charge : $ARCH"
        exit 1
        ;;
esac

CORE_URL="https://buildbot.libretro.com/nightly/linux/$LIBRETRO_ARCH/latest/geolith_libretro.so.zip"
INFO_URL="https://raw.githubusercontent.com/libretro/libretro-super/master/dist/info/geolith_libretro.info"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SOURCE_CFG_DIR="$SCRIPT_DIR/system/configs/emulationstation"
SOURCE_SERVICE="$SCRIPT_DIR/system/services/GEOLITH_CORE"
DATA_DIR="/userdata/system/geolith"
SERVICE_DIR="/userdata/system/services"
SERVICE="$SERVICE_DIR/GEOLITH_CORE"
ES_CFG_DIR="/userdata/system/configs/emulationstation"

for file in "$SCRIPT_DIR/VERSION" "$SOURCE_SERVICE"; do
    if [ ! -s "$file" ]; then
        echo "[ERREUR] Fichier absent ou vide : $file"
        exit 1
    fi
done
VERSION="$(< "$SCRIPT_DIR/VERSION")"
if [[ ! "$VERSION" =~ ^[0-9]{1,6}\.[0-9]{1,6}\.[0-9]{1,6}$ ]]; then
    echo "[ERREUR] Version de l'installateur invalide : $VERSION"
    exit 1
fi

for config in es_systems_neogeocd.cfg es_systems_neogeo.cfg es_features_geolith.cfg; do
    if [ ! -s "$SOURCE_CFG_DIR/$config" ]; then
        echo "[ERREUR] Configuration absente ou vide : $SOURCE_CFG_DIR/$config"
        exit 1
    fi
done

download() {
    if command -v curl >/dev/null 2>&1; then
        curl -fSL --connect-timeout 15 --retry 3 "$1" -o "$2"
    elif command -v wget >/dev/null 2>&1; then
        wget -O "$2" "$1"
    else
        echo "[ERREUR] curl ou wget est necessaire."
        return 1
    fi
    if [ ! -s "$2" ]; then
        echo "[ERREUR] Telechargement vide : $1"
        return 1
    fi
}

echo "[1/5] Telechargement du core pour $ARCH..."
mkdir -p "$DATA_DIR" "$SERVICE_DIR" "$ES_CFG_DIR"
if [ "${GEOLITH_UPDATE:-0}" != "1" ]; then
    exec 9>"$DATA_DIR/.update.lock"
    if ! flock -n 9; then
        echo "[ERREUR] Une installation ou mise a jour est deja en cours."
        exit 1
    fi
fi
if [ -f "$DATA_DIR/VERSION" ]; then
    INSTALLED_VERSION="$(< "$DATA_DIR/VERSION")"
    if [[ ! "$INSTALLED_VERSION" =~ ^[0-9]{1,6}\.[0-9]{1,6}\.[0-9]{1,6}$ ]]; then
        echo "[ERREUR] Version installee invalide : $INSTALLED_VERSION"
        exit 1
    fi
    if bash "$SOURCE_SERVICE" is-newer "$INSTALLED_VERSION" "$VERSION"; then
        echo "[ERREUR] La version installee $INSTALLED_VERSION est plus recente que $VERSION."
        exit 1
    fi
fi
STAGE="$(mktemp -d "$DATA_DIR/.install.XXXXXX")"
download "$CORE_URL" "$STAGE/core.zip"
download "$INFO_URL" "$STAGE/geolith_libretro.info"
if ! unzip -p "$STAGE/core.zip" geolith_libretro.so > "$STAGE/geolith_libretro.so" ||
   [ ! -s "$STAGE/geolith_libretro.so" ]; then
    echo "[ERREUR] Archive du core invalide ou incompatible."
    exit 1
fi
printf '%s\n' "$LIBRETRO_ARCH" > "$STAGE/architecture"
chmod 755 "$STAGE/geolith_libretro.so"
chmod 644 "$STAGE/geolith_libretro.info" "$STAGE/architecture"

echo "[2/5] Stockage permanent et creation du service..."
cp "$SOURCE_SERVICE" "$STAGE/GEOLITH_CORE"
chmod 755 "$STAGE/GEOLITH_CORE"
mv -f "$STAGE/geolith_libretro.so" "$DATA_DIR/geolith_libretro.so"
mv -f "$STAGE/geolith_libretro.info" "$DATA_DIR/geolith_libretro.info"
mv -f "$STAGE/architecture" "$DATA_DIR/architecture"
mv -f "$STAGE/GEOLITH_CORE" "$SERVICE"

# L'appel direct permet de detecter une erreur de copie immediatement.
GEOLITH_SKIP_UPDATE=1 "$SERVICE" start
batocera-services enable GEOLITH_CORE
ENABLED=0
for service_name in $(batocera-settings-get system.services); do
    if [ "$service_name" = "GEOLITH_CORE" ]; then
        ENABLED=1
    fi
done
if [ "$ENABLED" -ne 1 ]; then
    echo "[ERREUR] Activation du service GEOLITH_CORE impossible."
    exit 1
fi

echo "[3/5] Configuration d'EmulationStation..."
for config in es_systems_neogeocd.cfg es_systems_neogeo.cfg es_features_geolith.cfg; do
    cp "$SOURCE_CFG_DIR/$config" "$STAGE/$config"
    if [ -f "$ES_CFG_DIR/$config" ] && ! cmp -s "$STAGE/$config" "$ES_CFG_DIR/$config"; then
        backup="$ES_CFG_DIR/$config.geolith-backup.$(date +%Y%m%d%H%M%S).$$"
        cp -p "$ES_CFG_DIR/$config" "$backup"
        echo "      Ancienne configuration sauvegardee : $backup"
    fi
    chmod 644 "$STAGE/$config"
    mv -f "$STAGE/$config" "$ES_CFG_DIR/$config"
done

RA_GEO_OPT="/userdata/system/configs/retroarch/config/Geolith/neogeo.opt"
if [ -f "$RA_GEO_OPT" ]; then
    backup="$RA_GEO_OPT.geolith-backup.$(date +%Y%m%d%H%M%S).$$"
    mv "$RA_GEO_OPT" "$backup"
    echo "      Anciennes options RetroArch sauvegardees : $backup"
fi

echo "[4/5] Verification des BIOS dans /userdata/bios..."
MISSING_COUNT=0
for bios in neocdz.zip neocd.zip neogeo.zip aes.zip; do
    if [ -f "/userdata/bios/$bios" ]; then
        echo "      [OK] $bios"
    else
        echo "      [MANQUANT] $bios (selon le systeme utilise)"
        MISSING_COUNT=$((MISSING_COUNT + 1))
    fi
done
if [ ! -f /userdata/bios/irrmaze.zip ]; then
    echo "      [OPTIONNEL] irrmaze.zip (The Irritating Maze)"
fi

mkdir -p "$STAGE/installer/system/configs/emulationstation" "$STAGE/installer/system/services"
cp "$SCRIPT_DIR/install.sh" "$STAGE/installer/install.sh"
chmod 755 "$STAGE/installer/install.sh"
cp "$SOURCE_SERVICE" "$STAGE/installer/system/services/GEOLITH_CORE"
for config in es_systems_neogeocd.cfg es_systems_neogeo.cfg es_features_geolith.cfg; do
    cp "$SOURCE_CFG_DIR/$config" "$STAGE/installer/system/configs/emulationstation/$config"
done
cp "$SCRIPT_DIR/VERSION" "$STAGE/installer/VERSION"
mkdir -p "$DATA_DIR/installer"
cp -R "$STAGE/installer/." "$DATA_DIR/installer/"
cp "$SCRIPT_DIR/VERSION" "$STAGE/VERSION"
chmod 644 "$STAGE/VERSION"
mv -f "$STAGE/VERSION" "$DATA_DIR/VERSION"

echo "[5/5] Installation terminee sans batocera-save-overlay."
echo "      Core et fiche : $DATA_DIR"
echo "      Service actif au demarrage : GEOLITH_CORE"
echo "      Cartouches : .neo ; CD : .cue ou .chd."
if [ "$MISSING_COUNT" -gt 0 ]; then
    echo "      $MISSING_COUNT BIOS absent(s) ; ajoutez ceux necessaires dans /userdata/bios."
fi
touch "${GEOLITH_STATUS:?Fichier de statut non defini}"
if [ "${GEOLITH_UPDATE:-0}" != "1" ]; then
    echo "      Redemarrage d'EmulationStation dans 6 secondes..."
    sleep 6
fi
