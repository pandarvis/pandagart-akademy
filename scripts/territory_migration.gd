extends RefCounted
## Imports the retired valley registry into the shared hex map.

const World = preload("res://scripts/world.gd")
const Territory = preload("res://scripts/territory.gd")
const Map = preload("res://scripts/territory_map.gd")
const REGISTRY_KEY := "frontier"
const REGISTRY_FILE := "territoires.json"
const COMPENSATION := 25
# Legacy site IDs map to their corresponding landmarks (e.g. Futaies Basses to Bois des Lanternes).
const OUTPOSTS := {
	"futaies_basses": "1:0", "prairie_lunaire": "2:1", "guet_roses": "-1:1", "silex_noirs": "3:-1",
	"anse": "0:2", "tour_belette": "1:-2", "schiste": "2:-1", "pin": "-2:0", "pavot": "3:-2",
	"ancienne_route": "-3:1", "colerive": "-2:1", "grange": "-1:2", "lueurs": "4:-2", "verre": "4:-3",
	"vigie": "3:0", "mare": "2:3", "pont": "-1:4", "serres": "-2:5", "source": "-1:-3",
	"cloche": "1:-4", "ressac": "2:4", "cairn": "3:4",
}


static func load_registry(folder: String) -> Variant:
	var path := folder.path_join(REGISTRY_FILE)
	if not FileAccess.file_exists(path):
		return {"claims": {}}
	return JSON.parse_string(FileAccess.get_file_as_string(path))


static func migrate_valley(atlas: Dictionary, registry: Variant, worlds: Dictionary, timestamp: int) -> bool:
	if not registry is Dictionary or not registry.get("claims") is Dictionary:
		return false
	for site in registry["claims"]:
		var claim: Variant = registry["claims"][site]
		if not OUTPOSTS.has(site) or not claim is Dictionary or claim.get("owner") not in worlds:
			return false
	_import_outposts(atlas, registry["claims"], worlds, timestamp)
	return true


static func migrate_solo(world: World, timestamp: int) -> void:
	var registry: Variant = world.strategy_data.get(REGISTRY_KEY)
	if registry is Dictionary and registry.get("claims") is Dictionary and not registry["claims"].is_empty():
		_import_outposts(Territory.map_state(world, timestamp), registry["claims"], {"1": world}, timestamp, true)
	elif world.strategy_data.has(Territory.KEY):
		Territory.map_state(world, timestamp)
	clear_legacy(world)


static func clear_legacy(world: World) -> void:
	world.strategy_data.erase(REGISTRY_KEY)
	world.strategy_data.erase("frontier_harvest")


static func _import_outposts(atlas: Dictionary, claims: Dictionary, worlds: Dictionary, timestamp: int, solo := false) -> void:
	if claims.is_empty():
		return
	# Earlier solo loaders could grant the anchor while keeping the legacy registry in the save.
	var previous_tiles: Dictionary = atlas["tiles"].duplicate() if solo else {}
	var reserved := {}
	for seat: Dictionary in atlas["seats"].values():
		for claim: Dictionary in seat["claims"].values():
			reserved[claim["tile"]] = true
	var sites := claims.keys()
	sites.sort()
	for site in sites:
		var claim: Variant = claims[site]
		if not OUTPOSTS.has(site) or not claim is Dictionary or claim.get("owner") not in worlds:
			continue
		var seat: String = claim["owner"]
		var anchor: String = OUTPOSTS[site]
		var capital: String = atlas["seats"][seat]["capital"]
		if previous_tiles.get(anchor, {}).get("city") == capital:
			continue
		var plot := _closest_free(atlas, reserved, anchor)
		if plot.is_empty():
			var world: World = worlds[seat]
			world.resources["ecus"] += COMPENSATION
			world.record("territoire", "Reprise · " + Map.title(anchor, Map.HISTORIC),
				"%s écus versés pour l’avant-poste historique faute de case libre." % COMPENSATION, timestamp)
		else:
			atlas["tiles"][plot] = {"city": capital, "building": "", "level": 0}


static func _closest_free(atlas: Dictionary, reserved: Dictionary, anchor: String) -> String:
	var center := Map.coordinates(anchor)
	if _available(atlas, reserved, center, anchor):
		return anchor
	var best := ""
	var shortest := 2 * Map.RADIUS + 1
	# Ascending q, then r breaks ties at the same axial distance.
	for q in range(-Map.RADIUS, Map.RADIUS + 1):
		for r in range(maxi(-Map.RADIUS, -Map.RADIUS - q), mini(Map.RADIUS, Map.RADIUS - q) + 1):
			var cell := Vector2i(q, r)
			var distance := Map.distance(cell, center)
			if distance >= shortest:
				continue
			var id := Map.key(cell)
			if _available(atlas, reserved, cell, id):
				shortest = distance
				best = id
	return best


static func _available(atlas: Dictionary, reserved: Dictionary, cell: Vector2i, id: String) -> bool:
	return not atlas["tiles"].has(id) and not atlas["kingdoms"].has(id) and not reserved.has(id) \
		and Map.terrain(cell) != "eau"
