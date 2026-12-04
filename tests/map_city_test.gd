extends SceneTree
## Recette des données publiques, des 80 poses précuites et du modèle 3D de la carte.
const Art = preload("res://scripts/map_city_art.gd")
const Mini = preload("res://scripts/map_city_model.gd")
const Territory = preload("res://scripts/territory.gd")
var failures := PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_metadata()
	_textures()
	_geometry()
	for failure in failures:
		printerr(failure)
	if failures.is_empty():
		print("OK — miniatures de la carte · sièges, royaumes, 80 cuissons et 40 maquettes")
	quit(0 if failures.is_empty() else 1)


func _expect(condition: bool, detail: String) -> void:
	if not condition:
		failures.append(detail)


func _metadata() -> void:
	var atlas := Territory.new_map(1777000000, true)
	var one: String = atlas.seats["1"].capital
	var two: String = atlas.seats["2"].capital
	atlas.cities[one].name = "Cité du Saule"
	atlas.cities[two].name = "Bois d’Argent"
	var own := Art.describe(atlas, one, "1", 9, "aube", {"seat": 2, "level": 3})
	_expect(own.rank == 9 and own.visual_rank == 5 and own.owner == "local" and own.order == "aube", "Niveau publiable supérieur à cinq")
	var remote := Art.describe(atlas, two, "1", 9, "aube", {"seat": 2, "level": 3})
	_expect(remote.rank == 3 and remote.order_text == "Ordre inconnu", "Niveau du siège distant et ordre absent")
	_expect(remote.symbol == "double" and remote.tint == Art.SEATS["2"] and "Bois d’Argent" in remote.accessibility,
		"Nom publié et socle du siège 2")
	var reverse := Art.describe(atlas, two, "2", 4, "cendres", {"seat": 1, "level": 9})
	_expect(reverse.rank == 4 and reverse.symbol == "double" and reverse.owner == "local" and reverse.order == "cendres",
		"Point de vue du deuxième siège")
	for summary: Dictionary in [{}, {"seat": 1, "level": 9}]:
		var absent := Art.describe(atlas, two, "1", 9, "aube", summary)
		_expect(absent.rank == 0 and absent.visual_rank == 1 and absent.rank_text == "Niveau inconnu", "Ancien résumé ou mauvais siège")
	atlas.cities["1:1"] = {"name": "Les Halles", "seat": "2"}
	atlas.tiles["1:1"] = {"city": "1:1", "building": "bourg", "level": 4}
	var bourg := Art.describe(atlas, "1:1", "1", 9, "aube", {"seat": 2, "level": 3})
	_expect(bourg.rank == 4 and bourg.kind == "bourg" and "Bois d’Argent" in bourg.owner_text, "Parcelle centrale et propriétaire du bourg")
	atlas.tiles["1:1"].level = 6
	var upgraded := Art.describe(atlas, "1:1", "1", 9, "aube", {})
	_expect(upgraded.rank == 6 and upgraded.visual_rank == 5 and upgraded.cache_key != bourg.cache_key, "Progression visible du bourg")
	var cinders: Array = atlas.kingdoms.keys().filter(func(cell): return atlas.kingdoms[cell].faction == "cendres")
	var a: String = cinders[0]
	var b: String = cinders[1]
	var first := Art.describe(atlas, a, "1", 9, "aube")
	var second := Art.describe(atlas, b, "1", 9, "aube")
	_expect(first.order == second.order and first.tint != second.tint and first.cache_key != second.cache_key, "Deux royaumes du même ordre")
	atlas.bot_tiles = {a: a}
	for acquired in 18:
		var city := Art.describe(atlas, a, "1", 9, "aube")
		_expect(city.development and city.rank == mini(1 + floori(acquired / 4.0), 5), "Seuil d’expansion %d" % acquired)
		atlas.bot_tiles[str(acquired) + ":33"] = a
	atlas.kingdoms[a].academy_level = 12
	var published := Art.describe(atlas, a, "1", 9, "aube")
	_expect(published.rank == 12 and published.visual_rank == 5 and not published.development, "Niveau public explicite du royaume")


func _textures() -> void:
	var day := Image.new()
	var night := Image.new()
	var day_status := day.load_png_from_buffer(FileAccess.get_file_as_bytes("res://assets/map_cities/jour.png"))
	var night_status := night.load_png_from_buffer(FileAccess.get_file_as_bytes("res://assets/map_cities/nuit.png"))
	var extent := Vector2i(1536, 960)
	if day_status != OK or night_status != OK or day.get_size() != extent or night.get_size() != extent:
		failures.append("Feuilles de 8 colonnes et 5 rangs attendues")
		return
	for filename in ["jour", "nuit"]:
		var importer := ConfigFile.new()
		var loaded := importer.load("res://assets/map_cities/%s.png.import" % filename)
		_expect(loaded == OK and importer.get_value("params", "mipmaps/generate", false), "Mipmaps de " + filename)
	for row in 5:
		for col in 8:
			var rect := Rect2i(col * 192, row * 192, 192, 192)
			var lit := day.get_region(rect)
			var dark := night.get_region(rect)
			var bounds := lit.get_used_rect()
			_expect(bounds.size.x > 45 and bounds.size.y > 45 and bounds.position != Vector2i.ZERO,
				"Silhouette et marge alpha · %s" % rect)
			_expect(lit.get_data() != dark.get_data(), "Pose nocturne distincte · %s" % rect)


func _geometry() -> void:
	var city := Mini.new()
	root.add_child(city)
	var max_radius := 0.0
	for kind in ["bourg", "capital"]:
		for order in ["aube", "cendres", "humains", ""]:
			for rank in range(1, 6):
				var data := {"kind": kind, "order": order, "visual_rank": rank, "rank": rank, "symbol": "diamond", "tint": Color.ORANGE}
				city.build(data)
				var first := city._content
				city.build(data)
				_expect(first == city._content, "Maillage partagé entre deux lectures identiques")
				city.climate(1.0)
				city.climate(0.0)
				for group: Node3D in [city._content, city._foot]:
					_expect(group.get_child_count() > 0, "Architecture et socle présents")
					for part: MeshInstance3D in group.get_children():
						for surface in part.mesh.get_surface_count():
							var arrays := part.mesh.surface_get_arrays(surface)
							for vertex: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
								var point := group.transform * (part.transform * vertex)
								max_radius = maxf(max_radius, Vector2(point.x, point.z).length())
	city.build({"kind": "capital", "order": "", "rank": 0, "visual_rank": 1, "symbol": "double"})
	_expect(city._content.get_child_count() > 0 and city._foot.get_child_count() > 0, "Ancien rang inconnu sur socle neutre")
	_expect(max_radius <= 0.91, "Rayon maximum de la ville : %.3f" % max_radius)
	city.free()
