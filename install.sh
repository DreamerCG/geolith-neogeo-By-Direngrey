#!/bin/bash

# Installateur GeoLith pour Batocera : aucune sauvegarde de l'overlay.
# Conserver les dossiers system, bios et roms a cote de ce script.
# Installation en root depuis le depot (bios et roms inclus ; curl et unzip requis) :
# curl -fsSL https://raw.githubusercontent.com/DreamerCG/geolith-neogeo-By-Direngrey/main/install.sh | bash

set -e

if [ -z "${BASH_SOURCE[0]:-}" ]; then
    if [ "$(id -u)" -ne 0 ]; then
        echo "[ERREUR] Lancez cette commande en tant que root." >&2
        exit 1
    fi
    for command_name in curl unzip; do
        if ! command -v "$command_name" >/dev/null 2>&1; then
            echo "[ERREUR] Commande requise introuvable : $command_name" >&2
            exit 1
        fi
    done
    DOWNLOAD_DIR="$(mktemp -d /tmp/geolith-download.XXXXXX)"
    trap 'rm -rf "$DOWNLOAD_DIR"' EXIT

    echo "Telechargement des fichiers de l'installateur GeoLith..."
    curl -fL --connect-timeout 15 --retry 3 \
        "https://github.com/DreamerCG/geolith-neogeo-By-Direngrey/archive/refs/heads/main.zip" \
        -o "$DOWNLOAD_DIR/geolith.zip"
    unzip -q "$DOWNLOAD_DIR/geolith.zip" -d "$DOWNLOAD_DIR"

    INSTALLER="$DOWNLOAD_DIR/geolith-neogeo-By-Direngrey-main/install.sh"
    if [ ! -f "$INSTALLER" ]; then
        echo "[ERREUR] Installateur absent de l'archive." >&2
        exit 1
    fi
    chmod +x "$INSTALLER"
    unset GEOLITH_WORKER GEOLITH_STATUS GEOLITH_UPDATE
    "$INSTALLER"
    exit
fi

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
    if [ -n "${COPY_TMP:-}" ]; then
        rm -f -- "$COPY_TMP"
    fi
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

echo "[1/7] Verification des prerequis et des fichiers..."
if [ "$(id -u)" -ne 0 ]; then
    echo "[ERREUR] Lancez ce script en tant que root."
    exit 1
fi
echo "      [OK] Droits root."
for command_name in batocera-services batocera-settings-get batocera-es-swissknife unzip flock sha256sum; do
    if ! command -v "$command_name" >/dev/null 2>&1; then
        echo "[ERREUR] Commande requise introuvable : $command_name"
        exit 1
    fi
    echo "      [OK] Commande : $command_name"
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
echo "      [OK] Architecture : $ARCH (core $LIBRETRO_ARCH)"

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
    echo "      [OK] Fichier : $file"
done
VERSION="$(< "$SCRIPT_DIR/VERSION")"
if [[ ! "$VERSION" =~ ^[0-9]{1,6}\.[0-9]{1,6}\.[0-9]{1,6}$ ]]; then
    echo "[ERREUR] Version de l'installateur invalide : $VERSION"
    exit 1
fi
echo "      [OK] Version de l'installateur : $VERSION"

for config in es_systems_neogeocd.cfg es_systems_neogeo.cfg es_features_geolith.cfg; do
    if [ ! -s "$SOURCE_CFG_DIR/$config" ]; then
        echo "[ERREUR] Configuration absente ou vide : $SOURCE_CFG_DIR/$config"
        exit 1
    fi
    echo "      [OK] Configuration source : $SOURCE_CFG_DIR/$config"
done

download() {
    echo "      Telechargement : $1"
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
    echo "      [OK] Fichier telecharge : $2"
}

assets_installed() {
    local category="$1" relative expected actual count=0
    local manifest="$DATA_DIR/assets/$category.manifest"
    [ -s "$manifest" ] || return 1
    echo "      Verification du manifeste : $manifest"
    while IFS= read -r -d '' expected; do
        if [[ ! "$expected" =~ ^[0-9a-f]{64}$ ]] ||
           ! IFS= read -r -d '' relative; then
            echo "[ERREUR] Manifeste invalide : $manifest" >&2
            return 1
        fi
        case "/$relative/" in
            *"/../"*|*"//"*) return 1 ;;
        esac
        if [ -L "/userdata/$category/$relative" ] ||
           [ ! -f "/userdata/$category/$relative" ]; then
            echo "[ERREUR] Fichier installe introuvable : /userdata/$category/$relative" >&2
            return 1
        fi
        if ! actual="$(sha256sum < "/userdata/$category/$relative")"; then
            echo "[ERREUR] Calcul du checksum impossible : /userdata/$category/$relative" >&2
            return 1
        fi
        if [ "${actual%% *}" != "$expected" ]; then
            echo "[ERREUR] Checksum different : /userdata/$category/$relative" >&2
            return 1
        fi
        echo "      [OK] SHA-256 : /userdata/$category/$relative"
        count=$((count + 1))
    done < "$manifest"
    [ -z "$expected" ] && [ "$count" -gt 0 ]
}

