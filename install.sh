#!/bin/bash

# Installateur GeoLith pour Batocera : aucune sauvegarde de l'overlay.
# Conserver les dossiers system, bios et roms a cote de ce script.
# Installation en root depuis le depot (bios et roms inclus ; curl et unzip requis) :
# curl -fsSL https://raw.githubusercontent.com/DreamerCG/geolith-neogeo-By-Direngrey/main/install.sh | bash

set -e

print_message() {
    local color="$1" message="$2"
    if [ -t 1 ] && [ "${TERM:-dumb}" != "dumb" ] && [ -z "${NO_COLOR:-}" ]; then
        printf '%s%s\033[0m\n' "$color" "$message"
    else
        printf '%s\n' "$message"
    fi
}

if [ -z "${BASH_SOURCE[0]:-}" ]; then
    if [ "$(id -u)" -ne 0 ]; then
        print_message $'\033[31m' "[ERREUR] Lancez cette commande en tant que root." >&2
        exit 1
    fi
    for command_name in curl unzip; do
        if ! command -v "$command_name" >/dev/null 2>&1; then
            print_message $'\033[31m' "[ERREUR] Commande requise introuvable : $command_name" >&2
            exit 1
        fi
    done
    DOWNLOAD_DIR="$(mktemp -d /tmp/geolith-download.XXXXXX)"
    trap 'rm -rf "$DOWNLOAD_DIR"' EXIT

    print_message $'\033[36m' "Telechargement des fichiers de l'installateur GeoLith..."
    curl -fsSL --connect-timeout 15 --retry 3 \
        "https://github.com/DreamerCG/geolith-neogeo-By-Direngrey/archive/refs/heads/main.zip" \
        -o "$DOWNLOAD_DIR/geolith.zip"
    unzip -q "$DOWNLOAD_DIR/geolith.zip" -d "$DOWNLOAD_DIR"

    INSTALLER="$DOWNLOAD_DIR/geolith-neogeo-By-Direngrey-main/install.sh"
    if [ ! -f "$INSTALLER" ]; then
        print_message $'\033[31m' "[ERREUR] Installateur absent de l'archive." >&2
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

    if "$SCRIPT_PATH" && [ -f "$GEOLITH_STATUS" ]; then
        print_message $'\033[33m' "Redemarrez Batocera, puis actualisez la liste des jeux dans EmulationStation."
        print_message $'\033[36m' "Script initial : @direngrey31"
    else
        print_message $'\033[31m' "[ERREUR] Installation incomplete. Consultez /tmp/geolith-install.log." >&2
        exit 1
    fi
    exit 0
fi

LOG_FILE="/tmp/geolith-install.log"
exec 3>&1 4>&2
if [ -t 1 ] && [ "${TERM:-dumb}" != "dumb" ] && [ -z "${NO_COLOR:-}" ]; then
    colorize() {
        local line color
        while IFS= read -r line || [ -n "$line" ]; do
            case "$line" in
                "") printf '\n'; continue ;;
                *"[ERREUR]"*) color=$'\033[31m' ;;
                *"[MANQUANT]"*|*"[OPTIONNEL]"*|*"BIOS absent"*|*"Sauvegardes :"*|*"sauvegardee"*) color=$'\033[33m' ;;
                \[7/7\]*) color=$'\033[1;32m' ;;
                \[[1-7]/7\]*) color=$'\033[1;36m' ;;
                *"[OK]"*|"      bios :"*|"      roms :"*) color=$'\033[32m' ;;
                "===="*|"  INSTALLATION DE GEOLITH"*) color=$'\033[1;36m' ;;
                *) color=$'\033[37m' ;;
            esac
            printf '%s%s\033[0m\n' "$color" "$line"
        done
    }
    exec > >(set -o pipefail; tee "$LOG_FILE" | colorize) 2>&1
else
    exec > >(tee "$LOG_FILE") 2>&1
fi
LOG_PID=$!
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
    # Termine l'affichage et l'ecriture du journal avant le retour au lanceur.
    exec 1>&3 2>&4
    if ! wait "$LOG_PID"; then
        print_message $'\033[31m' "[ERREUR] Ecriture du journal ou affichage impossible : $LOG_FILE" >&2
        result=1
    fi
    trap - EXIT
    exit "$result"
}
trap on_exit EXIT

echo "============================================================"
echo "  INSTALLATION DE GEOLITH SUR BATOCERA - SANS OVERLAY"
echo "============================================================"

printf '\n[1/7] Verification des prerequis et des fichiers...\n'
if [ "$(id -u)" -ne 0 ]; then
    echo "[ERREUR] Lancez ce script en tant que root."
    exit 1
fi
for command_name in batocera-services batocera-settings-get unzip flock sha256sum; do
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
        if ! curl -fsSL --connect-timeout 15 --retry 3 "$1" -o "$2"; then
            echo "[ERREUR] Telechargement impossible : $1" >&2
            return 1
        fi
    elif command -v wget >/dev/null 2>&1; then
        if ! wget -q -O "$2" "$1"; then
            echo "[ERREUR] Telechargement impossible : $1" >&2
            return 1
        fi
    else
        echo "[ERREUR] curl ou wget est necessaire."
        return 1
    fi
    if [ ! -s "$2" ]; then
        echo "[ERREUR] Telechargement vide : $1"
        return 1
    fi
}

