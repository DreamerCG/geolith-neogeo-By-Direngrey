# GeoLith sur Batocera

L'installateur telecharge le core GeoLith et ses metadonnees, configure
EmulationStation pour Neo Geo et Neo Geo CD, puis redemarre EmulationStation.
Il n'utilise pas `batocera-save-overlay` : le core et ses metadonnees sont
conserves dans `/userdata/system/geolith` et restaures au demarrage par le
service `GEOLITH_CORE`.

## Installation

Copiez `install.sh`, `VERSION` et le dossier `system` en
conservant leur arborescence sur Batocera. Par exemple :

```text
/userdata/roms/ports/GeoLith/
  install.sh
  VERSION
  system/services/GEOLITH_CORE
  system/configs/emulationstation/
    es_systems_neogeo.cfg
    es_systems_neogeocd.cfg
    es_features_geolith.cfg
```

Rendez `install.sh` executable et lancez-le en tant que root. Les trois
configurations sont copiees vers `/userdata/system/configs/emulationstation`.
Les versions existantes differentes sont sauvegardees avant
remplacement. L'ancien fichier d'options RetroArch `neogeo.opt`, s'il existe,
est egalement sauvegarde afin de laisser EmulationStation gerer les options.
Le journal d'installation est disponible dans `/tmp/geolith-install.log`.

Les BIOS requis dependent des systemes utilises : placez les archives
necessaires dans `/userdata/bios`. L'installateur signale celles qui manquent.

## Mises a jour

Au demarrage, le service restaure d'abord le core depuis le stockage permanent,
meme sans connexion. Il verifie ensuite en arriere-plan la version de
l'installateur sur la branche `main` de ce depot et telecharge automatiquement
les nouvelles versions. Le core et sa fiche sont egalement mis a jour depuis
Libretro. Les modifications de configuration EmulationStation sont prises en
compte apres son prochain redemarrage ; le service ne le redemarre pas.

La copie installee de l'installateur se trouve dans
`/userdata/system/geolith/installer`. La copie initialement telechargee n'est
pas modifiee ; pour une reinstallation manuelle, utilisez la copie installee.
Le journal des mises a jour se trouve dans `/userdata/system/geolith/update.log`.
Une verification est relancee au prochain demarrage apres une erreur reseau.
Pour publier une mise a jour de l'installateur, augmentez `VERSION` au format
`majeur.mineur.correctif` et publiez tous les fichiers sur la branche `main`.