copy_assets() {
    local source_dir="$1" destination_dir="$2" list="$3" category="$4"
    local source relative destination destination_parent status checksum needs_copy
    local copied=0 unchanged=0 backed_up=0

    while IFS= read -r -d '' source; do
        relative="${source#"$source_dir"/}"
        destination="$destination_dir/$relative"
        destination_parent="$(dirname "$destination")"
        needs_copy=1
        mkdir -p "$destination_parent"
        if [ -L "$destination" ] || { [ -e "$destination" ] && [ ! -f "$destination" ]; }; then
            echo "[ERREUR] La destination n'est pas un fichier ordinaire : $destination" >&2
            return 1
        fi
        if [ -f "$destination" ]; then
            if cmp -s "$source" "$destination"; then
                unchanged=$((unchanged + 1))
                needs_copy=0
            else
                status=$?
                if [ "$status" -ne 1 ]; then
                    echo "[ERREUR] Comparaison impossible : $destination" >&2
                    return 1
                fi
            fi
            if [ "$needs_copy" -eq 1 ]; then
                if [ -z "${BACKUP_DIR:-}" ]; then
                    mkdir -p "$DATA_DIR/backups"
                    BACKUP_DIR="$(mktemp -d "$DATA_DIR/backups/install.XXXXXX")"
                fi
                mkdir -p "$BACKUP_DIR/$category/$(dirname "$relative")"
                cp -p "$destination" "$BACKUP_DIR/$category/$relative"
                echo "      Sauvegarde : $BACKUP_DIR/$category/$relative"
                backed_up=$((backed_up + 1))
            fi
        fi
        if [ "$needs_copy" -eq 1 ]; then
            echo "      Copie : $source -> $destination"
            COPY_TMP="$(mktemp "$destination_parent/.geolith-install.XXXXXX")"
            cp -p "$source" "$COPY_TMP"
            if ! cmp -s "$source" "$COPY_TMP"; then
                echo "[ERREUR] La copie ne correspond pas au fichier source : $source" >&2
                return 1
            fi
            mv -f "$COPY_TMP" "$destination"
            COPY_TMP=""
            copied=$((copied + 1))
        else
            echo "      [OK] Fichier identique : $destination"
        fi
        checksum="$(sha256sum < "$destination")"
        echo "      [OK] SHA-256 : $destination (${checksum%% *})"
        printf '%s\0%s\0' "${checksum%% *}" "$relative" >> "$STAGE/$category.manifest"
    done < "$list"
    mkdir -p "$DATA_DIR/assets"
    mv -f "$STAGE/$category.manifest" "$DATA_DIR/assets/$category.manifest"
    echo "      [OK] Manifeste enregistre : $DATA_DIR/assets/$category.manifest"
    echo "      $category : $copied copie(s), $unchanged identique(s), $backed_up sauvegarde(s)."
}

mkdir -p "$DATA_DIR" "$SERVICE_DIR" "$ES_CFG_DIR"
if [ "${GEOLITH_UPDATE:-0}" != "1" ]; then
    exec 9>"$DATA_DIR/.update.lock"
    if ! flock -n 9; then
        echo "[ERREUR] Une installation ou mise a jour est deja en cours."
        exit 1
    fi
    echo "      [OK] Aucune autre installation ou mise a jour en cours."
else
    echo "      Mise a jour automatique : verrou conserve par le service."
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
    echo "      [OK] Version installee : $INSTALLED_VERSION"
else
    echo "      Premiere installation : aucune version precedente."
fi
STAGE="$(mktemp -d "$DATA_DIR/.install.XXXXXX")"
echo "      Repertoire temporaire : $STAGE"
if [ "${GEOLITH_UPDATE:-0}" != "1" ]; then
    for category in bios roms; do
        source_dir="$SCRIPT_DIR/$category"
        : > "$STAGE/$category.list"
        if [ -L "$source_dir" ]; then
            echo "[ERREUR] Dossier source symbolique non pris en charge : $source_dir"
            exit 1
        fi
        if [ -d "$source_dir" ]; then
            echo "      Analyse des fichiers : $source_dir"
            unsupported="$(find "$source_dir" ! -type d ! -type f -print -quit)"
            if [ -n "$unsupported" ]; then
                echo "[ERREUR] Fichier special ou lien symbolique non pris en charge : $unsupported"
                exit 1
            fi
            find "$source_dir" -type f -print0 > "$STAGE/$category.list"
        fi
        if [ -s "$STAGE/$category.list" ]; then
            echo "      [OK] Fichiers $category disponibles pour installation."
        else
            echo "      Sources $category absentes ou vides : verification de l'installation precedente."
            if ! assets_installed "$category"; then
                echo "[ERREUR] Fournissez les fichiers dans $source_dir : installation precedente introuvable ou incomplete."
                exit 1
            fi
            echo "      [OK] Fichiers $category deja installes et verifies."
        fi
    done
