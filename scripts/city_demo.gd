extends RefCounted

const World = preload("res://scripts/world.gd")
const CAMERA_CENTER := Vector3(-0.30, 0, -0.5)
const CAMERA_ZOOM := 32.0
const CAMERA_ZOOM_LIMIT := 44.0
const BUILDING_PLAN := {
	"clos": "jardin", "rives": "carriere", "estacade": "scierie", "coteau": "observatoire",
	"porte": "marche", "belvedere": "infirmerie", "halles": "grenier", "remparts": "mur",
	"bosquet": "bibliotheque", "hauts": "caserne", "tours": "ecurie",
}


static func requested() -> bool:
	if "--ville-finie" in OS.get_cmdline_user_args():
		return true
	if not OS.has_feature("web") or not Engine.has_singleton("JavaScriptBridge"):
		return false
	var location: Variant = Engine.get_singleton("JavaScriptBridge").get_interface("location")
	return location != null and "ville=finie" in str(location.search).trim_prefix("?").split("&")


static func create_world(timestamp: int) -> World:
	var city := World.new(timestamp)
	var state := city.snapshot()
	state["levels"] = {"futaie": 3, "serre": 3, "atelier": 3, "academie": 5}
	state["resources"].merge({"bois": 2400.0, "herbes": 1800.0, "cristaux": 460.0, "pierre": 600.0, "ecus": 220.0}, true)
	state["lots"].merge(BUILDING_PLAN, true)
	for lot in BUILDING_PLAN:
		state["lot_levels"][lot] = 2
	# Comme une ancienne cité, la démonstration démarre avec tous ses postes déjà pourvus.
	state.erase("population")
	city.restore(state)
	return city
