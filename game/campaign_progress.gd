class_name CampaignProgress
extends RefCounted
## Référentiel centralisé de progression de la Campagne.
## Dissocie complètement la puissance des ennemis, la durée des trajets,
## les récompenses de boss et les déblocages du simple nombre réel de trajets effectués.
##
## Le mode Survie continue d'utiliser le nombre réel de trajets (progression infinie).

const B = preload("res://core/balance.gd")

const CAMPAIGN_SECTORS := 8
const REFERENCE_STEPS_PER_SECTOR := 5
const TOTAL_REFERENCE_STEPS := CAMPAIGN_SECTORS * REFERENCE_STEPS_PER_SECTOR # 40 (courbe de référence)


## Calcule la profondeur canonique (0..40) d'un nœud de campagne selon son secteur
## et son avancée relative dans ce secteur, indépendamment du chemin emprunté.
## Tous les boss d'un même secteur reçoivent exactement la même profondeur (5, 10, ..., 40).
static func depth_for_sector_step(sector_index: int, local_step: int, sector_cols: int, is_boss: bool) -> int:
	var s := clampi(sector_index, 0, CAMPAIGN_SECTORS - 1)
	var base := s * REFERENCE_STEPS_PER_SECTOR
	if is_boss or local_step >= sector_cols:
		return base + REFERENCE_STEPS_PER_SECTOR
	if local_step <= 0:
		return base
	var span := maxi(1, sector_cols - 1)
	var t := clampf(float(local_step) / float(span), 0.0, 1.0)
	var offset := clampi(roundi(1.0 + t * float(REFERENCE_STEPS_PER_SECTOR - 2)), 1, REFERENCE_STEPS_PER_SECTOR - 1)
	return base + offset


## Numéro de secteur (1..8) correspondant à une position de colonne.
static func sector_index_for_col(col: int, sector_cols: int) -> int:
	var sc := maxi(1, sector_cols)
	return clampi(col / sc, 0, CAMPAIGN_SECTORS - 1)


## Progression locale normalisée [0.0 .. 1.0] à l'intérieur du secteur courant.
static func local_progress_for_col(col: int, sector_cols: int) -> float:
	var sc := maxi(1, sector_cols)
	var rem := col % sc
	return clampf(float(rem) / float(sc), 0.0, 1.0)


## Nombre minimal de boss obligatoirement vaincus avant d'atteindre cette colonne.
static func bosses_before_col(col: int, sector_cols: int) -> int:
	var sc := maxi(1, sector_cols)
	return clampi(col / sc, 0, CAMPAIGN_SECTORS)


## Profondeur de référence courante du réseau :
##   - Campagne : profondeur canonique du nœud courant (0..40)
##   - Survie   : nombre réel de trajets terminés (progression infinie)
static func current_depth(net) -> int:
	if net == null:
		return 0
	if net.mode == B.CAMPAIGN and net.is_flexible_campaign():
		return int(net.here().get("depth", 0))
	return maxi(0, net.path.size() - 1)


## Rang utilisé pour évaluer les seuils de déblocage (wagons, armes, pouvoirs) :
##   - Campagne : 1 + profondeur canonique (décorrélé du nombre réel de trajets)
##   - Survie   : numéro réel de station (inchangé)
static func unlock_rank(net) -> int:
	if net == null:
		return 1
	if net.mode == B.CAMPAIGN and net.is_flexible_campaign():
		return 1 + int(net.here().get("depth", 0))
	return maxi(1, net.path.size())


## Secteur humain (1..8) correspondant à un seuil de déblocage de référence (1..41).
static func sector_for_unlock_threshold(req: int) -> int:
	var depth := maxi(0, req - 1)
	return clampi((depth / REFERENCE_STEPS_PER_SECTOR) + 1, 1, CAMPAIGN_SECTORS)


## Libellé clair d'une condition de déblocage selon le mode de jeu.
## En Campagne, n'expose jamais de numéro de trajet artificiel.
static func unlock_requirement_label(req: int, is_campaign: bool, current_rank: int, compact := false) -> String:
	if not is_campaign:
		return ("Gare %d" % req) if compact else ("Station %d requise" % req)
	var target_sector := sector_for_unlock_threshold(req)
	var cur_sector := sector_for_unlock_threshold(current_rank)
	if target_sector == cur_sector:
		return ("Avancer (S.%d)" % target_sector) if compact else ("Plus loin dans le secteur %d" % target_sector)
	return ("Secteur %d" % target_sector) if compact else ("Secteur %d requis" % target_sector)


## Instantané sérialisable de la progression pour user://savegame.json.
static func snapshot(net, bosses_defeated: int, real_trips: int) -> Dictionary:
	var col := 0
	var sector := 0
	var local_p := 0.0
	var depth := 0
	var rank := 1
	if net != null:
		col = net.current_col()
		var sc: int = int(net.SECTOR_COLS)
		sector = sector_index_for_col(col, sc) if net.mode == B.CAMPAIGN else 0
		local_p = local_progress_for_col(col, sc) if net.mode == B.CAMPAIGN else 0.0
		depth = current_depth(net)
		rank = unlock_rank(net)
	return {
		"sector": sector,
		"bosses_defeated": maxi(0, bosses_defeated),
		"local_progress": local_p,
		"depth": depth,
		"unlock_rank": rank,
		"real_trips": maxi(0, real_trips),
	}
