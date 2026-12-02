extends Node2D
## Mise en page commune aux planches de détail et à l’inventaire.
const TITLE := preload("res://assets/CormorantGaramond.ttf")
const TEXT := preload("res://assets/InstrumentSans.ttf")
const GROUPS := [
	["École et savoirs", "savoirs", ["academie", "bibliotheque", "observatoire"]],
	["Habiter et échanger", "bourg", ["maison", "marche", "grenier"]],
	["Métiers du bourg", "metiers", ["atelier", "forge", "scierie", "carriere"]],
	["Bois et jardins", "cultures", ["bois", "serre", "jardin"]]
]
const NAMES := {
	"academie": "Académie", "maison": "Maison", "marche": "Marché", "grenier": "Grenier",
	"bibliotheque": "Bibliothèque", "observatoire": "Observatoire", "atelier": "Atelier d’alchimie",
	"forge": "Forge", "scierie": "Scierie", "carriere": "Carrière", "bois": "Futaie",
	"serre": "Serre lunaire", "jardin": "Jardin des simples"
}
const MARKS := {
	"academie": "La tour de l’horloge", "bibliotheque": "Le livre ouvert sur la tour", "observatoire": "La lunette et la coupole",
	"maison": "Le pignon à colombage", "marche": "Les étals sous les toiles", "grenier": "Les silos et les barriques",
	"atelier": "Le verre de l’alambic", "forge": "Le four et sa cheminée", "scierie": "La roue à aubes du moulin",
	"carriere": "La grue du tailleur de pierre", "bois": "La scie passe-partout et les grumes", "serre": "La nef vitrée", "jardin": "Les treilles fleuries"
}
const INDEX := ["maison", "marche", "grenier", "bibliotheque", "observatoire", "atelier", "forge", "scierie", "carriere", "bois", "serre", "jardin"]
const INK := Color("#172c30")
const JADE := Color("#355650")
const PAPER := Color("#e8dabe")
const RULE := Color("#beae91")
const IVORY := Color("#faf0da")
const BRASS := Color("#e5c28a")
const MUTED := Color("#b4cabf")
var pictures: Dictionary
var group: int
var zoom: int

func _draw() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	fill(0, 0, 430, 932, PAPER)
	fill(0, 0, 430, 91, INK)
	type(TEXT, "PANDAGART AKADEMY", 18, 24, 11, BRASS)
	var is_index := group < 0
	var heading: String = "Catalogue du bourg" if is_index else GROUPS[group][0]
	type(TITLE, heading, 17, 69, 41, IVORY)
	var mark: String = "13 FAMILLES" if is_index else "PLANCHE  %02d / 04" % (group + 1)
	right_type(mark, 412, 24, 10, MUTED)
	if is_index:
		draw_index()
	else:
		draw_detail()
	fill(0, 907, 430, 25, INK)
	type(TEXT, "BOURG DES LANTERNES", 18, 924, 10, BRASS)
	right_type("NIVEAUX I ET V", 412, 924, 10, MUTED)

func draw_index() -> void:
	fill(0, 91, 430, 129, Color("#d6c6a9"))
	type(TITLE, "Académie", 17, 145, 30, INK)
	type(TEXT, "École du bourg", 18, 165, 13, JADE)
	pair("academie", 145, 91, 273, 112)
	center_type("I", 213.25, 212, 12, INK)
	center_type("V", 349.75, 212, 12, INK)
	fill(0, 219, 430, 1, RULE)
	for i in INDEX.size():
		var x := 10 + (i % 2) * 207
		var y := 223 + floori(i / 2.0) * 114
		var kind: String = INDEX[i]
		type(TITLE, NAMES[kind], x + 7, y + 23, 21, INK)
		pair(kind, x + 1, y + 22, 204, 87)
		type(TEXT, "I", x + 13, y + 107, 11, JADE)
		type(TEXT, "V", x + 113, y + 107, 11, JADE)
		if i < 10:
			fill(x + 7, y + 113, 187, 1, RULE)
	fill(214.5, 229, 1, 663, RULE)

func draw_detail() -> void:
	var entries: Array = GROUPS[group][2]
	center_type("NIVEAU I", 110, 117, 12, JADE)
	center_type("NIVEAU V", 320, 117, 12, JADE)
	var row_height := 780.0 / entries.size()
	for i in entries.size():
		var kind: String = entries[i]
		var y := 125 + i * row_height
		fill(18, y, 394, 1, RULE)
		type(TITLE, NAMES[kind], 17, y + 35, 29, INK)
		type(TEXT, MARKS[kind], 18, y + 56, 13, JADE)
		pair(kind, 4, y + 56, 422, row_height - 59)

func pair(kind: String, x: float, y: float, width: float, height: float) -> void:
	var tile := minf(width * .5, height)
	for i in 2:
		var cx := x + width * (.25 + i * .5)
		var tex: Texture2D = pictures[kind][i]
		draw_texture_rect(tex, Rect2(Vector2(cx - tile * .5, y + (height - tile) * .5) * zoom, Vector2(tile, tile) * zoom), false)

func fill(x: float, y: float, width: float, height: float, color: Color) -> void:
	draw_rect(Rect2(Vector2(x, y) * zoom, Vector2(width, height) * zoom), color)

func type(font: Font, value: String, x: float, baseline: float, size_px: int, color: Color) -> void:
	draw_string(font, Vector2(x, baseline) * zoom, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px * zoom, color)

func center_type(value: String, x: float, baseline: float, size_px: int, color: Color) -> void:
	var width := TEXT.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px * zoom).x / zoom
	type(TEXT, value, x - width * .5, baseline, size_px, color)

func right_type(value: String, x: float, baseline: float, size_px: int, color: Color) -> void:
	var width := TEXT.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px * zoom).x / zoom
	type(TEXT, value, x - width, baseline, size_px, color)
