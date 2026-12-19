# Last Station

## Règle d’or des assets

Tout média ajouté au projet doit être classé dans `assets/` dès son arrivée, avant son intégration. La racine du projet et celle de `assets/` ne servent pas de dossiers de dépôt. Cette règle vaut aussi pour les fichiers fournis par le joueur, les créations générées, les variantes et les captures de test.

- Choisir un nom anglais descriptif en `snake_case`, en minuscules sans espaces, accents, horodatage ni identifiant de génération. Garder la véritable extension du format.
- Placer les sons et musiques dans `assets/audio/`. Suivre les conventions de `assets/audio/README.txt` et du gestionnaire audio.
- Ranger les sprites du convoi, des drones et des armes dans `assets/sprites/`, les panoramas dans `assets/biomes/`, les gares et voies dans `assets/environment/` et les éléments d’interface dans `assets/ui/`.
- Réserver `assets/previews/` aux captures de contrôle. Ce dossier est ignoré par Godot. Ne jamais le référencer dans le jeu.
- Pour une nouvelle catégorie, créer un sous-dossier explicite dans `assets/`. Conserver les originaux et ne jamais écraser un fichier homonyme.
- Lors d’un déplacement, conserver les UID et les réglages d’import, mettre à jour les chemins dans les scènes, scripts et ressources, puis réimporter dans Godot et vérifier le chargement. Les fichiers de cache de `.godot/` sont gérés par le moteur.
