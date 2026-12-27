# GeoLith sur Batocera

L'installateur telecharge le core GeoLith et ses metadonnees et configure
EmulationStation pour Neo Geo et Neo Geo CD.
Il n'utilise pas `batocera-save-overlay` : le core et ses metadonnees sont
conserves dans `/userdata/system/geolith` et restaures au demarrage par le
service `GEOLITH_CORE`.

## Installation

Pour installer depuis l'archive du depot, si elle contient les dossiers `bios`
et `roms`, executez en tant que root :

```bash
curl -fsSL https://raw.githubusercontent.com/DreamerCG/geolith-neogeo-By-Direngrey/main/install.sh | bash
```

Cette commande necessite `curl` et `unzip`.

Pour une installation manuelle :

Copiez `install.sh`, `VERSION` et les dossiers `system`, `bios` et `roms` en
conservant leur arborescence sur Batocera. Par exemple :

```text
/userdata/roms/ports/GeoLith/
  install.sh
  VERSION
  bios/
  roms/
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
L'installation s'affiche uniquement dans le terminal qui l'a lancee, notamment
en SSH. Le journal est disponible dans `/tmp/geolith-install.log`. Les etapes
et les resultats sont resumes ; les erreurs et les sauvegardes sont signalees.
Les couleurs s'affichent uniquement dans un terminal compatible ; definissez
`NO_COLOR=1` pour les desactiver. Le journal ne contient pas de codes couleur.

L'installateur ne redemarre pas EmulationStation pour ne pas interrompre
l'utilisateur. Les configurations seront prises en compte au prochain
redemarrage ; si necessaire, lancez `batocera-es-swissknife --restart` en SSH
au moment voulu.

L'installateur copie les fichiers locaux de `bios` dans `/userdata/bios` et
ceux de `roms` dans `/userdata/roms`, en conservant les sous-dossiers. Les
fichiers identiques ne sont pas recopies ; les fichiers existants differents
sont sauvegardes dans `/userdata/system/geolith/backups` avant remplacement.
Les dossiers source ne doivent pas contenir de liens symboliques. Un manifeste
de checksums SHA-256 dans `/userdata/system/geolith/assets` permet une
reinstallation sans les sources si tous les fichiers installes sont encore
presents et inchanges. Si un dossier
source est fourni, ses fichiers sont compares et copies si necessaire. Les
BIOS requis dependent des systemes utilises : l'installateur signale les
archives manquantes apres la copie.

## Mises a jour

Au demarrage, le service restaure d'abord le core depuis le stockage permanent,
meme sans connexion. Il verifie ensuite en arriere-plan la version de
l'installateur sur la branche `main` de ce depot et telecharge automatiquement
les nouvelles versions. Le core et sa fiche sont egalement mis a jour depuis
Libretro. Les modifications de configuration EmulationStation sont prises en
compte apres son prochain redemarrage ; le service ne le redemarre pas.

La copie installee de l'installateur se trouve dans
`/userdata/system/geolith/installer`. La copie initialement telechargee n'est
pas modifiee ; la copie installee utilise les marqueurs pour verifier les BIOS
et ROMs existants lors d'une reinstallation manuelle. Si des fichiers manquent,
replacez leurs dossiers source a cote de l'installateur. Les mises a jour
automatiques ne telechargent ni ne remplacent les BIOS et ROMs.
Le journal des mises a jour se trouve dans `/userdata/system/geolith/update.log`.
Une verification est relancee au prochain demarrage apres une erreur reseau.
Pour publier une mise a jour de l'installateur, augmentez `VERSION` au format
`majeur.mineur.correctif` et publiez tous les fichiers sur la branche `main`.
