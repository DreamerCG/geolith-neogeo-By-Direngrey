# GeoLith sur Batocera

Installe GeoLith pour les jeux Neo Geo et Neo Geo CD, avec les BIOS et jeux de
test fournis.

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
