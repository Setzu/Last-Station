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

## Architecture

Le projet démarre dans [ui/menu.tscn](ui/menu.tscn). La scène [game/main.tscn](game/main.tscn) coordonne ensuite la partie. Les quatre Autoloads gardent leurs noms et leur ordre dans [project.godot](project.godot).

| Dossier | Responsabilité |
| --- | --- |
| [core/](core/) | Services partagés, sauvegardes, succès, audio, langues et règles d’équilibrage |
| [game/](game/) | Déroulement d’une partie, réseau ferroviaire, progression, mouvement, pouvoirs et économie |
| [entities/](entities/) | Wagons, tourelles, drones, projectiles et représentation du train |
| [world/](world/) | Biomes, gares, PNJ, météo, cycle lumineux et effets visuels |
| [ui/](ui/) | Menus, HUD, carte, panneaux et contrôles interactifs |
| [resources/](resources/) | Définitions des succès, dialogues bilingues et configuration des bus audio |
| [shaders/](shaders/) | Programmes graphiques du décor, de l’éclairage et de l’interface |
| [tests/](tests/) | Vérifications Godot de la V1 et des boss, avec sauvegardes isolées |

Les médias restent dans `assets/`. Les dossiers `english/` et `marketing/` sont exclus de l’import du projet principal par leurs fichiers `.gdignore`. Le [guide V1](V1.md) détaille les commandes de test. Pour préparer les exports Windows et Android, utilisez les préréglages du projet racine. Le préréglage Android produit un APK non signé.

## Repères dans le projet

| Fichier ou dossier | Rôle |
| --- | --- |
| [ui/menu.tscn](ui/menu.tscn) | Menu principal et scène de démarrage |
| [game/main.gd](game/main.gd) | Déroulement des trajets et des arrêts en gare |
| [core/balance.gd](core/balance.gd) | Paramètres d’équilibrage |
| [core/save_game.gd](core/save_game.gd) | Lecture, écriture et migration des sauvegardes |
| [assets/](assets/) | Illustrations, sprites, interface, musiques et bruitages |
| [game_design.md](game_design.md) | Règles du jeu, progression et architecture technique |

Pour ajouter des médias, suivez les [conventions du projet](AGENTS.md) et les [consignes audio](assets/audio/README.txt).
