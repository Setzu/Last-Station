# Last Station — prototype étendu

Ouvrir project.godot dans Godot 4.7. Le projet original a été conservé dans son archive séparée.

Ajouts : progression des stations, fréquence croissante des drones, trajets plus longs, achat de wagons production/stockage à partir de la station 3 puis toutes les 3 stations, maximum 10 wagons, réparations locomotive, améliorations des tourelles de wagons, correction de la collision de sélection, rafraîchissement différé des barres de vie et flash de dégâts. Les sauvegardes antérieures reprennent à la station 1 si aucun numéro n'est enregistré.

Non testé dans Godot : moteur absent de l'environnement. Les graphismes, les biomes, la météo, les autres types de wagons et d'armes, la campagne et l'équilibrage final restent à réaliser.

Tests manuels : nouvelle partie, premier trajet, dégâts et barres, réparation locomotive, vente, achat et amélioration de tourelle, arrivée station 3, achat de wagon, sauvegarde et reprise, pause et game over. Faire une copie de user://savegame.json avant les tests.

## Version station
Panneau latéral opaque et défilant, trois bâtiments interactifs visibles en station (atelier, garage, comptoir), améliorations de la mitrailleuse de locomotive via le garage ou le clic sur la locomotive. Les statistiques de cette tourelle sont enregistrées dans la sauvegarde. Validation en moteur non effectuée.

## V3
- Station physique de 780 px en arrière-plan, approche sur les 8 dernières secondes, départ à la vitesse des rails. Services actifs uniquement à l'arrêt.
- Drones : barre de vie horizontale, +5 PV par station, +1 dégât toutes les 3 stations, intervalle d'apparition décroissant jusqu'à 2,5 s.
- Aucun test moteur effectué : vérifier dans Godot.

V4 : rendu procédural du train, roues animées, fumée et bouton initial. Non testé dans Godot.

V7 : roues alignées sur y=385, vagues de drones des deux côtés, progression renforcée. Équilibrage à tester en jeu.

V8 : trois décors procéduraux (Texas, Japon, Sibérie), parallaxe, transition de 12 secondes, toits régionaux. Routes sauvegardées inchangées.


## V33 — Ressenti des combats

- Effets de tirs propres aux six armes : flashs, recul visuel, douilles, traînées, missile fumant, rayon laser et arcs Tesla entre les cibles réellement touchées.
- Impacts sur le convoi, explosions avec étincelles, débris et fumée, explosion plus importante des boss. Les ennemis clignotent lorsqu'ils sont touchés.
- Fumée dynamique sous 50 % de PV, flammes sous 25 % de PV pour la locomotive et les wagons.
- Éclairage local temporaire des tirs, explosions et impacts, intégré au shader nocturne de la V32. Secousses visuelles légères, désactivables dans le menu Échap ; préférence persistante séparée de la sauvegarde.
- Sons facultatifs à placer dans assets/audio : impact.wav et enemy_explosion.wav. Les anciens fichiers restent compatibles. Aucun son ajouté à l'archive.
- Aucun changement des statistiques des armes, de la difficulté ou du format des sauvegardes. Effets bornés en nombre de particules et de lumières.
- Validation Godot 4.8 headless : démarrage, tirs et dégâts des six armes, dégâts de zone, mort d'un boss, impacts, fumée et réglage des secousses. Rendu graphique réel à vérifier sur la machine du joueur.