else
    echo "      Mise a jour automatique : verification des sources BIOS et ROMs ignoree."
fi

echo "[2/7] Telechargement et verification du core pour $ARCH..."
download "$CORE_URL" "$STAGE/core.zip"
download "$INFO_URL" "$STAGE/geolith_libretro.info"
echo "      Extraction du core depuis l'archive..."
if ! unzip -p "$STAGE/core.zip" geolith_libretro.so > "$STAGE/geolith_libretro.so" ||
   [ ! -s "$STAGE/geolith_libretro.so" ]; then
    echo "[ERREUR] Archive du core invalide ou incompatible."
    exit 1
fi
echo "      [OK] Archive extraite et core non vide."
printf '%s\n' "$LIBRETRO_ARCH" > "$STAGE/architecture"
chmod 755 "$STAGE/geolith_libretro.so"
chmod 644 "$STAGE/geolith_libretro.info" "$STAGE/architecture"

echo "[3/7] Installation permanente et activation du service..."
cp "$SOURCE_SERVICE" "$STAGE/GEOLITH_CORE"
chmod 755 "$STAGE/GEOLITH_CORE"
mv -f "$STAGE/geolith_libretro.so" "$DATA_DIR/geolith_libretro.so"
mv -f "$STAGE/geolith_libretro.info" "$DATA_DIR/geolith_libretro.info"
mv -f "$STAGE/architecture" "$DATA_DIR/architecture"
mv -f "$STAGE/GEOLITH_CORE" "$SERVICE"
echo "      [OK] Core, fiche et architecture stockes dans $DATA_DIR."
echo "      [OK] Service installe : $SERVICE"

# L'appel direct permet de detecter une erreur de copie immediatement.
echo "      Restauration du core dans /usr/lib/libretro..."
GEOLITH_SKIP_UPDATE=1 "$SERVICE" start
echo "      Activation du service au demarrage..."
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
echo "      [OK] Service GEOLITH_CORE active."

echo "[4/7] Configuration d'EmulationStation..."
for config in es_systems_neogeocd.cfg es_systems_neogeo.cfg es_features_geolith.cfg; do
    cp "$SOURCE_CFG_DIR/$config" "$STAGE/$config"
    if [ -f "$ES_CFG_DIR/$config" ] && ! cmp -s "$STAGE/$config" "$ES_CFG_DIR/$config"; then
        backup="$ES_CFG_DIR/$config.geolith-backup.$(date +%Y%m%d%H%M%S).$$"
        cp -p "$ES_CFG_DIR/$config" "$backup"
        echo "      Ancienne configuration sauvegardee : $backup"
    fi
    chmod 644 "$STAGE/$config"
    mv -f "$STAGE/$config" "$ES_CFG_DIR/$config"
    echo "      [OK] Configuration installee : $ES_CFG_DIR/$config"
done

RA_GEO_OPT="/userdata/system/configs/retroarch/config/Geolith/neogeo.opt"
if [ -f "$RA_GEO_OPT" ]; then
    backup="$RA_GEO_OPT.geolith-backup.$(date +%Y%m%d%H%M%S).$$"
    mv "$RA_GEO_OPT" "$backup"
    echo "      Anciennes options RetroArch sauvegardees : $backup"
else
    echo "      [OK] Aucun ancien fichier neogeo.opt a desactiver."
fi

echo "[5/7] Installation et verification des BIOS et ROMs..."
if [ "${GEOLITH_UPDATE:-0}" = "1" ]; then
    echo "      Mise a jour automatique : BIOS et ROMs existants conserves."
else
    for category in bios roms; do
        if [ -s "$STAGE/$category.list" ]; then
            copy_assets "$SCRIPT_DIR/$category" "/userdata/$category" "$STAGE/$category.list" "$category"
        else
            echo "      $category : fichiers deja installes, copies inutiles."
        fi
    done
fi

echo "[6/7] Verification des BIOS dans /userdata/bios..."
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

echo "      Enregistrement de l'installateur et de sa version..."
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
echo "      [OK] Installateur enregistre dans $DATA_DIR/installer (version $VERSION)."

echo "[7/7] Installation terminee sans batocera-save-overlay."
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
