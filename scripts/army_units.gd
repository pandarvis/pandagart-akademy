extends RefCounted
## Armées de masse (P2, décisions de Kévin du 2026-12-07) : un soldat est un habitant qui s’engage.
##
## - Échelle : un ancien effectif d’unité vaut une compagnie de COMPANY soldats. Les troupes des
##   anciennes sauvegardes, les adversaires fixes (pillards, repaires, bandes des routes) et les armées
##   des cités du jeu sont multipliés par COMPANY : le rapport de force ne change pas.
## - Moteur de bataille : défense et bouclier s’opposent à chaque frappe par compagnie de COMPANY
##   soldats (battle_engine.gd). Une bataille de 50 contre 40 se joue comme l’ancienne de 5 contre 4.
## - Formation : par lots (TRAINING_LOTS) ; le prix et la durée d’une fiche valent pour COST_LOT soldats.
## - Vivres : un soldat mange FOOD_PER_SOLDIER repas par heure, deux fois un habitant.

const COMPANY := 10
const FOOD_PER_SOLDIER := 2
## Prix et durée de formation inscrits dans strategy.gd : pour ce nombre de soldats.
const COST_LOT := 100
## Lots de formation proposés : les deux premiers à l’Académie I, un de plus par niveau ensuite.
const TRAINING_LOTS := [50, 100, 500, 1_000, 2_000, 5_000]
const FIRST_LOTS := 2
const PAY_PERIOD := 86_400
const ECUS_PER_SOLDIER_DAY := 0.10
const UNPAID_DESERTION_SHARE := 0.10


static func daily_pay(soldiers: int) -> float:
	return soldiers * ECUS_PER_SOLDIER_DAY


static func unpaid_departures(soldiers: int) -> int:
	return ceili(soldiers * UNPAID_DESERTION_SHARE)


## Retire au plus `quantity` soldats, dans un ordre stable après une relecture JSON.
static func remove(units: Dictionary, quantity: int, keep_empty := false) -> int:
	var remaining := quantity
	var ids := units.keys()
	ids.sort()
	for id in ids:
		if remaining == 0:
			break
		var removed := mini(int(units[id]), remaining)
		units[id] = int(units[id]) - removed
		remaining -= removed
		if units[id] == 0 and not keep_empty:
			units.erase(id)
	return quantity - remaining


## Lots de formation ouverts à ce niveau d’Académie, du plus petit au plus grand.
static func lots(academy: int) -> Array:
	return TRAINING_LOTS.slice(0, clampi(FIRST_LOTS + academy - 1, FIRST_LOTS, TRAINING_LOTS.size()))


## Plus grand lot de formation à ce niveau d’Académie.
static func largest_lot(academy: int) -> int:
	return int(lots(academy).back())


## Pas des boutons − et + d’un choix d’effectif : le plus petit pas rond qui atteint le maximum en
## dix pressions au plus (1 jusqu’à dix soldats, puis 10, 50, 100, 500…).
static func picker_step(maximum: int) -> int:
	for step: int in [1, 10, 50, 100, 500, 1_000, 5_000, 10_000, 50_000, 100_000]:
		if maximum <= 10 * step:
			return step
	return ceili(maximum / 10.0)


## Effectifs {unité: nombre} d’une ancienne sauvegarde ou d’un réglage historique, en soldats.
static func scaled(units: Dictionary) -> Dictionary:
	var result := {}
	for unit: Variant in units:
		result[unit] = int(units[unit]) * COMPANY
	return result


## Total de soldats d’effectifs {unité: nombre}.
static func count(units: Variant) -> int:
	var total := 0
	if units is Dictionary:
		for amount: Variant in units.values():
			if (amount is int or amount is float) and is_finite(float(amount)):
				total += maxi(int(amount), 0)
	return total


## Prix d’un lot de `quantity` soldats pour un prix inscrit par COST_LOT soldats (arrondi au-dessus).
static func price(cost: Dictionary, quantity: int) -> Dictionary:
	var result := {}
	for resource: String in cost:
		result[resource] = ceili(float(cost[resource]) * quantity / COST_LOT)
	return result


## Quantité la plus grande qu’un stock permet pour un prix par COST_LOT soldats.
static func affordable(stock: float, cost_per_lot: float, limit: int) -> int:
	if cost_per_lot <= 0.0:
		return limit
	# Le prix d’un lot est arrondi à l’unité supérieure : seule la partie entière du stock compte.
	return clampi(floori(floorf(stock + 0.000001) * COST_LOT / cost_per_lot + 0.000001), 0, limit)
