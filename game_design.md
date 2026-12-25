# Last Station — Document de Game Design

> Version de référence : **`v1.0`**  
> Moteur : **Godot 4.7.1** (`gl_compatibility`, résolution de référence `1280×720`, fenêtre par défaut `1600×900`)  
> Plateformes cibles : **PC** (souris / clavier) et **Android** (tactile / responsive)  
> Signature d'équilibrage standard (`core/balance.gd`) : `1669046627`

---

## 1. Concept & piliers de gameplay

**Last Station** est un jeu de gestion et de défense ferroviaire en vue latérale. Le joueur commande un convoi blindé traversant sept biomes hostiles, pris d'assaut par des drones et des boss mécaniques.

Piliers du jeu :
- **Rythme alterné Station / Trajet** : phase stratégique à l'arrêt (commerce, construction, améliorations, choix d'itinéraire et de pouvoirs) suivie d'une phase d'action temps réel (défense, production, gestion des pouvoirs et de la vitesse `×1 / ×2 / ×4`).
- **Lisibilité permanente du train** : les interfaces de gestion des wagons et des pouvoirs s'ouvrent dans des panneaux contextuels horizontaux sous les rails, sans jamais masquer le convoi ni la station.
- **Équilibre économique sans softlock** : les ressources accumulées sont toujours conservées même en cas de destruction des wagons de stockage, et la locomotive assure un minimum vital de production et de capacité.
- **Haute rejouabilité** : réseau ferroviaire embranché, 2 modes de jeu distincts, 12 handicaps cumulables en Survie, paliers de maîtrise infinis, classement unifié local et 57 succès.

---

## 2. Boucle de jeu principale

