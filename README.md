# Last Station

**Last Station** est un jeu de gestion et de défense ferroviaire en vue de côté. À chaque gare, vous décidez comment investir vos recettes. Un wagon de production rapporte davantage sur le prochain trajet, mais une tourelle ou une réparation peut faire la différence face aux drones.

Le jeu propose une campagne à travers sept biomes et un mode Survie avec des handicaps facultatifs.

## Lancer le jeu

1. Ouvrez **Godot 4.7.1** et choisissez **Importer** dans le gestionnaire de projets.
2. Sélectionnez le fichier [project.godot](project.godot) à la racine du dépôt.
3. Attendez la fin de l’import des ressources, puis appuyez sur **F5** pour lancer le jeu depuis le menu principal.

Si la commande `godot` est disponible dans votre terminal, vous pouvez aussi lancer le jeu depuis la racine du dépôt.

```sh
godot --path .
```

Le français et l’anglais sont disponibles dans les options. Une [édition anglaise autonome](english/README.md) possède son propre dossier de sauvegardes.

## Premier trajet

- **En gare**, sélectionnez la locomotive ou un wagon pour consulter son état et ses améliorations. Les personnages du quai donnent des conseils facultatifs.
- **En route**, les wagons produisent des ressources jusqu’à la limite de stockage. Les tourelles tirent automatiquement. Vous pouvez activer vos pouvoirs et régler la vitesse du jeu.
- **À l’arrivée**, vendez vos ressources au comptoir, réparez le convoi et préparez le prochain départ.

Sur PC, utilisez la souris pour interagir et **Échap** pour fermer un panneau ou ouvrir la pause. Sur Android, touchez directement les éléments du jeu.

## Sauvegardes et tests

La partie en cours se trouve dans `user://savegame.json`. Sous Windows, le projet principal utilise par défaut le dossier `%APPDATA%\Godot\app_userdata\Last Station\`.

Avant de tester une nouvelle partie ou une ancienne version, faites une copie de votre sauvegarde. Pour vérifier le fonctionnement du jeu après une modification, effectuez un trajet, vendez les ressources, améliorez un wagon puis vérifiez que la reprise de partie conserve vos achats.

## Repères dans le projet

| Fichier ou dossier | Rôle |
| --- | --- |
| [menu.tscn](menu.tscn) | Menu principal et scène de démarrage |
| [main.gd](main.gd) | Déroulement des trajets et des arrêts en gare |
| [balance.gd](balance.gd) | Paramètres d’équilibrage |
| [save_game.gd](save_game.gd) | Lecture, écriture et migration des sauvegardes |
| [assets/](assets/) | Illustrations, sprites, interface, musiques et bruitages |
| [game_design.md](game_design.md) | Règles du jeu, progression et architecture technique |

Pour ajouter des médias, suivez les [conventions du projet](AGENTS.md) et les [consignes audio](assets/audio/README.txt).
