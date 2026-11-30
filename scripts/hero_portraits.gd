extends RefCounted
## Portraits carrés de 320 px, utilisables aussi en vignette de 64 px.

const Catalog = preload("res://scripts/army_catalog.gd")
const FALLBACK: Texture2D = preload("res://assets/heroes/portrait_manquant.svg")


static func texture_for(hero_id: String) -> Texture2D:
	if Catalog.HEROES.has(hero_id):
		var path := "res://assets/heroes/%s.svg" % hero_id
		if ResourceLoader.exists(path, "Texture2D"):
			var portrait := ResourceLoader.load(path, "Texture2D") as Texture2D
			if portrait != null:
				return portrait
	return FALLBACK
