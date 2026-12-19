---
name: godot-efficient-development
description: Développement autonome et efficace de jeux Godot 4 avec GDScript.
---

# Godot Efficient Development

## Priorités

- Livrer des fonctionnalités réellement jouables.
- Privilégier la simplicité, la fiabilité et la maintenabilité.
- Respecter strictement le périmètre demandé.
- Prendre les décisions techniques sans solliciter inutilement l'utilisateur.

## Gestion du contexte

- Lire uniquement les fichiers nécessaires à la tâche.
- Ne pas relire un fichier déjà analysé, sauf modification ou information manquante.
- Éviter les audits globaux et les listings récursifs inutiles.
- Réutiliser les conclusions des analyses précédentes.
- Après une compaction du contexte, reprendre le travail sans recommencer l'analyse.

## Implémentation

- Passer rapidement de l'analyse à l'écriture du code.
- Implémenter les fonctionnalités progressivement.
- Préférer les solutions simples aux abstractions prématurées.
- Utiliser les fonctionnalités natives de Godot 4.
- Réutiliser les systèmes existants lorsqu'ils sont disponibles.
- Ne pas ajouter de dépendances externes sans nécessité.

## Terminal

- Adapter les commandes au shell réellement utilisé.
- Sous PowerShell 5.1, utiliser ; plutôt que &&.
- Ne pas lancer de processus interactifs ou persistants.
- Ne pas répéter une commande dont le résultat est déjà disponible.
- Après deux échecs, changer de méthode ou poursuivre sans la commande.

## Validation

- Effectuer uniquement les tests pertinents.
- Privilégier les tests Godot en mode headless.
- Utiliser des commandes garantissant la terminaison du processus.
- Si Godot est introuvable, signaler la limitation sans rechercher récursivement sur les disques.
- Ne jamais prétendre qu'un test a réussi sans résultat vérifiable.

## Finalisation

- Arrêter les recherches dès que les informations nécessaires sont réunies.
- Terminer l'implémentation avant de rédiger le compte rendu.
- Fournir un résumé concis des fonctionnalités réalisées, des tests et des éventuelles limitations.
