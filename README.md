# GeoLith sur Batocera

Installe GeoLith pour les jeux Neo Geo et Neo Geo CD, avec les BIOS et jeux de
test fournis.

Script initial : @Direngrey.

## Ce que l'installation ajoute

- Le core GeoLith pour les cartouches Neo Geo et les jeux Neo Geo CD.
- De nouvelles configurations EmulationStation (`es_systems`) pour Neo Geo et
  Neo Geo CD. FBNeo reste le core par defaut pour Neo Geo ; GeoLith est le
  premier core propose pour Neo Geo CD.
- Les options GeoLith dans EmulationStation (`es_features`) : choix du BIOS
  et de la region, modele de console CD, carte memoire, chargements CD,
  freeplay, menu DIP switch, mode quatre joueurs et overclocking.
- Un service qui restaure le core au demarrage et verifie les mises a jour,
  sans sauvegarde de l'overlay Batocera.

Les configurations existantes differentes sont sauvegardees avant remplacement.

## Installation

Connectez-vous en SSH a Batocera, puis lancez :

```bash
curl -fsSL https://raw.githubusercontent.com/DreamerCG/geolith-neogeo-By-Direngrey/main/install.sh | bash
```

La progression s'affiche dans le terminal, sans interrompre l'ecran de jeu.

## Apres l'installation

Redemarrez EmulationStation lorsque vous le souhaitez pour appliquer les
nouveaux reglages. Vous pouvez aussi le faire en SSH :

```bash
batocera-es-swissknife --restart
```

Les mises a jour de GeoLith et de son installateur sont verifiees
automatiquement au demarrage de Batocera.

En cas de probleme, consultez `/tmp/geolith-install.log` pour l'installation
ou `/userdata/system/geolith/update.log` pour le service.