assets_installed() {
    local category="$1" relative expected actual count=0
    local manifest="$DATA_DIR/assets/$category.manifest"
    [ -s "$manifest" ] || return 1
    while IFS= read -r -d '' expected; do
        if [[ ! "$expected" =~ ^[0-9a-f]{64}$ ]] ||
           ! IFS= read -r -d '' relative; then
            echo "[ERREUR] Manifeste invalide : $manifest" >&2
            return 1
        fi
        case "/$relative/" in
            *"/../"*|*"//"*)
                echo "[ERREUR] Chemin invalide dans le manifeste : $manifest" >&2
                return 1
                ;;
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
        count=$((count + 1))
    done < "$manifest"
    if [ -z "$expected" ] && [ "$count" -gt 0 ]; then
        echo "      $category : $count fichier(s) verifies (SHA-256)."
        return 0
    fi
    echo "[ERREUR] Manifeste invalide : $manifest" >&2
    return 1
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
                    echo "      Sauvegardes : $BACKUP_DIR"
                fi
                mkdir -p "$BACKUP_DIR/$category/$(dirname "$relative")"
                cp -p "$destination" "$BACKUP_DIR/$category/$relative"
                backed_up=$((backed_up + 1))
            fi
        fi
        if [ "$needs_copy" -eq 1 ]; then
            COPY_TMP="$(mktemp "$destination_parent/.geolith-install.XXXXXX")"
            cp -p "$source" "$COPY_TMP"
            if ! cmp -s "$source" "$COPY_TMP"; then
                echo "[ERREUR] La copie ne correspond pas au fichier source : $source" >&2
                return 1
            fi
            mv -f "$COPY_TMP" "$destination"
            COPY_TMP=""
            copied=$((copied + 1))
        fi
        checksum="$(sha256sum < "$destination")"
        printf '%s\0%s\0' "${checksum%% *}" "$relative" >> "$STAGE/$category.manifest"
    done < "$list"
    mkdir -p "$DATA_DIR/assets"
    mv -f "$STAGE/$category.manifest" "$DATA_DIR/assets/$category.manifest"
    echo "      $category : $copied copie(s), $unchanged identique(s), $backed_up sauvegarde(s) ; checksums enregistres."
}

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
if [ "${GEOLITH_UPDATE:-0}" != "1" ]; then
    for category in bios roms; do
        source_dir="$SCRIPT_DIR/$category"
        : > "$STAGE/$category.list"
        if [ -L "$source_dir" ]; then
            echo "[ERREUR] Dossier source symbolique non pris en charge : $source_dir"
            exit 1
        fi
        if [ -d "$source_dir" ]; then
            unsupported="$(find "$source_dir" ! -type d ! -type f -print -quit)"
            if [ -n "$unsupported" ]; then
                echo "[ERREUR] Fichier special ou lien symbolique non pris en charge : $unsupported"
                exit 1
            fi
            find "$source_dir" -type f -print0 > "$STAGE/$category.list"
        fi
        if [ ! -s "$STAGE/$category.list" ]; then
            if ! assets_installed "$category"; then
                echo "[ERREUR] Fournissez les fichiers dans $source_dir : installation precedente introuvable ou incomplete."
                exit 1
            fi
        fi
    done
fi
echo "      Version $VERSION ; architecture $ARCH."

printf '\n[2/7] Telechargement et verification du core pour %s...\n' "$ARCH"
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

printf '\n[3/7] Installation permanente et activation du service...\n'
cp "$SOURCE_SERVICE" "$STAGE/GEOLITH_CORE"
chmod 755 "$STAGE/GEOLITH_CORE"
mv -f "$STAGE/geolith_libretro.so" "$DATA_DIR/geolith_libretro.so"
mv -f "$STAGE/geolith_libretro.info" "$DATA_DIR/geolith_libretro.info"
mv -f "$STAGE/architecture" "$DATA_DIR/architecture"
mv -f "$STAGE/GEOLITH_CORE" "$SERVICE"

# Affiche les details du service uniquement en cas d'erreur.
if ! GEOLITH_SKIP_UPDATE=1 GEOLITH_SKIP_ROM_SCAN=1 "$SERVICE" start > "$STAGE/service-start.log"; then
    cat "$STAGE/service-start.log" >&2
    echo "[ERREUR] Demarrage du service impossible ; voir $DATA_DIR/update.log." >&2
    exit 1
fi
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

printf "\n[4/7] Configuration d'EmulationStation...\n"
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

printf '\n[5/7] Installation et verification des BIOS et ROMs...\n'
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
    if ! "$SERVICE" scan-roms; then
        echo "[ERREUR] Configuration automatique des ROMs Neo Geo impossible."
        exit 1
    fi
fi

printf '\n[6/7] Verification des BIOS dans /userdata/bios...\n'
MISSING_COUNT=0
for bios in neocdz.zip neocd.zip neogeo.zip aes.zip; do
    if [ ! -f "/userdata/bios/$bios" ]; then
        echo "      [MANQUANT] $bios (selon le systeme utilise)"
        MISSING_COUNT=$((MISSING_COUNT + 1))
    fi
done
if [ "$MISSING_COUNT" -eq 0 ]; then
    echo "      [OK] Tous les BIOS principaux sont presents."
fi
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

printf '\n[7/7] Installation terminee sans batocera-save-overlay.\n'
if [ "$MISSING_COUNT" -gt 0 ]; then
    echo "      $MISSING_COUNT BIOS absent(s) ; ajoutez ceux necessaires dans /userdata/bios."
fi
touch "${GEOLITH_STATUS:?Fichier de statut non defini}"
