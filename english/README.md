# Last Station EN

Double-cliquer sur « Last Station EN.cmd » sous Windows ou ouvrir game/project.godot dans Godot 4.7.1. Si Godot a été déplacé, définir la variable GODOT avec le chemin complet de son exécutable. Le projet français reste à la racine.

Les sauvegardes, succès, réglages et scores anglais utilisent le dossier Godot « Last Station EN ». Les identifiants de campagne et de région sont propres à cette édition. Ne pas copier manuellement les sauvegardes françaises dans ce dossier.

Pour intégrer de futures modifications, compléter translations.json avec les nouveaux textes puis lancer python english/build.py depuis la racine. Le script reconstruit les fichiers anglais depuis les sources françaises et synchronise les assets. Les fichiers de game sont générés. Effectuer les changements durables dans le dictionnaire ou le générateur. Réimporter ensuite game/project.godot.
