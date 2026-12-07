extends RefCounted
## Construit un retour sans modifier la partie ni accéder à ses sauvegardes.

const World = preload("res://scripts/world.gd")
const AppVersion = preload("res://scripts/app_version.gd")
const CATEGORIES := ["Bug", "Pas clair", "Équilibrage", "Idée"]
const TEXT_LIMIT := 2000
const JSON_LIMIT := 16 * 1024
const PNG_LIMIT := 400 * 1024
const MAX_WIDTH := 780
const MAX_HEIGHT := 2048
const PNG_HEADER := [137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82]


static func describe(screen: Dictionary, city: String, seat: int, world: World, screen_size: Vector2i,
		platform: String, territory := {}) -> Dictionary:
	return {
		"context": screen.duplicate(true),
		"city": city,
		"seat": seat,
		"platform": platform,
		"marketing": AppVersion.marketing(),
		"build": AppVersion.build(),
		"commit": AppVersion.commit(),
		"screen_size": {"width": screen_size.x, "height": screen_size.y},
		"game": {
			"day": null if world.founded_at < 0 else 1 + floori(maxi(0, world.now - world.founded_at) / 86400.0),
			"levels": world.levels.duplicate(),
			"lot_levels": world.lot_levels.duplicate(),
			"reserves": world.resources.duplicate(),
			"construction": world.jobs.get("construction", world.jobs.get("construction_2", {})).duplicate(true),
			"constructions": world.construction_jobs().duplicate(true),
			"research": world.research_in_progress(),
			"territory_work": territory.get("work", {}).duplicate(true),
			"territory_research": territory.get("research", {}).duplicate(true),
		},
	}


static func complete(draft: Dictionary, text: String, category: String, timestamp: float) -> Dictionary:
	var report := draft.duplicate()
	if not report.has("id"):
		report["id"] = Crypto.new().generate_random_bytes(16).hex_encode()
		report["date"] = Time.get_datetime_string_from_unix_time(floori(timestamp)) \
			+ ".%06dZ" % floori(fposmod(timestamp, 1.0) * 1000000.0)
	report["text"] = text.strip_edges()
	report["category"] = category
	return report


static func valid_id(id: String) -> bool:
	return id.length() == 32 and id.is_valid_hex_number(false) and not id.begins_with("+") and not id.begins_with("-")


static func valid_report(report: Dictionary) -> bool:
	var id: Variant = report.get("id")
	var date: Variant = report.get("date")
	var text: Variant = report.get("text")
	return id is String and valid_id(id) and date is String and _valid_date(date) \
		and text is String and not text.strip_edges().is_empty() and text.length() <= TEXT_LIMIT \
		and report.get("category") in [""] + CATEGORIES


static func _valid_date(date: String) -> bool:
	if date.length() != 27:
		return false
	for i in date.length():
		match i:
			4, 7: if date[i] != "-": return false
			10: if date[i] != "T": return false
			13, 16: if date[i] != ":": return false
			19: if date[i] != ".": return false
			26: if date[i] != "Z": return false
			_: if date[i] < "0" or date[i] > "9": return false
	return true


static func reduce_capture(source: Image) -> PackedByteArray:
	if source == null or source.is_empty():
		return PackedByteArray()
	var picture := source.duplicate() as Image
	picture.convert(Image.FORMAT_RGB8)
	var factor := minf(1.0, minf(float(MAX_WIDTH) / picture.get_width(), float(MAX_HEIGHT) / picture.get_height()))
	if factor < 1.0:
		_resize(picture, factor)
	var png := picture.save_png_to_buffer()
	while png.size() >= PNG_LIMIT:
		_resize(picture, 0.8)
		png = picture.save_png_to_buffer()
	return png


static func _resize(picture: Image, factor: float) -> void:
	picture.resize(maxi(1, floori(picture.get_width() * factor)), maxi(1, floori(picture.get_height() * factor)),
		Image.INTERPOLATE_LANCZOS)


static func valid_capture(png: PackedByteArray) -> bool:
	if png.size() < 33 or png.size() >= PNG_LIMIT:
		return false
	for i in PNG_HEADER.size():
		if png[i] != PNG_HEADER[i]:
			return false
	# Vérifier l’IHDR avant décodage pour borner la mémoire utilisée par libpng.
	var width := png[16] << 24 | png[17] << 16 | png[18] << 8 | png[19]
	var height := png[20] << 24 | png[21] << 16 | png[22] << 8 | png[23]
	return width > 0 and width <= MAX_WIDTH and height > 0 and height <= MAX_HEIGHT
