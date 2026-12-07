extends RefCounted
## Progression des héros : expérience, niveaux 1 à 20 et rangs I à IV (un rang tous les cinq niveaux).
##
## Règles validées par Kévin (2026-12-05), réglages et mesures dans docs/equilibrage.md :
## - l’expérience vient des batailles menées (expédition, campagne sur la carte, défense d’une case) ou
##   de l’étude à l’Académie, très lente ; un héros au repos sans étude ne gagne rien ;
## - une victoire rapporte plus qu’une défaite, et les deux grandissent avec la taille de l’adversaire ;
## - une défaite ne coûte rien : ni expérience, ni blessure, ni mort du héros ;
## - chaque niveau renforce un peu les passives et l’active ; chaque rang (niveaux 5, 10, 15, 20) les
##   renforce davantage, sans changer leur identité. L’apport d’un héros reste sous +50 % d’effectifs
##   équivalents (tests/balance_test.gd), pour qu’une armée nombreuse compte toujours.
##
## Ce module est pur : il calcule à partir des nombres reçus, sans lire la partie.

const MAX_LEVEL := 20
const RANK_EVERY := 5
const MAX_RANK := 4
const RANK_NAMES := ["", "I", "II", "III", "IV"]
const RANK_TITLES := ["Sans rang", "Rang I", "Rang II", "Rang III", "Rang IV"]

## Expérience cumulée qu’il faut pour atteindre chaque niveau (indice = niveau, l’indice 0 est inutilisé).
## Chaque niveau coûte au moins autant que le précédent. Repères mesurés sur le joueur simulé « Guerrier »
## (tools/playtest/heros_niveaux.gd, docs/equilibrage.md, section Héros) : rang I dans la première semaine
## de combats, niveau 10 vers deux semaines et demie, niveau 20 bien après J45.
const LEVEL_XP := [0, 0,
	35, 75, 120, 170,
	220, 272, 324, 377, 430,
	505, 585, 670, 755, 840,
	930, 1020, 1110, 1200, 1290]

## Avancement des effets, de 0 au niveau 1 à 1 au niveau 20 : chaque niveau compte pour 1, chaque rang
## pour RANK_WEIGHT niveaux de plus (le passage de rang est le vrai palier).
const RANK_WEIGHT := 2.5
## Renfort des effets au niveau 20, en part de l’effet du niveau 1 (multiplicateur 1 + GROWTH × avancement).
## Passives sur les troupes ordinaires ; sur les troupes de prédilection (une passive conditionnelle
## les vise), déjà favorisées au niveau 1, la progression est plus faible pour rester sous +50 %.
const PASSIVE_GROWTH := 1.7
const FAVORED_GROWTH := 0.45
const ACTIVE_GROWTH := 0.2

## Expérience d’une bataille contre REFERENCE_ENEMIES soldats : la victoire rapporte le plus,
## l’issue indécise un peu moins, la défaite un peu. La taille de l’adversaire multiplie ce socle
## (racine carrée de l’effectif rapporté à la référence, bornée).
const BATTLE_XP := {"victory": 24, "draw": 12, "defeat": 8}
## Armées de masse (P2) : six anciennes unités, soit 60 soldats ; l’XP reste calibrée sur 20 niveaux.
const REFERENCE_ENEMIES := 60
const MIN_SIZE_FACTOR := 0.5
const MAX_SIZE_FACTOR := 5.0

## Étude à l’Académie : un point d’expérience toutes les STUDY_SECONDS_PER_XP secondes de partie.
## Seul un héros à la fois occupe la salle d’étude ; il ne mène alors aucune troupe. Repère : le rang I
## (170 XP) en trois semaines d’étude, soit environ 8 XP par jour contre 20 à 25 pour un joueur actif.
const STUDY_SECONDS_PER_XP := 10_670
const STUDY_SEATS := 1


static func level_for(xp: int) -> int:
	var level := 1
	while level < MAX_LEVEL and xp >= int(LEVEL_XP[level + 1]):
		level += 1
	return level


static func rank_for(level: int) -> int:
	@warning_ignore("integer_division")
	return clampi(level, 1, MAX_LEVEL) / RANK_EVERY


static func rank_name(rank: int) -> String:
	return RANK_NAMES[clampi(rank, 0, MAX_RANK)]