1. **En station (zone sûre)** :
   - Les tourelles cessent de tirer, les drones ennemis sont nettoyés, la production est suspendue et les effets/recharges de pouvoirs sont réinitialisés.
   - Trois services intégrés aux bâtiments de la gare : **Atelier** (achat de wagons), **Garage** (réparations, améliorations structurelles et d'armement), **Comptoir** (vente des ressources accumulées).
   - Gestion des **pouvoirs actifs** directement depuis les 4 emplacements circulaires du HUD inférieur (plus le bouton engrenage de gestion générale).
   - Consultation facultative de l'**Itinéraire** pour planifier la destination suivante ou laisser le hasard décider.
   - Clic sur **Repartir** : confirmation éventuelle si des ressources non vendues l'exigent, tirage unique si aucune destination n'est sélectionnée, puis départ immédiat.
2. **En trajet (action temps réel)** :
   - Défilement du décor en parallaxe et avancement du cycle jour/nuit.
   - Production continue de ressources (suspendue si le stock atteint ou dépasse la capacité maximale **ou lorsque le train est immobilisé par une panne**).
   - Apparition périodique de vagues de drones (y compris lorsqu'un boss est présent, sauf événement `peace`).
   - Sur les trajets de boss, arrivée du boss avant l'entrée en gare ; le train ralentit et reste en approche (`STATION_APPROACH`) tant que le boss n'est pas vaincu.
   - Déclenchement des pouvoirs actifs équipés, **ciblage prioritaire manuel** d'un ennemi au clic/toucher, gestion de la vitesse de simulation (`×1`, `×2`, `×4`) et consultation/réglage du convoi via le panneau contextuel.
3. **Fin de trajet / Fin de partie** :
   - Arrivée en station : bilan de trajet, sauvegarde automatique, déblocage éventuel de succès et réinitialisation de la sélection de destination en mode aléatoire.
   - **Défaite** : si les PV de la locomotive tombent à `0` (la sauvegarde en cours est supprimée).
   - **Victoire (Campagne)** : destruction de **La Citadelle** et arrivée à la gare finale.

---

## 3. Modes de jeu

### 3.1 Campagne
- Objectif : traverser le réseau ferroviaire embranché jusqu'à la gare finale et vaincre **La Citadelle** (`leg.final and boss_defeated` — aucune condition de victoire ne dépend d'un numéro de trajet fixe).
- Structure du réseau (`game/rail_network.gd`) : **8 secteurs** fermés chacun par un **boss obligatoire** (`CAMPAIGN_BOSSES := 8`), structurés en **carrefours → lignes complètes → boss**.
  - À chaque carrefour (départ + après chaque boss vaincu), **2 ou 3 lignes ferroviaires indépendantes** (`3` max) sont proposées, chacune composée de **`3` à `5` trajets** consécutifs convergeant tous vers le **boss** en bout de secteur.
  - Les lignes portent un nom et un profil d'archétype distincts (*Voie Express / Ligne de Front* courte à 3 trajets, *Route Marchande / Axe Industriel* équilibrée à 4 trajets, *Grand Détour / Voie des Ateliers* longue à 5 trajets), garantissant `0 / 1 000` parcours entièrement *Prudent*.
  - Longueur totale d'une Campagne : entre **`32`** (`8 × 4`) et **`48`** (`8 × 6`) trajets (~40 en moyenne), sans micro-choix répétitif entre les gares d'une même ligne.
- **Référentiel de progression dédié (`game/campaign_progress.gd`)** : dissocie entièrement la puissance ennemie, la durée, la rampe *Difficile*, les récompenses de boss et les déblocages du simple nombre réel de trajets :
  - Chaque nœud reçoit une **profondeur canonique monotone (`0..40`)** calculée selon son secteur et sa position locale.
  - Tous les boss d'un même secteur ont exactement la même profondeur (`5, 10, 15, 20, 25, 30, 35, 40`), garantissant une variance de puissance nulle (`0`) entre branches courtes et longues.
  - Les déblocages (wagons, armes, pouvoirs) utilisent `CampaignProgress.unlock_rank()` (`1 + depth`) et affichent des seuils par **secteur** en Campagne (aucun faux numéro de trajet exposé).
  - Le numéro réel de trajet (`station_number`) est conservé exclusivement pour l'affichage informatif, l'historique, les bilans et les succès de trajets réels.
- **3 niveaux de difficulté** :

| Niveau | Capital de départ | PV ennemis | Dégâts ennemis | Fréquence d'apparition | Sévérité météo |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Facile** | `1 200 $` | `×0,85` | `×0,80` | `×0,90` | `×0,85` |
| **Normal** | `600 $` | `×1,00` | `×1,00` | `×1,00` | `×1,00` |
| **Difficile** | `400 $` | `×1,00 → ×1,10`* | `×1,00 → ×1,10`* | `×1,00 → ×1,05`* | `×1,00 → ×1,10`* |

*\*En Difficile, la montée en puissance s'appuie sur la profondeur de progression `5 → 20` (`HARD_RAMP_START` / `HARD_RAMP_END`) en Campagne.*

### 3.2 Survie (`survival-v4`)
- Mode **sans fin** doté d'une **difficulté dédiée unique** (distincte des difficultés Campagne *Facile / Normal / Difficile*), conçue pour garantir l'équité compétitive et rendre le défi extrême à 12 handicaps jouable sans être mathématiquement impossible.
- **Courbe dédiée Survie (`core/balance.gd`)** :
  - Capital de départ : `600 $` ; base ennemis dédiée (`SURVIVAL_BASE_HP := 0,92`, `SURVIVAL_BASE_DMG := 0,88`, `SURVIVAL_BASE_SPACING := 1,18`), tailles de vagues lissées (`survival_wave` : `1` aux trajets 1–3, `2` aux trajets 4–8, `3` aux trajets 9–13, etc.), introduction progressive des blindés (`16 %` T4 → `26 %` T5 → `32 %` T6–7 → `42 %` T8+) et lourds (`12 %` T7 → `18 %` T8+), puis montée infinie (`+3,2 % / trajet` après le trajet 14).
  - Économie dédiée : prix de base d'un nouveau wagon `1 400 $` (contre `2 500 $` en Campagne) et prime de boss `900 $ + 200 $ × trajet`. Le **wagon de réparation** répare exclusivement les wagons vivants endommagés (jamais la locomotive ni un wagon détruit).
- Avant le lancement uniquement, le joueur peut activer librement **12 handicaps facultatifs et cumulables** (verrouillés dès le départ de la partie) :

| Handicap | Effet principal | Bonus de score |
| :--- | :--- | :---: |
| **Ennemis renforcés** | `+35 %` PV max pour les drones (`+20 %` pour les boss) | `+20 %` |
| **Ennemis agressifs** | `+20 %` dégâts pour tous les ennemis et boss | `+20 %` |
| **Inhibiteur** | Désactive entièrement les pouvoirs actifs (achat, équipement, usage) | `+25 %` |
| **Inflation** | `+20 %` sur les prix d'achats, améliorations et réparations | `+20 %` |
| **Récession** | `−20 %` sur les revenus de vente des ressources | `+25 %` |
| **Production limitée** | `−20 %` sur la production de ressources (locomotive incluse) | `+25 %` |
| **Sans protection** | Désactive le blindage (locomotive et wagons) | `+40 %` |
| **Convoi réduit** | Plafond de `6` wagons au lieu de `8` | `+35 %` |
| **Sans assistance** | Désactive les réparations en station (les upgrades de PV ne soignent pas) | `+50 %` |
| **Au gré des rails** | Désactive la sélection manuelle des destinations (tirage aléatoire) | `+15 %` |
| **Climat hostile** | `+65 %` sur la fréquence des conditions climatiques défavorables | `+20 %` |
| **Menace permanente** | `+20 %` sur la fréquence d'apparition des ennemis en trajet | `+30 %` |

### 3.3 Score enrichi (`score-v2`) & classement unifié (`game/survival_score_config.gd`, `core/score_service.gd`, `ui/leaderboard_dialog.gd`)
- **Formule de score** (bonus additifs + synergie progressive haute difficulté) :
  - `Points trajets = trajets terminés × 1 000`
  - `Points ennemis = somme des points par archétype éliminé en combat` (`Drone standard : 10`, `Drone rapide : 15`, `Drone kamikaze : 20`, `Drone blindé : 25`, `Drone rase-sol : 25`, `Drone lourd : 30`, `Drone soigneur : 35`, `Drone protecteur : 40`)
  - `Points boss = boss vaincus × 5 000` (équivalent à 5 trajets terminés par boss, valorisant la prise de risque des lignes courtes)
  - `Score brut = Points trajets + Points ennemis + Points boss`
  - `Bonus de synergie = +10 % par handicap au-delà de 6` (+`15 %` supplémentaires à `12/12`, soit `+75 %` max)
  - `Multiplicateur = 1 + somme des bonus des handicaps actifs + bonus de synergie` (de `×1,00` à **`×5,00`** à `12/12`)
  - `Score final = arrondi(Score brut × Multiplicateur)`
- **Protection anti-abus** : chaque ennemi n'est comptabilisé qu'une seule fois ; un boss n'accorde jamais de points d'ennemi classique en plus ; les suppressions de scène, sorties d'écran, autodestructions kamikazes et ennemis restants à l'arrivée en gare ne rapportent rien ; les renforts invoqués par les boss (*La Ruche*, *La Citadelle*) et les vagues apparues pendant le gel du chronomètre sur un boss sont exemptés (`score_exempt`) ; le score est indépendant de la vitesse (`×1 / ×2 / ×4`), conservé lors d'une défaite en cours de trajet et persisté en sauvegarde sans double comptage.
- **Retour joueur & fin de partie** : score actualisé en temps réel dans le HUD, notification flottante dorée à la mort d'un boss (aucun spam sur les drones classiques), et récapitulatif complet sur l'écran de fin de partie (trajets, ennemis, boss, points par catégorie, score brut, multiplicateur et score final).
- **Classement local unifié et versionné** :
  - Enregistré dans `user://survival_boards_v3.json` (`score_version: "score-v2"`), sans jamais mélanger ni effacer les anciens records `user://survival_boards_v2.json` (consultables séparément via le bouton **Archives v1** s'ils existent).
  - Trié par **score final décroissant**, départagé en cas d'égalité stricte par : **1. boss vaincus**, **2. ennemis vaincus**, **3. trajets terminés** (puis multiplicateur et date).
  - La pastille de **multiplicateur** identifie immédiatement la présence ou non de handicaps ; cliquer sur une ligne déplie le détail complet (décomposition des points, durée, seed, cause de défaite et cartes des handicaps actifs).
  - Architecture prête pour une future synchronisation distante (`_queue_remote_sync`), sans joueurs simulés.

---

## 4. Convoi : locomotive et wagons

Un nouveau convoi démarre avec la **locomotive**, **1 wagon de production** et **1 wagon de stockage**.  
Capacité maximale du convoi : **`8` wagons** (`6` avec le handicap *Convoi réduit*).  
Déblocage d'un emplacement de wagon supplémentaire : station `3 + (nb_wagons - 2) × 3` (stations 3, 6, 9, 12, 15, 18).  
Prix d'achat du wagon suivant : `ceil(2 500 × 1,4^(nb_wagons - 2))` en Campagne, et `ceil(1 400 × 1,4^(nb_wagons - 2))` en Survie (modulé par le type de station et les handicaps).

### 4.1 Locomotive
- **PV initiaux** : `100 PV` (`SaveGame.LOCOMOTIVE_MAX_HP`), améliorables par paliers de `+25 PV` (standard).
- **Blindage** : niveau 1 (`0 %`) à niveau 6 (`50 %` max).
- **Capacités natives permanentes** (non améliorables, actives en Campagne et Survie tant que la locomotive est en vie) :
  - Stockage natif : **`50` ressources**.
  - Production native : **`0,5` ressource/s** en trajet (soumise à *Production limitée*).
- **Armement** : tourelle de locomotive améliorable, réorganisable avec les autres rôles.
- Sa destruction provoque immédiatement la fin de partie.

### 4.2 Les 6 types de wagons (`entities/wagon.gd`)

| Type | PV initiaux | Blindage initial | Tourelles | Rôle principal (standard Campagne) | Coût upgrade rôle initial |
| :--- | :---: | :---: | :---: | :--- | :---: |
| **Production** | `100` | Niv. 1 (`0 %`) | `1` | `1,00 res/s` → `7,25 res/s` (rendements décroissants) | `150 $` |
| **Stockage** | `100` | Niv. 1 (`0 %`) | `1` | `100` → `500` places (rendements décroissants) | `150 $` |
| **Défense** | `200` | Niv. 3 (`20 %`) | `2` (`T1`, `T2`) | **Blindage intégré** : `+4` pts par upgrade (`10` niveaux max → `60 %`, remplace le blindage générique) | `150 $` |
| **Réparation** | `100` | Niv. 1 (`0 %`) | `1` | Répare `1` wagon vivant endommagé à la fois après `3 s` sans impact (`1` à `5 PV/s` ; ne répare jamais la locomotive ni un wagon détruit) | `150 $` |
| **Énergie** | `100` | Niv. 1 (`0 %`) | `1` | `+10 %` cadence des tourelles adjacentes (`+5 pts` par upgrade) | `150 $` |
| **Raffinage** | `100` | Niv. 1 (`0 %`) | `1` | `+0,50` → `+3,60 $/res` (cumul dégressif `[100 %, 55 %, 30 %]`) | `300 $` |

- Un wagon à `0 PV` est **détruit** : ses fonctions (production, stockage, tourelles, aura) sont suspendues jusqu'à sa **réparation complète en station** (aucune réparation partielle autorisée sur un wagon détruit ; le wagon de réparation en trajet ne peut pas non plus le réparer).
- **Réorganisation du convoi** : depuis le panneau contextuel, les boutons `◄ Queue` et `Loco ►` déplacent le wagon vers l'arrière ou l'avant du convoi (crucial pour positionner le wagon *Énergie* à côté des tourelles).
- **Coût de réparation** : `2 $` par PV manquant (`Wagon.REPAIR_COST_PER_HP`).

---

## 5. Économie, stockage & protection anti-softlock

- **Prix de base de vente** : `5 $ / ressource` (`Rules.BASE_SALE`), majoré par les wagons de *Raffinage*, le type de station et le multiplicateur du trajet (et réduit par *Récession*).
- **Conservation intégrale des ressources** : la quantité de ressources possédées est découplée de la capacité maximale. Détruire un wagon de stockage retire sa capacité mais **ne détruit jamais les ressources déjà collectées**.
- **Gestion du dépassement (`ressources ≥ capacité max`)** :
  - L'accumulation de nouvelles ressources est suspendue (sans file d'attente rétroactive).
  - La jauge du HUD reste bornée à `100 %` et passe en teinte orangée/cuivrée avec une tooltip explicative.
  - La production reprend automatiquement dès que la capacité redevient suffisante (vente, réparation, achat ou amélioration de stockage).
- **Vente toujours disponible en station**, même si tous les wagons économiques sont détruits.
- **Estimations dans le menu Itinéraire** : calculent la production réellement stockable en intégrant la locomotive native, les wagons fonctionnels, les ressources déjà possédées, les modificateurs de trajet, **la durée active hors arrêt de panne (`duration / Rules.BREAKDOWN`)** et les handicaps.
- **Raffinage cumulé** : les wagons de raffinage fonctionnels sont triés du plus puissant au plus faible puis pondérés par **`[100 %, 55 %, 30 %]`** (`UpgradeConfig.REFINING_STACK_WEIGHTS`), avant application des multiplicateurs de gare commerciale et de risque.

---

## 6. Armement & balistique (`entities/turret_stats.gd`, `entities/projectile.gd`)

Les 6 tourelles installables sur les emplacements de wagons (et améliorables indépendamment en **dégâts**, **cadence** et **portée**) :

| Arme | Prix | Station min. | Dégâts base | Intervalle base | Portée base | Effets spéciaux |
| :--- | :---: | :---: | :---: | :---: | :---: | :--- |
| **Mitrailleuse** | `500 $` | `1` | `10` | `0,90 s` | `300 px` | `−20 %` dégâts contre drones blindés (`type 1`) |
| **Canon lourd** | `1 400 $` | `5` | `48` | `2,20 s` | `380 px` | **`+50 %` dégâts contre les boss** |
| **Missiles** | `2 200 $` | `10` | `34` | `2,00 s` | `420 px` | Dégâts de zone (`95 px`, `60 %` des dégâts, jusqu'à 20 cibles) |
| **Laser** | `2 800 $` | `15` | `16` | `0,80 s` | `350 px` | Projectile ultra-rapide (`1 400 px/s`), **perce-blindage (`×1,5` vs drones blindés `type 1`, ignore l'aura protectrice `type 6`)** |
| **Tesla** | `3 500 $` | `20` | `18` | `1,40 s` | `220 px` | Arcs électriques chaînés (`150 px`, `60 %` dégâts, 3 cibles secondaires) |
| **Antiaérien** | `1 800 $` | `8` | `8` | `0,45 s` | `400 px` | **`×2,0` contre drones rapides/kamikazes (`types 3, 5`)**, `×0,55` contre boss |

Améliorations par arme :
- **Dégâts** : base `150 $`, `+5` par niveau standard.
- **Cadence** : **5 niveaux maximum** sur toutes les armes (Campagne et Survie), base `480 $`, croissance `×1,96` (`480 → 941 → 1 845 → 3 617 → 7 090 $`, soit **`13 973 $`** au total — équivalent aux anciens 10 niveaux), `+0,50` par niveau (`+0,25` sur l'Antiaérien pour atteindre exactement **`0,20 s`** / `5,0 tirs/s` au niveau `5/5`).
- **Portée** : base `100 $`, `+50 px` par niveau standard.

### 6.1 Ciblage prioritaire (`game/main.gd`, `entities/turret.gd`, `ui/target_reticle.gd`)
Commande fondamentale disponible dès le départ dans tous les modes, toutes les difficultés et même avec le handicap *Inhibiteur* (aucun coût, aucune recharge, aucun bonus de statistique) :
- **Verrouillage / bascule** : cliquer ou toucher un ennemi ciblable le désigne comme cible prioritaire unique pour toutes les tourelles capables de l'atteindre ; cliquer un autre ennemi transfère immédiatement la priorité ; recliquer sur la cible active annule le verrouillage.
- **Comportement des tourelles** : chaque tourelle à portée et compatible privilégie immédiatement la cible prioritaire sans réinitialiser sa cadence ni rediriger les projectiles déjà tirés ; les autres tourelles (ou lorsque la cible sort temporairement de portée) continuent d'attaquer automatiquement selon leur logique habituelle, puis reprennent la cible prioritaire dès son retour à portée.
- **Retour visuel & sonore** : réticule rouge creux adaptatif (animé au verrouillage puis en continu, indépendant de `Engine.time_scale`, lisible de nuit et par mauvais temps sans masquer les barres de vie ni les projectiles) accompagné d'un effet sonore court (`target_lock.wav`).
- **Priorité d'ergonomie** : les éléments d'interface, le ciblage des pouvoirs actifs et les convois de passage restent prioritaires sur le ciblage d'ennemi ; réinitialisation automatique à la mort/disparition de la cible, en fin de trajet, en nouvelle partie et au chargement d'une sauvegarde.

---

## 7. Progression des améliorations (`game/upgrade_config.gd`)

Chaque wagon et la locomotive disposent de **compteurs indépendants** pour chaque caractéristique, affichés sous forme de **cases colorées (pips)** directement dans les boutons du panneau contextuel.

### 7.1 Plafonds en mode Campagne
| Caractéristique | Nombre max d'achats | Note |
| :--- | :---: | :--- |
| Fonction principale d'un wagon | `10` | Niveau général max `11` |
| PV maximum d'un wagon | `10` | `+25 PV` par achat |
| Blindage d'un wagon standard | `5` | Plafond absolu **`50 %`** |
| Blindage intégré d'un wagon de défense | `10` | Démarre à `20 %`, `+4 %` par achat, plafond absolu **`60 %`** |
| PV maximum de la locomotive | `15` | `+25 PV` par achat |
| Blindage de la locomotive | `5` | Plafond absolu **`50 %`** |
| Tourelle — dégâts / portée | `10` chacun | Paliers de maîtrise infinis en Survie |
| Tourelle — cadence | `5` | Plafond absolu **`5`** niveaux (Campagne et Survie), `480 $` × `1,96^n` (`13 973 $` total) |

### 7.2 Courbes à rendements décroissants (Campagne) & paliers de maîtrise (Survie)
**Campagne (`u = 1..10`)** :
- **Production (`PROD_CAMPAIGN_STEPS`)** : `+1,0` (`u=1..2`), `+0,75` (`u=3..5`), `+0,50` (`u=6..8`), `+0,25` (`u=9..10`) → **`7,25 res/s` max** sur 1 wagon.
- **Stockage (`STORAGE_CAMPAIGN_STEPS`)** : `+50` (`u=1..3`), `+40` (`u=4..7`), `+30` (`u=8..10`) → **`500` places max** sur 1 wagon.
- **Raffinage (`REFINING_CAMPAIGN_STEPS`)** : base `+0,50 $/res`, puis `+0,50` (`u=1..2`), `+0,35` (`u=3..5`), `+0,25` (`u=6..8`), `+0,15` (`u=9..10`) → **`+3,60 $/res` max** sur 1 wagon (aucun palier mort).

**Survie (`u > 10`)** : au-delà du palier **Standard** (doré), les caractéristiques continues passent automatiquement aux paliers **Maîtrise I** (bleu), **Maîtrise II** (violet), **Maîtrise III** (cuivre/rouge), **Maîtrise IV+** (émeraude, cyan, or rose), avec rendements décroissants et croissance de coût adoucie :

| Caractéristique | Standard (Campagne) | Maîtrise I | Maîtrise II | Maîtrise III+ |
| :--- | :---: | :---: | :---: | :---: |
| Multiplicateur de coût | `×1,40` | `×1,25` | `×1,18` | `×1,12` |
| Production (`/s`) | `1,00 → 7,25` (dégressif) | `+0,45` | `+0,35` | `+0,25` |
| Stockage | `100 → 500` (dégressif) | `+30` | `+25` | `+20` |
| PV max | `+25` | `+20` | `+15` | `+12` |
| Dégâts tourelle | `+5` | `+4` | `+3` | `+2` |
| Cadence tourelle | `+0,50` (`+0,25` Antiaérien) — **5 niv. max** | *(plafond absolu)* | *(plafond absolu)* | *(plafond absolu)* |
| Portée tourelle | `+50 px` | `+30 px` | `+20 px` | `+15 px` |
| Réparation (`/s`) | `+0,4` | `+0,28` | `+0,20` | `+0,14` |
| Énergie (`%`) | `+10` (base) / `+5` | `+3,5` | `+2,5` | `+1,5` |
| Raffinage (`$/res`) | `+0,50 → +3,60` (dégressif) | `+0,15` | `+0,10` | `+0,08` |

- **Plafond absolu du blindage** : même en Survie, le blindage reste limité à `50 %` (wagons standards / locomotive) et `60 %` (wagon de défense).
- **Cumul multiplicatif** : les réductions permanentes et temporaires (ex. *Fortification*) se multiplient (`(1 - permanent) × (1 - temporaire)`), évitant toute invulnérabilité à `100 %`.
- **Plafond anti-dépassement des coûts** : `50 000 000 $`.

---

## 8. Système de pouvoirs actifs (`game/active_power.gd`, `game/power_manager.gd`)

- Le joueur débute avec **Surcharge** débloquée et équipée. Les autres pouvoirs s'achètent définitivement en station contre des pièces.
- **4 emplacements équipés maximum**, modifiables uniquement en station directement depuis les icônes circulaires du HUD inférieur (`+` sur les emplacements vides + bouton engrenage de gestion générale) via un panneau contextuel sous les rails.
- **Temps de simulation** : durées et recharges suivent exactement la vitesse du jeu (`×1`, `×2`, `×4`) et se figent en pause ou en station.
- **Ciblage** : pour les pouvoirs ciblés, les cibles valides sont mises en surbrillance ; clic sur l'icône, `Échap` ou bouton d'annulation quittent le ciblage sans consommer la recharge.
- **Tooltips** : accessibles au survol sur PC et par appui prolongé sur mobile (sans déclencher le pouvoir).
- **5 états visuels** : Disponible, Sélectionné (bordure dorée pulsante), Actif (contour animé + jauge de durée), En recharge (voile radial sombre + décompte), Verrouillé (désaturé + cadenas).

| Pouvoir | Ciblage | Effet | Durée | Recharge | Prix | Station min. |
| :--- | :---: | :--- | :---: | :---: | :---: | :---: |
| **Surcharge** | Global | Cadence de tir `×1,75` sur tout le convoi offensif | `8 s` | `32 s` | Départ | `1` |
| **Fortification** | Ciblé | Dégâts subis `−75 %` sur la cible (cumul multiplicatif) | `10 s` | `45 s` | `900 $` | `1` |
| **Production intensive** | Global | Production `+50 %` sur tous les wagons de production | `15 s` | `60 s` | `1 200 $` | `2` |
| **Réparation d'urgence** | Ciblé | Restaure immédiatement `+25 %` des PV max (cible vivante endommagée) | Instantané | `60 s` | `1 600 $` | `4` |
| **Suractivation** | Ciblé | Double la fonction principale de la cible (production, tir, réparation ou énergie) | `12 s` | `40 s` | `2 100 $` | `6` |
| **Impulsion électromagnétique** | Global | Immobilise les ennemis présents et suspend leurs attaques (sans dégâts) | `3 s` | `50 s` | `2 600 $` | `8` |

---

## 9. Réseau ferroviaire, biomes, météo & aléas

### 9.1 Planification par lignes & départ anti-oubli (`ui/route_map.gd`, `game/main.gd`)
- **Carrefours d'aiguillage** (départ et après chaque boss vaincu, en Campagne comme en Survie) : le joueur clique sur une gare, une pastille de ligne ou directement sur le rail reliant les destinations pour inspecter et sélectionner l'une des **2 ou 3 lignes** (`3` à `5` trajets chacune). La zone inférieure affiche uniquement le détail complet de la ligne sélectionnée (ou un encart **« Itinéraire aléatoire »** si aucune ligne n'est sélectionnée).
- **Système anti-oubli & départ unique** : seul le bouton principal de départ en gare fait démarrer la locomotive (jamais la carte d'itinéraire ni le bouton *« Ligne aléatoire »*). À un carrefour, tant qu'aucune ligne ni le mode *Ligne aléatoire* n'est validé, le bouton de départ affiche **« Choisir une ligne »** et ouvre directement l'aiguillage (sauf sous le handicap *Au gré des rails*, qui tire automatiquement une ligne au hasard). Sélectionner *« Ligne aléatoire »* préserve l'éligibilité au succès *Au gré des rails* en Campagne.
- **Navigation fluide en cours de ligne** : une fois engagé sur une ligne, les étapes s'enchaînent directement au clic sur **Repartir** sans redemander de choix à chaque gare ; le bandeau indique `<Nom de la ligne> (<étape>/<total>) · <Pays>`, puis bascule sur **« Affronter le boss »** à la dernière gare avant le boss. Le bouton **Itinéraire** reste consultable à tout moment pour visualiser les étapes restantes de la ligne.

### 9.2 Les 7 biomes & pays
| Clé interne | Pays affiché | Climat dominant |
| :--- | :--- | :--- |
| `Vallée centrale` | États-Unis | Tempête de sable (`sandstorm`) |
| `Col du Nord` | Canada | Blizzard (`snowstorm`) |
| `Plaine du Sud` | Japon | Pluie (`rain`) |
| `Forêt tropicale` | Brésil | Orage (`thunderstorm`) |
| `Côte maritime` | Portugal | Pluie (`rain`) |
| `Terres volcaniques` | Islande | Blizzard (`snowstorm`) |
| `Zone industrielle` | Allemagne | Orage (`thunderstorm`) |

### 9.3 Types de gares & modificateurs
- **Standard** : aucun modificateur particulier.
- **Commerciale** : prix de vente `×1,20`.
- **Industrielle** : achat de wagons `×0,80`.
- **Militaire** : défense / armement `×0,80`.
- **Maintenance** : réparations `×0,50`.
- **Isolée** : coûts globaux `×1,25`, production `×1,18`.

### 9.4 Risques, météo & événements aléatoires
- **3 niveaux de risque** :
  - *Prudent* : menace `×0,88`, production `×0,84`, vente `×0,90`, probabilité d'aléa `10 %`.
  - *Régulier* : menace `×1,00`, production `×1,00`, vente `×1,00`, probabilité d'aléa `29 %`.
  - *Périlleux* : menace `×1,32`, production `×1,23`, vente `×1,16`, probabilité d'aléa `54 %`.
- **Durées des trajets** : `60 s` (trajets 1–10), `90 s` (11–20), `120 s` (21–30), `150 s` (31–39), `180 s` (trajet final 40).
- **Météos** : `rain` (pluie, perte base `15 %`), `snowstorm` (blizzard, durée `×1,25`, perte base `30 %`), `sandstorm` (tempête de sable, perte base `40 %`), `thunderstorm` (orage).
- **8 événements de trajet** (`EVENT_ODDS := 0,45`) : `salvage` (convoi de récupération), `tunnel` (**abrite réellement le convoi des effets météo** — portée des tourelles sous pluie/sable, blindage sous orage, production sous blizzard, particules et ambiance sonore étouffée — tant que chaque élément se trouve sous la voûte), `ambush` (double vague), `breakdown` (panne : durée `×1,2`, **production suspendue pendant tout l'arrêt**, reprise sans rattrapage), `rich`, `peace` (aucun drone), `merchant` (marchand itinérant), `static`.

---

## 10. Ennemis & boss (`core/balance.gd`, `entities/drone.gd`, `game/main.gd`)

### 10.1 Drones & vagues
- PV de base : `42 + min(n - 1, 4) × 6 + max(n - 5, 0) × 5,2` (+`20 %` progressifs entre profondeurs `20` et `40`) — départ plus soutenu, fin de campagne équivalente.
- Dégâts de base : `5 + (n - 1) × 0,5` (+`20 %` progressifs entre profondeurs `25` et `40`).
- Taille de vague : de `1` jusqu'à `6` drones (`+1` aux seuils `24`, `32` et `40`).
- Intervalle d'apparition : de **`9,0 s`** décroissant (`÷ (1 + (n-1) × 0,068)`) jusqu'à **`3,5 s`** minimum (divisé par le facteur de menace et *Menace permanente*).
- **Limite simultanée** : `ENEMY_LIMIT := 36` (cap d'apparition normal à `35`).
- **Maintien des vagues pendant les boss** : les drones continuent d'apparaître avant, pendant et après les combats de boss (sauf événement `peace`).
- **8 archétypes** (`DRONES` spritesheet) : standard (`0`), blindé (`1` — `×1,65` PV, `−20 %` dégâts mitrailleuse), lourd longue portée (`2` — `×1,25` PV, `×1,7` dégâts), puis 5 variantes **élite** débloquées dès le trajet `12` (rapide `3`, kamikaze au contact `5`, etc.).

### 10.2 Boss
- **Multiplicateur de PV global** : `BOSS_HP_MULT := 2.2` (centralisé dans `core/balance.gd`).
- **Formule PV boss** (difficulté *Normal*, menace `1,0`) :
  - `(450 + n × 65) × 2,2 × (2,8 × 1,5 si Citadelle, sinon 1,3 si n ≥ 25)`.
  - Exemples : trajet 6 = **`1 848 PV`**, trajet 12 = **`2 706 PV`**, trajet 24 = **`4 422 PV`**, trajet 30 = **`6 864 PV`**, Citadelle (40) = **`28 182 PV`**.
- **Apparition avancée** :
  - Boss standards : lorsque le temps restant atteint `max(42 s, 65 % de la durée du trajet)` (`18 s` sur un trajet de `60 s`, `31,5 s` sur `90 s`, `42 s` sur `120 s`, `52,5 s` sur `150 s`).
  - La Citadelle (`180 s`) : `FINAL_LEAD := 95 s` restants (apparition à **`85 s`**).
- **Récompense** : `500 $ + 100 $ × palier` en Campagne ; `900 $ + 200 $ × trajet` en Survie (argent uniquement).
- **Rotation des 8 boss** :

| ID | Nom | Spécificité mécanique |
| :---: | :--- | :--- |
| `0` | **Le Colosse** | Blindé lourd à cadence lente (`3,5 s`) |
| `1` | **La Ruche** | Invoque 2 drones (`type 0` et `type 1`) toutes les `9 s` |
| `2` | **Le Foudroyeur** | Attaques électriques spéciales sur le convoi |
| `3` | **Le Dévastateur** | Boss offensif rapide (`2,8 s`) |
| `4` | **Le Titan** | **Phase 2** sous `50 % PV` : cadence accélérée à `1,4 s` |
| `6` | **Le Bastion** | Cycle de `7 s` : **bouclier `−50 %` dégâts** actif pendant `2,5 s` |
| `7` | **Le Traqueur** | Verrouille le wagon le plus endommagé (`2,0 s` de visée), tir de précision `×2,0` |
| `5` | **La Citadelle** *(Final)* | **3 phases** (seuils `70 %` / `35 %`) : *I Hangar* (modules détruisibles + renforts), *II Bobine* (arcs Tesla enrayant les tourelles), *III Noyau* (salves lourdes `×3,0`) |

---

## 11. Interface, UX & contrôles

- **HUD supérieur** : jauge de ressources (`ressources / capacité`, état de dépassement cuivré + tooltip), barre de progression ferroviaire illustrée de trajet (`ui/trip_progress_bar.gd` : sémaphore de départ, voie en laiton riveté, médaillon de boss, pancarte de gare à lanterne et petite locomotive indicatrice avec état de panne), indicateurs météo/aléas, argent (`$`), indicateur score & multiplicateur en Survie.
- **HUD inférieur** :
  - Bouton **Itinéraire**.
  - Barre des **4 pouvoirs circulaires** (en trajet : activation/ciblage/recharges ; en station : `+` et bouton engrenage pour configurer les pouvoirs).
  - Résumé locomotive (PV, blindage, nombre de wagons).
  - **Sélecteur de vitesse ferroviaire** (`ui/speed_selector.gd`) : cadran mécanique à aiguille animée et boutons directs **`×1`**, **`×2`**, **`×4`**.
  - Rappel cliquable de prochaine destination + bouton **Repartir**.
- **Panneaux contextuels non modaux** (wagons/locomotive via `ui/convoy_drawer.gd`, pouvoirs via `ui/power_drawer.gd`) :
  - Positionnés dans la bande sous les rails, fermeture par clic extérieur, clic sur la cible active, bouton `×` ou `Échap`.
  - Animations courtes (`100–180 ms`) indépendantes de `Engine.time_scale`.
  - Un seul panneau contextuel ouvert à la fois.
- **Écran de fin de partie** (`ui/game_over.gd`) : onglets **Bilan** (3 KPI + cartes 2 colonnes), **Tourelles** (tableau dégâts/éliminations), **Itinéraire** (historique avec pastilles `BOSS`), plus actions directes en Survie (*Recommencer*, *Configurer*, *Classement*).
- **Fenêtres et menus** : style unifié via `ui/rail_ui.gd` (fond bleu pétrole, bordures laiton/dorées, boutons tactiles confortables).

---

## 12. Succès (`resources/achievements.json`)

**57 succès** répartis dans le *Carnet du conducteur* (avec notifications en jeu et badges illustrés), dont **1 succès secret** (*Sur le fil* — arriver avec moins de `5 %` des PV de la locomotive) :
- **Trajets** : `1`, `5`, `10`, `25`, `50`, `100` trajets.
- **Combat** : `10`, `100`, `500`, `1 000`, `5 000` éliminations ; trajets sans dégâts (`1`, `5` consécutifs) ; 5 boss nommés.
- **Exploration & météo** : États-Unis, Japon, Canada (`1` et `10` trajets), 4 intempéries + cumul, station `50`, *Difficile* station `20`.
- **Économie & convoi** : production (`100`, `1 000`, `10 000`), ventes (`1 000 $`, `10 000 $`, `1 000 000 $`), wagons (`3`, `6`, `8`), tourelles (`3`, `5`, `10`), 6 types de wagons.
- **Itinéraire** : *Au gré des rails* (terminer une Campagne sans jamais sélectionner manuellement une destination).
- **Survie** : *À l'ancienne* (`Inhibiteur`), *À découvert* (`Sans protection`), *Petit mais costaud* (`Convoi réduit`), *L'enfer sur rails* (`≥ 5` handicaps), *Contre toute attente* (`12` handicaps), *Toujours plus loin* (`50` trajets).
- **Progression** : *À son plein potentiel*, *Forteresse roulante*, *Convoi d'élite*, *Au-delà des limites* (1er palier de maîtrise en Survie), *Perfectionniste*.

---

## 13. Direction artistique, ambiance & audio

- **Style** : illustration picturale gouache / sérigraphie industrielle ferroviaire (bleu pétrole `#0b1d22` / `#10252a`, laiton/or `#c99853` / `#ffbd57`, papier crème `#fff0d1`).
- **Parallaxe multi-couches indépendantes** (`world/biome_art.gd`) : 4 couches par biome (`far_horizon`, `midground`, `foreground`, `terrain`) avec mipmaps, vitesses `SPEEDS := [0.037, 0.105, 0.245, 0.68, 1.0]`.
  - État actuel : **7 biomes complets (`28 / 28` couches indépendantes haute résolution avec mipmaps)** — `texas`, `siberia`, `japan`, `tropical`, `volcanic`, `coast` *(phare asymétrique)* et `industrial`.
- **Atmosphère & effets** : cycle jour/nuit (`world/day_night.gd`), nuages, soleil/lune/étoiles, intempéries (`world/weather_fx.gd`), fumée/flammes dynamiques sous `50 %` / `25 %` PV, flashs de tirs, arcs Tesla, secousses désactivables (`world/combat_fx.gd`), effets visuels distincts des pouvoirs (`world/power_fx.gd`).
- **Audio** (`core/audio_manager.gd`, `core/audio_settings.gd`, `MusicManager`) : musiques dynamiques par région / menu / boss, bruitages de combat, d'activation/recharge de pouvoirs, de changement de vitesse, de cloche de départ et d'achats, avec réglages de volume persistants.

---

## 14. Architecture technique & sauvegardes

### Organisation du projet

Le [guide du dépôt](README.md#architecture) décrit les huit dossiers de sources. Le menu ouvre la scène `game/main.tscn`. Son script coordonne les transitions entre gare, trajet et fin de partie. Les chemins de nœuds restent relatifs aux mêmes scènes.

`game/train_motion.gd` calcule les distances en pixels au départ, au freinage et pendant une panne. `world/day_night.gd` calcule la phase lumineuse à partir du numéro de gare et du temps restant. Le script principal garde la main sur le déclenchement des événements et distribue une même distance aux rails, au décor et au convoi.

Les achats, les vagues et les phases des boss restent dans `game/main.gd`. Leur ordre dépend de la mise à jour des compteurs, de la sauvegarde et des signaux de l’interface. Les tests de campagne et de survie couvrent ces interactions avant toute extraction ultérieure.

### Principaux scripts
- `game/main.gd` : orchestration principale du jeu, simulation des trajets, combats, boss et stations.
- `core/balance.gd` : constantes d'équilibrage, courbes d'ennemis/boss, signature de référence.
- `game/rail_network.gd` / `game/campaign_progress.gd` / `ui/route_map.gd` : génération DAG paramétrable, référentiel de progression de campagne découplé du nombre de trajets et interface d'itinéraire en courbes de Bézier.
- `entities/wagon.gd` / `entities/turret_stats.gd` / `game/upgrade_config.gd` : modèle de données du convoi, armement et paliers de progression.
- `game/active_power.gd` / `game/power_manager.gd` / `ui/power_bar.gd` / `ui/power_drawer.gd` / `world/power_fx.gd` : système modulaire de pouvoirs actifs.
- `game/survival_handicap.gd` / `game/survival_config.gd` / `game/survival_score_config.gd` / `ui/survival_menu.gd` : mode Survie, handicaps et barème centralisé de score (`score-v2`).
- `core/score_service.gd` / `ui/leaderboard_dialog.gd` : scores locaux et classement unifié dépliable.
- `ui/convoy_drawer.gd` / `ui/speed_selector.gd` / `ui/trip_progress_bar.gd` / `ui/game_over.gd` / `ui/rail_ui.gd` / `ui/menu.gd` : interfaces et direction artistique UI.
- `world/biome_art.gd` / `world/day_night.gd` / `world/weather_fx.gd` / `world/combat_fx.gd` / `ui/target_reticle.gd` : rendu environnemental, effets visuels et réticule de ciblage prioritaire.
- `game/ground_ambush_config.gd` / `game/ground_ambush_manager.gd` / `entities/explosive_barrel.gd` / `entities/bandit_ambusher.gd` : menace terrestre interactive (tonneaux explosifs + bandits), configuration centralisée et synchronisation sur les deux plans de parallaxe.
- `core/save_game.gd` / `core/achievements.gd` : persistance et succès.

### Organisation des médias (`assets/`)
- `assets/audio/` : musiques et bruitages.
- `assets/biomes/` : couches de parallaxe haute résolution par biome et planches de référence.
- `assets/environment/` : gares et voies.
- `assets/sprites/` : locomotive, wagons, drones, boss, tourelles, tonneaux explosifs (`explosive_barrels.png`) et bandit (`bandit_ambusher.png`).
- `assets/vfx/` : effets visuels de surcharge (`overload_corona.png`, `overload_surge_ring.png`) et d'explosion terrestre (`barrel_explosion.png`).
- `assets/ui/` : icônes d'interface, pouvoirs, handicaps, badges de succès et cadran de vitesse.
- `assets/previews/` : captures de contrôle (ignorées par le jeu, non référencées).

### Persistance
- `user://savegame.json` : partie en cours (convoi, compteurs d'améliorations indépendants, ressources conservées sans écrêtage, pouvoirs débloqués/équipés/recharges, destination sélectionnée ou aléatoire, handicaps verrouillés en Survie, éligibilité au succès *Au gré des rails*, migrations automatiques depuis d'anciennes sauvegardes).
- `user://survival_boards_v3.json` : résultats locaux du mode Survie au format `score-v2` (les anciens records `user://survival_boards_v2.json` sont préservés séparément en archives v1).

## 15. Les rencontres en gare

Chaque gare accueille un personnage au premier plan, à côté de la pancarte. Sa silhouette conserve des proportions fixes. Au survol, une lumière chaude invite à lui parler. Un clic ou une pression tactile affiche un conseil au-dessus du personnage. Le joueur peut repartir ou utiliser les services à tout moment.

| Gare | Personnage |
| --- | --- |
| Standard | Chef de gare |
| Commerciale | Marchande |
| Industrielle | Contremaître |
| Militaire | Garde |
| Maintenance | Mécanicienne |
| Isolée | Voyageur |

Les 57 conseils commencent par les bases du convoi. La suite tient compte du mode de jeu et des handicaps actifs. Les personnages partagent le même historique, conservé dans « user://station_tips.cfg » entre les parties. Un nouveau cycle commence une fois tous les conseils accessibles consultés.

Les 50 répliques spontanées évoquent le métier du personnage, le pays ou la vie sur les rails. La première peut apparaître après 24 à 41 secondes de calme. Les suivantes sont espacées de 45 à 83 secondes après lecture. La bulle adapte sa taille au texte et reste visible de 4 à 14 secondes. Les panneaux et la pause interrompent les bulles et suspendent les interventions. Le départ met fin à la rencontre.

### Ajouter du contenu

Dans « resources/station_dialogue.tres », attribuer à chaque réplique un identifiant unique et stable et fournir les deux textes dans l’ordre français, anglais. Les groupes de métier, les groupes « place0 » à « place6 » et « common » alimentent les conversations spontanées. Pour ajouter un personnage, associer sa case dans « assets/sprites/station_crew.png » à son rôle dans « crew » et vérifier le découpage de la planche dans « world/station_crew.gd ». Contrôler les deux langues, le survol, le toucher et la fermeture des bulles à l’ouverture des services.

---

## 16. Menace terrestre : tonneaux explosifs et bandits

Des embuscades terrestres apparaissent occasionnellement pendant les trajets afin de solliciter l’intervention directe du joueur, sans jamais ralentir ni arrêter automatiquement le train et sans modifier l’équilibrage des vagues de drones ou des événements existants.

### Couches de parallaxe et ordre de rendu
- **Tonneaux explosifs** (`entities/explosive_barrel.gd`, `assets/sprites/explosive_barrels.png`) : placés dans le conteneur `GroundAmbushBarrels` sur le **plan 2 (`Terrain`, vitesse `0.68 × pixels`, `y = 476 px`)**, ancrés au sol immédiatement sous les rails (`y = 430 px`) et au-dessus des crêtes du premier plan (`y ≥ 483 px`).
- **Bandits** (`entities/bandit_ambusher.gd`, `assets/sprites/bandit_ambusher.png`) : placés dans le conteneur `GroundAmbushBandits` sur le **plan 1 (`Foreground`, vitesse `1.00 × pixels`, `y = 634 px`)**, ancrés au sol au-dessus du pied de page HUD (`y = 650 px`).
- Les deux conteneurs sont insérés strictement après `biome_art` et `tunnel`, et strictement avant `StationBuildings`, `Rails` et le convoi : la pancarte de gare (`PlatformSign`) et les PNJ de quai (`StationCrew`) restent toujours au premier plan sans aucune occlusion.
- Un bandit et son groupe de tonneaux forment une **unité logique unique** (`game/ground_ambush_manager.gd`) pilotée par une distance canonique sur rail (`rail_dist_remaining`), garantissant une convergence visuelle exacte malgré les vitesses de parallaxe différentes.

### États du bandit et interactions joueur
- **États animés** : *Attente* (`WAITING`), *Préparation* (`PREPARING`, signal visuel de danger imminent et mèche vive), *Déclenchement* (`DETONATING`), *Post-explosion* (`DONE`, retour à l'animation d'attente immobile au sol, inoffensif et non ciblable) et *Neutralisation* (`NEUTRALIZED`, non gore).
- **Aucune visée automatique des tourelles** : interaction directe à la souris ou au toucher (zones tactiles élargies, sans conflit avec les pouvoirs ciblés, le convoi de passage, les wagons ou les drones aériens).
  - **Cliquer/toucher le tonneau** : déclenche immédiatement l’explosion (VFX `assets/vfx/barrel_explosion.png`, débris et fumée, sans audio) ; aucun dégât si le train est hors rayon, dégâts normaux s’il est déjà à portée ; le bandit revient à son animation d'attente, reste immobile par rapport au sol et n'est plus ciblable.
  - **Cliquer/toucher le bandit** : neutralise le bandit immédiatement ; le tonneau devient inoffensif (`DISARMED`) et le train passe sans subir de dégâts.

### Dégâts, progression et vitesses ×1 / ×2 / ×4 (`game/ground_ambush_config.gd`)
- **Rayon d’explosion (`148 px`)** évalué en coordonnées gameplay contre la locomotive et chaque wagon fonctionnel (plusieurs wagons adjacents peuvent être touchés ; dégâts appliqués une seule fois via le système existant de blindage, Fortification, orage et handicap *Sans protection*, plafonnés à `42 %` des PV max de la locomotive sur un tir unique).
- **Apparition progressive** : aucune apparition avant le trajet `4` ; plafonds évolutifs (`1` trajets `4–7`, `2` trajets `8–15`, `3` trajets `16+`), espacement minimal `14 s`, marges de sécurité au départ (`7.5 s`) et avant la gare (`13.5 s`), désactivée en gare, pendant les trajets `peace`/`tunnel`, à l’arrêt en panne ou en approche gare, et atténuée face aux boss ou aux événements `ambush`/`breakdown`.
- **Équité ×1 / ×2 / ×4** : point de rencontre borné (`460–580 px`) et fenêtre de préparation minimale en temps réel (`0.80 s`), assurant plus d’une seconde réelle de réaction même en vitesse `×4`.
- **Visibilité de nuit et intempéries** : intégration dans `world/day_night.gd` (`get_lights()`) pour éclairer la mèche, l’alerte de préparation et le flash d’explosion.
- **Tutoriel** : conseil intégré dans `resources/station_dialogue.tres` (`ground_ambush`, FR/EN).
