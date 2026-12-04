extends RefCounted
## Miniatures Godot en vue trois quarts. Les données de ville sont publiques ;
## l'architecture et la terrasse de propriété restent deux dessins distincts.
const DAY = preload("res://assets/map_cities/jour.png")
const NIGHT = preload("res://assets/map_cities/nuit.png")
const TILE := 192.0
const PIVOT := Vector2(96, 117)
const COLUMNS := {"aube": 0, "cendres": 1, "humains": 2, "": 3}
const ORDERS := {"aube": "Cercle de l’Aube", "cendres": "Pacte des Cendres", "humains": "Royaumes humains"}
const SEATS := {"1": Color("#b88735"), "2": Color("#39877f")}
const KINGDOMS := {
	"aube": Color("#527392"), "cendres": Color("#986881"), "silex": Color("#8e7c56"),
	"brume": Color("#a4604e"), "cerf": Color("#668049"), "regain": Color("#78688c"),
}
const NEUTRAL := Color("#89928c")


static func describe(atlas: Dictionary, id: String, local_seat: String, local_level: int,
		local_order: String, neighbor: Dictionary = {}) -> Dictionary:
	var cities: Dictionary = atlas.get("cities", {})
	var kingdoms: Dictionary = atlas.get("kingdoms", {})
	if not cities.has(id) and not kingdoms.has(id):
		return {}
	var seat := ""
	var kind := "capital"
	var pigment := NEUTRAL
	var rank := 0
	var order := ""
	var development := false
	var role := "rival"
	var city_name := ""
	var symbol := "diamond"
	var order_text := "Ordre inconnu"
	var owner_text := ""
	if cities.has(id):
		var town: Dictionary = cities[id]
		city_name = str(town.get("name", id))
		seat = str(town.get("seat", ""))
		var player: Dictionary = atlas.get("seats", {}).get(seat, {})
		kind = "capital" if str(player.get("capital", "")) == id else "bourg"
		role = "local" if seat == local_seat else "neighbor"
		var capital_name := str(cities.get(player.get("capital", ""), {}).get("name", ""))
		owner_text = "Siège " + seat
		if not capital_name.is_empty():
			owner_text = "La cité de %s · siège %s" % [capital_name, seat]
		symbol = "double" if seat == "2" else "ring"
		pigment = SEATS.get(seat, NEUTRAL)
		if seat == local_seat:
			rank = local_level
			order = local_order
			order_text = "Sans allégeance" if local_order.is_empty() else order_text
		elif str(neighbor.get("seat", "")) == seat:
			rank = int(neighbor.get("level", 0))
			order = str(neighbor.get("allegiance", ""))
			if neighbor.has("allegiance") and order.is_empty():
				order_text = "Sans allégeance"
		if kind == "bourg":
			rank = int(atlas.get("tiles", {}).get(id, {}).get("level", 0))
	else:
		var kingdom: Dictionary = kingdoms[id]
		var kingdom_id := str(kingdom.get("id", ""))
		order = str(kingdom.get("faction", ""))
		city_name = str(kingdom.get("name", id))
		owner_text = city_name + " · royaume rival"
		pigment = KINGDOMS.get(kingdom_id, NEUTRAL)
		rank = int(kingdom.get("academy_level", 0))
		if rank <= 0:
			development = true
			var occupied := 0
			var lands: Dictionary = atlas.get("bot_tiles", {})
			for cell: String in lands:
				if cell != id and lands[cell] == id:
					occupied += 1
			rank = clampi(1 + floori(occupied / 4.0), 1, 5)
	if not ORDERS.has(order):
		order = ""
	else:
		order_text = ORDERS[order]
	rank = maxi(0, rank)
	var visual_rank := clampi(rank, 1, 5)
	var rank_text := "Niveau inconnu" if rank == 0 else ("Développement %d" if development else "Niveau %d") % rank
	var location := "Bourg" if kind == "bourg" else "Capitale"
	var accessible := "%s, %s. %s. %s. %s." % [city_name, location, owner_text, order_text, rank_text]
	return {"id": id, "name": city_name, "kind": kind, "seat": seat, "owner": role,
		"order": order, "order_text": order_text, "tint": pigment, "symbol": symbol, "rank": rank,
		"visual_rank": visual_rank, "development": development, "rank_text": rank_text,
		"accessibility": accessible, "owner_text": owner_text,
		"cache_key": [id, kind, seat, role, order, rank, development, city_name, pigment]}


static func draw(canvas: CanvasItem, info: Dictionary, base: Vector2, width: float, night := 0.0) -> void:
	if info.is_empty() or width <= 0:
		return
	var dark := clampf(night, 0.0, 1.0)
	var unknown := int(info["rank"]) == 0
	var pigment: Color = NEUTRAL if unknown else info["tint"]
	_terrace(canvas, base, width, info["symbol"], pigment, dark)
	var bourg: bool = info["kind"] == "bourg"
	var rank := int(info["visual_rank"])
	var column := (3 if unknown else int(COLUMNS.get(info["order"], 3))) + (4 if bourg else 0)
	var region := Rect2(Vector2(column, rank - 1) * TILE, Vector2.ONE * TILE)
	var radius := 0.31 + rank * 0.075 if bourg else 0.55 + rank * 0.071
	var scaled := width * 2.19 / (radius * 2)
	var rect := Rect2(base - PIVOT * scaled / TILE, Vector2.ONE * scaled)
	if dark < 1:
		canvas.draw_texture_rect_region(DAY, rect, region)
	if dark > 0:
		canvas.draw_texture_rect_region(NIGHT, rect, region, Color(1, 1, 1, dark))


static func _terrace(canvas: CanvasItem, base: Vector2, width: float, symbol: String, tint: Color, night: float) -> void:
	var shape := PackedVector2Array()
	var sides := 4 if symbol == "diamond" else 16
	var radii := Vector2(width * 0.5, width * 0.235)
	for i in sides:
		var a := TAU * i / sides
		shape.append(Vector2(cos(a), sin(a)) * radii)
	var thickness := maxf(2, width * 0.068)
	var pigment := tint.lerp(Color("#333d50"), night * 0.33)
	_polygon(canvas, shape, base + Vector2.DOWN * thickness, 1.0, pigment.darkened(0.52))
	_polygon(canvas, shape, base + Vector2.DOWN * thickness * 0.56, 1.0, pigment.lightened(0.50) if symbol == "double" else pigment)
	if symbol == "double":
		_polygon(canvas, shape, base + Vector2.DOWN * thickness * 0.28, 1.0, pigment)
	_polygon(canvas, shape, base, 1.0, pigment.lightened(0.30))
	_polygon(canvas, shape, base, 0.90, Color("#b8bc94").lerp(Color("#59687a"), night))


static func _polygon(canvas: CanvasItem, points: PackedVector2Array, center: Vector2, size: float, color: Color) -> void:
	var moved := PackedVector2Array()
	for p in points:
		moved.append(center + p * size)
	canvas.draw_colored_polygon(moved, color)