## Expérience cumulée pour atteindre ce niveau.
static func xp_for(level: int) -> int:
	return int(LEVEL_XP[clampi(level, 1, MAX_LEVEL)])


## {level, rank, xp, floor, next, into, needed, ratio} : la barre d’expérience part du seuil du
## niveau atteint ; au niveau 20, elle reste pleine.
static func describe(xp: int) -> Dictionary:
	var total := maxi(xp, 0)
	var level := level_for(total)
	var floor_xp := xp_for(level)
	var next_xp := xp_for(level + 1) if level < MAX_LEVEL else floor_xp
	var needed := next_xp - floor_xp
	return {"level": level, "rank": rank_for(level), "xp": total, "floor": floor_xp, "next": next_xp,
		"into": total - floor_xp, "needed": needed,
		"ratio": 1.0 if needed <= 0 else clampf(float(total - floor_xp) / needed, 0.0, 1.0)}


## Avancement des effets : 0 au niveau 1, 1 au niveau 20 ; les rangs y font des paliers.
static func progression(level: int) -> float:
	var clamped := clampi(level, 1, MAX_LEVEL)
	return (float(clamped - 1) + RANK_WEIGHT * rank_for(clamped)) / (MAX_LEVEL - 1 + RANK_WEIGHT * MAX_RANK)


## Multiplicateur des passives du héros à ce niveau (1 au niveau 1) ; favored : troupe de prédilection.
static func passive_factor(level: int, favored := false) -> float:
	return 1.0 + (FAVORED_GROWTH if favored else PASSIVE_GROWTH) * progression(level)


## Multiplicateur de l’active du héros à ce niveau (1 au niveau 1).
static func active_factor(level: int) -> float:
	return 1.0 + ACTIVE_GROWTH * progression(level)


## Niveau lu dans un contexte de combat : absent (anciennes sauvegardes, bots) ou invalide, c’est 1.
static func context_level(context: Dictionary) -> int:
	var value: Variant = context.get("hero_level", 1)
	if (value is int or value is float) and is_finite(float(value)):
		return clampi(int(value), 1, MAX_LEVEL)
	return 1


## Effet de l’active renforcé pour ce niveau : mêmes clés, mêmes bornes (une retenue de riposte et
## une percée restent sous 100 %). La recharge ne change pas.
static func scaled_effect(effect: Dictionary, level: int) -> Dictionary:
	var factor := active_factor(level)
	if is_equal_approx(factor, 1.0):
		return effect
	var scaled := effect.duplicate()
	if scaled.has("percent"):
		var percent := float(scaled["percent"]) * factor
		scaled["percent"] = minf(percent, 100.0) if scaled.get("kind") in ["interrupt_retaliation"] else percent
	if scaled.has("amount"):
		scaled["amount"] = float(scaled["amount"]) * factor
	if scaled.has("shield_bypass_percent"):
		scaled["shield_bypass_percent"] = minf(float(scaled["shield_bypass_percent"]) * factor, 100.0)
	return scaled


## Expérience d’une bataille menée. outcome : victory, draw ou defeat (vu du camp du héros) ;
## enemies : combattants adverses engagés (initiaux et renforts).
static func battle_xp(outcome: String, enemies: int) -> int:
	if not BATTLE_XP.has(outcome):
		return 0
	var size := clampf(sqrt(float(maxi(enemies, 0)) / REFERENCE_ENEMIES), MIN_SIZE_FACTOR, MAX_SIZE_FACTOR)
	return maxi(1, roundi(float(BATTLE_XP[outcome]) * size))


## Expérience gagnée par l’étude entre since et until (secondes de partie), et la nouvelle marque :
## les secondes qui n’ont pas encore produit de point entier restent acquises pour la suite.
static func study_gain(since: int, until: int) -> Vector2i:
	if until <= since:
		return Vector2i(0, since)
	@warning_ignore("integer_division")
	var points := (until - since) / STUDY_SECONDS_PER_XP
	return Vector2i(points, since + points * STUDY_SECONDS_PER_XP)


## Seconde de partie où un héros à l’étude atteint target_xp, à partir de xp et de sa marque.
static func study_eta(xp: int, mark: int, target_xp: int) -> int:
	return mark + maxi(0, target_xp - xp) * STUDY_SECONDS_PER_XP
