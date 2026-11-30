extends RefCounted
## Shared atlas and rules for neutral outposts in the valley.

const World = preload("res://scripts/world.gd")
const EXTENT := Vector2(2700, 2940)
const HOME := Vector2(1350, 1470)
const PERIOD := 180
const CITIES := {
	"1": ["Pandagart", Vector2(1210, 1450), 0],
	"2": ["Lunargent", Vector2(1495, 1500), 0],
	"aube": ["Clairval", Vector2(1135, 1220), 2580],
	"cendres": ["Cendrecime", Vector2(1590, 1215), 4620],
	"regain": ["Haut-Regain", Vector2(627, 1835), 3720],
	"silex": ["Silexbourg", Vector2(2030, 920), 4810],
	"brume": ["Brumelac", Vector2(2110, 1870), 3010],
	"cerf": ["Val-du-Cerf", Vector2(936, 2355), 4230],
}
# Site name, position, commodity, yield, academy level, optional bot and delay.
const SITES := {
	"futaies_basses": ["Futaies Basses", Vector2(1115, 1560), "bois", 11, 1],
	"prairie_lunaire": ["Prairie Lunaire", Vector2(1570, 1605), "herbes", 10, 1],
	"guet_roses": ["Guet des Roses", Vector2(1300, 1280), "herbes", 13, 1],
	"silex_noirs": ["Affleurement des Silex", Vector2(1600, 1412), "pierre", 9, 2],
	"anse": ["Anse des Lucioles", Vector2(1390, 1760), "cristaux", 5, 2],
	"tour_belette": ["Tour de la Belette", Vector2(1460, 1130), "bois", 14, 2],
	"schiste": ["Crête des Schistes", Vector2(920, 1040), "pierre", 11, 2, "aube", 0],
	"pin": ["Pinède du Guet", Vector2(877, 1352), "bois", 14, 2, "aube", 5800],
	"pavot": ["Champ de Pavots", Vector2(1780, 1170), "herbes", 16, 2, "cendres", 0],
	"ancienne_route": ["Ancienne Route de Sel", Vector2(1840, 1390), "ecus", 7, 3],
	"colerive": ["Colerive", Vector2(728, 1610), "pierre", 13, 3, "regain", 0],
	"grange": ["Terres des Granges", Vector2(690, 2060), "herbes", 16, 2, "regain", 9900],
	"lueurs": ["Cavernes aux Lueurs", Vector2(2085, 1165), "cristaux", 8, 3, "silex", 0],
	"verre": ["Landes de Verre", Vector2(2245, 740), "cristaux", 9, 4],
	"vigie": ["Vigie des Saules", Vector2(1990, 1610), "bois", 19, 3, "brume", 0],
	"mare": ["Mare du Grand Hibou", Vector2(1960, 2190), "herbes", 18, 4, "brume", 10900],
	"pont": ["Pont du Cerf", Vector2(1060, 2108), "bois", 18, 3, "cerf", 0],
	"serres": ["Serres de l’Orage", Vector2(911, 2550), "herbes", 22, 4, "cerf", 16200],
	"source": ["Source des Veilleurs", Vector2(1235, 791), "pierre", 14, 3],
	"cloche": ["Cloche du Nord", Vector2(1533, 606), "cristaux", 10, 4],
	"ressac": ["Ressac d’Argent", Vector2(1540, 2350), "ecus", 12, 4],
	"cairn": ["Cairn du Bout du Monde", Vector2(1780, 2550), "pierre", 20, 5],
}


static func new_state(now: int) -> Dictionary:
	return {"epoch": now, "claims": {}}


static func solo(world: World) -> Dictionary:
	if not world.strategy_data.has("frontier"):
		world.strategy_data["frontier"] = new_state(world.now)
	return world.strategy_data["frontier"]


static func owner(state: Dictionary, id: String, now: int) -> String:
	var claim: Dictionary = state.get("claims", {}).get(id, {})
	if not claim.is_empty():
		return claim["owner"]
	var site: Array = SITES[id]
	return site[5] if site.size() > 5 and now >= int(state.get("epoch", now)) + int(site[6]) else ""


static func rank(state: Dictionary, city: String, now: int) -> int:
	var period: int = CITIES[city][2]
	return 1 + floori(maxi(0, now - int(state.get("epoch", now))) / float(period)) if period > 0 else 1


static func harvest_due(state: Dictionary, world: World, id: String) -> int:
	var claim: Dictionary = state.get("claims", {}).get(id, {})
	if claim.is_empty():
		return 0
	var earliest := int(claim["at"])
	var last := int(world.strategy_data.get("frontier_harvest", {}).get(id, earliest))
	return mini(4, floori(maxi(0, world.now - last) / float(PERIOD))) * int(SITES[id][3])


static func perform(state: Dictionary, world: World, seat: String, action: String, id: String) -> Dictionary:
	if not SITES.has(id):
		return {"ok": false, "message": "Ce territoire est inconnu."}
	var site: Array = SITES[id]
	var holder := owner(state, id, world.now)
	if action == "claim":
		if not holder.is_empty():
			return {"ok": false, "message": "Ce territoire est déjà contrôlé."}
		if world.building_level("academie") < int(site[4]):
			return {"ok": false, "message": "Académie niveau %s requise." % site[4]}
		state["claims"][id] = {"owner": seat, "at": world.now}
		return {"ok": true, "message": "Votre avant-poste contrôle désormais ce territoire."}
	if action == "harvest" and holder == seat:
		var quantity := harvest_due(state, world, id)
		if quantity > 0:
			var goods: String = site[2]
			world.resources[goods] += quantity
			var collected: Dictionary = world.strategy_data.get("frontier_harvest", {})
			collected[id] = world.now
			world.strategy_data["frontier_harvest"] = collected
			world.record("territoire", site[0], "Récolte · %s %s." % [quantity, World.RESOURCE_NAMES[goods].to_lower()])
			return {"ok": true, "message": "Récolte livrée dans votre cité."}
	return {"ok": false, "message": "Aucune récolte disponible ici."}


static func load_state(path: String, now: int) -> Dictionary:
	if not FileAccess.file_exists(path):
		return new_state(now)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not World.valid_number(data.get("epoch")) or not data.get("claims") is Dictionary:
		return {}
	for id in data["claims"]:
		var claim: Variant = data["claims"][id]
		if not SITES.has(id) or not claim is Dictionary or claim.get("owner") not in ["1", "2"] \
				or not World.valid_number(claim.get("at")):
			return {}
	return data


static func save_state(path: String, state: Dictionary) -> bool:
	var staged := path + ".next"
	var file := FileAccess.open(staged, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(state))
	file.flush()
	var written := file.get_error() == OK
	file.close()
	return written and DirAccess.rename_absolute(staged, path) == OK
