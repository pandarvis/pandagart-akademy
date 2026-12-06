extends RefCounted
## Effets temporaires des quêtes scénarisées (story_quests.gd) : bonus ou malus de production et de
## croissance, avec un début et une fin. world.gd les lit à chaque seconde simulée ; ce script ne dépend
## d’aucun autre (world.gd le charge sans cycle de préchargement).
##
## État dans strategy_data[KEY]["effects"] : [{kind, percent, from, until, quest}], kind « production »
## ou « growth ».

const KEY := "story_quests"
const KINDS := ["production", "growth"]
const MIN_GROWTH_FACTOR := 0.1
## Ressources que l’effet « production » ne touche pas : les vivres règlent la croissance, qui a son effet.
const UNBOOSTED := ["vivres"]


## Effets temporaires valides enregistrés (passés, en cours ou à venir).
static func all(world) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if world == null:
		return result
	var root: Variant = world.strategy_data.get(KEY)
	var saved: Variant = root.get("effects") if root is Dictionary else null
	if saved is Array:
		for effect: Variant in saved:
			if effect is Dictionary and effect.get("kind") in KINDS and _number(effect.get("percent")) \
					and _number(effect.get("from")) and _number(effect.get("until")):
				result.append(effect)
	return result


## Effets en cours à cette seconde.
static func active(world, at: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for effect: Dictionary in all(world):
		if at >= int(effect["from"]) and at < int(effect["until"]):
			result.append(effect)
	return result


static func percent(world, kind: String, at: int) -> float:
	var total := 0.0
	for effect: Dictionary in active(world, at):
		if effect["kind"] == kind:
			total += float(effect["percent"])
	return total


## Facteur des productions de la cité (sauf vivres) à cette seconde : 1,10 pendant un bonus de 10 %.
static func production_factor(world, at: int) -> float:
	return maxf(0.0, 1.0 + percent(world, "production", at) / 100.0)


## Facteur de vitesse de croissance de la population : 0,90 pendant un malus de 10 %.
static func growth_factor(world, at: int) -> float:
	return maxf(MIN_GROWTH_FACTOR, 1.0 + percent(world, "growth", at) / 100.0)


## Prochaine seconde après from où un effet commence ou finit, au plus limit : la production et la
## croissance changent à l’heure exacte, même pendant un long rattrapage hors ligne.
static func next_boundary(world, from: int, limit: int) -> int:
	var next := limit
	for effect: Dictionary in all(world):
		for mark: int in [int(effect["from"]), int(effect["until"])]:
			if mark > from:
				next = mini(next, mark)
	return next


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))
