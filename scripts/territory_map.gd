extends RefCounted
## Stable axial coordinates and terrain for the valley.
##
## Trois géographies :
## - la géographie historique, celle de toute carte sans identifiant de géographie ;
## - la vallée v2 (plan 14 de la carte v2) : le même relief que l’historique (terrain,
##   rivière, côte), à quelques exceptions de terrain près (V2_TERRAIN) ;
## - la vallée v3 (« vraie géographie », Kévin 2026-12-06), réservée aux parties créées
##   depuis : une île plus grande faite de régions naturelles, figée dans
##   territory_v3_relief.gd (générée par tools/geography/valley_v3_generator.gd).
## La carte porte son identifiant sous GEOGRAPHY_KEY, en solo comme en vallée, et
## l’instantané envoyé aux clients le transmet. La simulation passe le profil de
## sa carte (profile_of) ; l’affichage lit le profil actif, posé par use_map au
## chargement d’une partie et à chaque instantané de vallée.

const PopulationUnits = preload("res://scripts/population_units.gd")
const Relief3 = preload("res://scripts/territory_v3_relief.gd")

## Rayon des cases valides, celui de la plus grande géographie (la vallée v3).
## Au-delà de LEGACY_RADIUS, l’historique et la vallée v2 ne portent que de l’eau.
const RADIUS := 52
const LEGACY_RADIUS := 42
const ORIGIN := "0:0"
const SOLO_KEY := "territoires_hexagones"
const GEOGRAPHY_KEY := "geography"
const HISTORIC := "historique"
const VALLEY_V2 := "vallee-2"
const VALLEY_V3 := "vallee-3"
## Géographie la plus récente de cette version.
const CURRENT := VALLEY_V3
const GEOGRAPHIES := [HISTORIC, VALLEY_V2, VALLEY_V3]
const NEIGHBORS := [Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1),
	Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1)]
const TERRAINS := {
	"plaine": "Plaine", "foret": "Forêt", "colline": "Colline",
	"montagne": "Montagne", "lande": "Lande", "eau": "Eau",
}

# --- Catalogue historique -------------------------------------------------------
# Ses lieux fixent aussi le relief commun : leurs exceptions de terrain restent
# valables dans la vallée v2, même là où leur rôle a changé.
const HISTORIC_CAPITALS := {
	"1": [ORIGIN, "Pandagart", "0:1"],
	"2": ["2:2", "Lunargent", "2:3"],
}
const HISTORIC_KINGDOMS := {
	"-3:0": ["aube", "Clairval", "aube"], "2:-2": ["cendres", "Cendrecime", "cendres"],
	"-12:10": ["regain", "Haut-Regain", "humains"], "16:-14": ["silex", "Silexbourg", "humains"],
	"14:6": ["brume", "Brumelac", "cendres"], "-9:19": ["cerf", "Val-du-Cerf", "aube"],
}
const HISTORIC_LANDMARKS := {
	"0:0": ["Pandagart", "colline", 2], "1:0": ["Bois des Lanternes", "foret", 3],
	"1:-1": ["Col des Veilleurs", "colline", 2], "0:-1": ["Promontoire du Guet", "colline", 2],
	"0:1": ["Prairie des Halles", "plaine", 2], "1:1": ["Prés du Gué", "plaine", 3],
	"-1:1": ["Jardins de la Source", "plaine", 2], "-1:0": ["Vallon de la Mine", "colline", 3],
	"2:0": ["Lisière des Maraudeurs", "foret", 3], "2:1": ["Prairie Lunaire", "plaine", 3],
	"-3:1": ["Ancienne Route de Sel", "colline", 2], "2:-1": ["Crête des Schistes", "colline", 3],
	"-2:1": ["Colerive", "colline", 2], "-1:2": ["Terres des Granges", "plaine", 3],
	"0:2": ["Anse des Lucioles", "lande", 2], "1:-2": ["Tour de la Belette", "foret", 2],
	"-2:0": ["Pinède du Guet", "foret", 2], "3:-2": ["Champ de Pavots", "plaine", 3],
	"4:-2": ["Cavernes aux Lueurs", "montagne", 3], "4:-3": ["Landes de Verre", "lande", 3],
	"3:0": ["Vigie des Saules", "foret", 3], "2:3": ["Mare du Grand Hibou", "plaine", 3],
	"-1:4": ["Pont du Cerf", "foret", 2], "-2:5": ["Serres de l’Orage", "plaine", 3],
	"-1:-3": ["Source des Veilleurs", "colline", 3], "1:-4": ["Cloche du Nord", "lande", 2],
	"2:4": ["Ressac d’Argent", "lande", 2], "3:4": ["Cairn du Bout du Val", "montagne", 3],
	"3:-1": ["Affleurement des Silex", "colline", 2],
	# Deux anciennes cases d’eau pour préserver les gisements déjà exploitables.
	"-1:-7": ["Éboulis du Givre", "montagne", 2],
	"9:3": ["Croupe des Scories", "montagne", 2],
}
const HISTORIC_RAID_SITES := ["2:0", "-3:1"]
# Deux ou trois paires terrestres par essence. Chaque paire a la même qualité et la
# même distance à la capitale la plus proche, avec une case de chaque côté.
# Les coordonnées fixes gardent les gisements visibles stables entre parties.
const HISTORIC_ESSENCE_SITES := {
	"ambre_de_lisiere": ["8:-7", "-6:9", "-10:2", "12:-8"], # 8 et 10 cases, forêts
	"givre_de_scories": ["-1:-7", "9:3", "-5:-10", "17:-13", "-18:0", "20:-14"], # 8, 15 et 18 cases
	"foudre_de_veine": ["-14:12", "16:-10", "-7:-9", "18:-9"], # 14 et 16 cases, collines
}

# --- Vallée v2 (plan 14 de la carte v2) -------------------------------------------
# Lunargent à 11 cases de Pandagart ; chaque rivale à 22–35 cases des deux sièges.
# Les terrains sont ceux du relief commun. La seconde capitale et sa ferme
# n’apparaissent qu’à la création d’une vallée à deux.
const V2_CAPITALS := {
	"1": [ORIGIN, "Pandagart", "0:1"],
	"2": ["-8:-3", "Lunargent", "-8:-2"],
}
const V2_KINGDOMS := {
	"-33:4": ["aube", "Clairval", "aube"], "-1:-25": ["cendres", "Cendrecime", "cendres"],
	"18:-28": ["silex", "Silexbourg", "humains"], "22:-9": ["brume", "Brumelac", "cendres"],
	"3:21": ["cerf", "Val-du-Cerf", "aube"], "-32:22": ["regain", "Haut-Regain", "humains"],
}
# Un repaire par bassin de départ, à 3 pas de sa capitale, dans l’ordre du plan :
# Pandagart, Lunargent, Clairval, Cendrecime, Silexbourg, Brumelac, Val-du-Cerf, Haut-Regain.
const V2_RAID_SITES := ["-1:3", "-11:-2", "-34:7", "1:-24", "17:-25", "21:-6", "5:18", "-35:22"]
# Pour chaque bassin, dans le même ordre : ambre sur une forêt à 5 pas, givre sur
# une montagne à 7 pas, foudre sur une colline à 6 pas, par voie terrestre.
const V2_ESSENCE_SITES := {
	"ambre_de_lisiere": ["-5:1", "-8:2", "-31:-1", "-1:-30", "21:-26", "22:-14", "8:16", "-27:19"],
	"givre_de_scories": ["3:4", "-1:-7", "-37:11", "6:-26", "11:-24", "17:-11", "6:25", "-32:15"],
	"foudre_de_veine": ["4:2", "-2:-7", "-33:10", "5:-28", "14:-22", "17:-10", "4:26", "-31:16"],
}
## Qualité des filons d’essence de la vallée v2, par essence (reprise dans V2_PLACES).
## Carte v2, écart n° 6, option B (Kévin, 2026-12-05) : les huit filons d’ambre passent
## en qualité 1 (0,04 /h par poste au lieu de 0,08, et un poste de moins) pour ralentir
## la recherche ; givre et foudre restent en qualité 2. La qualité n’est pas
## sauvegardée : une partie v2 déjà créée la reçoit à son prochain chargement.
const V2_ESSENCE_GRADE := {"ambre_de_lisiere": 1, "givre_de_scories": 2, "foudre_de_veine": 2}
# Noms et qualités imposés par la vallée v2, par-dessus les lieux historiques
# conservés. Une qualité nulle garde celle du relief.
const V2_PLACES := {
	"-8:-3": ["Lunargent", 2], "-8:-2": ["Prés d’Argent", 2],
	"-1:3": ["Lisière des Feux Follets", 0], "-11:-2": ["Guet du Voile", 0],
	"-34:7": ["Redoute du Voile", 0], "1:-24": ["Tour du Voile Gris", 0],
	"17:-25": ["Fourré des Lanternes", 0], "21:-6": ["Bastide du Voile", 0],
	"5:18": ["Bois des Esprits", 0], "-35:22": ["Poste du Voile", 0],
	"-5:1": ["Lisière d’Ambre", 1], "-8:2": ["Bois Doré", 1], "-31:-1": ["Futaie de Résine", 1],
	"-1:-30": ["Sapinière Blonde", 1], "21:-26": ["Lisière du Miel", 1], "22:-14": ["Bois des Larmes", 1],
	"8:16": ["Taillis Ambré", 1], "-27:19": ["Sous-bois de Sève", 1],
	"3:4": ["Cairn du Bout du Val", 2], "-1:-7": ["Éboulis du Givre", 2], "-37:11": ["Pic des Scories", 2],
	"6:-26": ["Aiguille Blanche", 2], "11:-24": ["Moraine Gelée", 2], "17:-11": ["Crocs du Givre", 2],
	"6:25": ["Mont Frimas", 2], "-32:15": ["Éperon Glacé", 2],
	"4:2": ["Butte de l’Orage", 2], "-2:-7": ["Crête Fulgurante", 2], "-33:10": ["Colline des Éclairs", 2],
	"5:-28": ["Tertre Tonnant", 2], "14:-22": ["Veine d’Azur", 2], "17:-10": ["Coteau Grondant", 2],
	"4:26": ["Butte des Étincelles", 2], "-31:16": ["Mamelon de Foudre", 2],
}
const V2_BOURG_NAMES := {"-8:-2": "Bourg d’Argent"}
# Exceptions de terrain de la vallée v2 : case → [terrain, qualité], par-dessus le
# relief commun, comme les deux anciennes cases d’eau du catalogue historique.
# Carte v2, écart n° 1, option A (Kévin, 2026-12-05) : Lunargent reçoit une forêt et
# une colline au premier anneau et une montagne à fer au deuxième, comme Pandagart.
# Trois landes sans lieu ni site : les guets et fortins qu’on pouvait y bâtir restent
# permis sur ces terrains, donc une partie v2 déjà créée les reçoit telles quelles.
const V2_TERRAIN := {
	"-9:-3": ["foret", 2], "-7:-4": ["colline", 2], "-8:-5": ["montagne", 2],
}

# --- Vallée v3 (« vraie géographie », Kévin 2026-12-06) ----------------------------
# Le terrain et la qualité viennent de la carte figée (Relief3). Les sièges et les
# royaumes gardent les places validées de la vallée v2 : Lunargent à 11 cases de
# Pandagart, chaque rivale à 22–35 cases des deux sièges. Chaque siège a le même
# berceau (Relief3, décalages identiques) : forêt et colline au premier anneau, fer
# au deuxième (option 1A), la ferme au sud (décalage 0:1). Tout royaume est en plaine.
const V3_CAPITALS := V2_CAPITALS
const V3_KINGDOMS := V2_KINGDOMS
# Sites recalculés sur le nouveau terrain par tools/geography/valley_v3_bake.gd, dans
# l’ordre des bassins : Pandagart, Lunargent, Clairval, Cendrecime, Silexbourg,
# Brumelac, Val-du-Cerf, Haut-Regain. Les rôles du plan 14 restent : un repaire à
# 3 pas, l’ambre sur une forêt à 5 pas, le givre sur une montagne à 7 pas, la foudre
# sur une colline à 6 pas, par voie terrestre. Les deux sièges ont exactement ces
# distances, en miroir l’un de l’autre (chacun dans son arrière-pays) ; un royaume du
# jeu peut avoir un ou deux pas d’écart quand son terrain l’impose.
const V3_RAID_SITES := ["3:-1", "-11:-2", "-33:1", "-4:-25", "21:-30", "20:-6", "3:24", "-29:22"]
const V3_ESSENCE_SITES := {
	"ambre_de_lisiere": ["5:-2", "-13:-1", "-28:0", "4:-25", "11:-25", "25:-7", "-1:28", "-27:22"],
	"givre_de_scories": ["3:-7", "-11:4", "-33:-3", "0:-19", "12:-21", "14:-5", "2:15", "-30:27"],
	"foudre_de_veine": ["3:-6", "-11:3", "-34:-1", "0:-20", "15:-22", "28:-11", "-2:27", "-26:18"],
}
## Qualité des filons, la même que dans la vallée v2 (option 6B) : ambre 1, givre et foudre 2.
const V3_ESSENCE_GRADE := V2_ESSENCE_GRADE
# Noms et qualités imposés. Une qualité nulle garde celle de la carte figée. Les lieux
# historiques des trois premiers anneaux de Pandagart gardent leur nom quand la vallée
# v3 leur donne le même terrain (dont le Bois des Lanternes du tutoriel, 1:0).
const V3_PLACES := {
	"-8:-3": ["Lunargent", 2], "-8:-2": ["Prés d’Argent", 2],
	"3:-1": ["Lisière des Feux Follets", 0], "-11:-2": ["Fourré des Lanternes", 0],
	"-33:1": ["Redoute du Voile", 0], "-4:-25": ["Tour du Voile Gris", 0],
	"21:-30": ["Guet du Voile", 0], "20:-6": ["Bois des Esprits", 0],
	"3:24": ["Poste du Voile", 0], "-29:22": ["Taillis des Murmures", 0],
	"5:-2": ["Lisière d’Ambre", 1], "-13:-1": ["Bois Doré", 1], "-28:0": ["Futaie de Résine", 1],
	"4:-25": ["Sapinière Blonde", 1], "11:-25": ["Lisière du Miel", 1], "25:-7": ["Bois des Larmes", 1],
	"-1:28": ["Taillis Ambré", 1], "-27:22": ["Sous-bois de Sève", 1],
	"3:-7": ["Cairn du Bout du Val", 2], "-11:4": ["Éboulis du Givre", 2], "-33:-3": ["Pic des Scories", 2],
	"0:-19": ["Aiguille Blanche", 2], "12:-21": ["Moraine Gelée", 2], "14:-5": ["Crocs du Givre", 2],
	"2:15": ["Mont Frimas", 2], "-30:27": ["Éperon Glacé", 2],
	"3:-6": ["Butte de l’Orage", 2], "-11:3": ["Crête Fulgurante", 2], "-34:-1": ["Colline des Éclairs", 2],
	"0:-20": ["Tertre Tonnant", 2], "15:-22": ["Veine d’Azur", 2], "28:-11": ["Coteau Grondant", 2],
	"-2:27": ["Butte des Étincelles", 2], "-26:18": ["Mamelon de Foudre", 2],
}
const V3_BOURG_NAMES := V2_BOURG_NAMES

# Une unité par jour et par poste sur un filon de qualité 1.
const ESSENCE_RATE := 0.04
const SPECIALTY_BONUS := 1.5
## Une case instable, au-delà de la capacité d’influence (territory_influence.gd), produit moitié moins.
const UNSTABLE_KEY := "unstable_since"
const UNSTABLE_YIELD := 0.5
const DEPOSIT_RICHNESS := {
	"bois": [9.0, 11.0, 13.0], "pierre": [6.0, 8.0, 10.0],
	"vivres": [8.0, 10.0, 12.0], "herbes": [5.0, 7.0, 9.0],
	"fer": [4.0, 5.0, 6.0], "cristaux": [2.0, 3.0, 4.0],
}

## Géographie donnée aux nouvelles parties, solo (world_store.gd) et vallée (valley_session.gd).
## Les suites qui éprouvent les règles sur le catalogue historique la fixent à HISTORIC.
static var new_games := CURRENT
## Profil actif de l’affichage, et ses tables sous leurs anciens noms.
static var active := HISTORIC
static var CAPITALS: Dictionary = HISTORIC_CAPITALS
static var KINGDOMS: Dictionary = HISTORIC_KINGDOMS
static var LANDMARKS: Dictionary = HISTORIC_LANDMARKS
static var RAID_SITES: Array = HISTORIC_RAID_SITES
static var ESSENCE_SITES: Dictionary = HISTORIC_ESSENCE_SITES
static var _tables := {}
# Un seul dictionnaire pour la session : qui le garde suit le profil actif.
static var _live_essences := {}


static func key(cell: Vector2i) -> String:
	return "%s:%s" % [cell.x, cell.y]


static func coordinates(id: String) -> Vector2i:
	return Vector2i(int(id.get_slice(":", 0)), int(id.get_slice(":", 1)))


static func distance(a: Vector2i, b := Vector2i.ZERO) -> int:
	var delta := a - b
	return maxi(maxi(absi(delta.x), absi(delta.y)), absi(delta.x + delta.y))


static func valid(id: String) -> bool:
	if id.count(":") != 1:
		return false
	var cell := coordinates(id)
	return id == key(cell) and distance(cell) <= RADIUS


# --- Profils ----------------------------------------------------------------------

## Identifiant de géographie d’une carte ou d’une vue de siège. Absent : historique.
## Une valeur inconnue est rendue telle quelle pour que known() la refuse.
static func profile_of(atlas: Variant) -> String:
	if not atlas is Dictionary:
		return HISTORIC
	var profile: Variant = atlas.get(GEOGRAPHY_KEY, HISTORIC)
	return profile if profile is String else ""


static func known(profile: String) -> bool:
	return profile in GEOGRAPHIES


## Vrai si la carte ne porte pas d’identifiant ou un identifiant connu de cette version.
static func valid_geography(atlas: Dictionary) -> bool:
	return not atlas.has(GEOGRAPHY_KEY) or known(profile_of(atlas))


## Inscrit la géographie dans une nouvelle carte. L’historique reste implicite.
static func stamp(atlas: Dictionary, profile: String) -> void:
	if profile == HISTORIC:
		atlas.erase(GEOGRAPHY_KEY)
	else:
		atlas[GEOGRAPHY_KEY] = profile


## Pose le profil lu par l’affichage et par les appels sans profil.
static func use(profile: String) -> void:
	active = profile if known(profile) else HISTORIC
	var table := _table(active)
	CAPITALS = table["capitals"]
	KINGDOMS = table["kingdoms"]
	LANDMARKS = table["landmarks"]
	RAID_SITES = table["raid_sites"]
	ESSENCE_SITES = table["essence_sites"]
	_live_essences.clear()
	_live_essences.merge(_essence_deposits_of(active))


static func use_map(atlas: Dictionary) -> void:
	use(profile_of(atlas))


## Sièges : [capitale, nom de départ, ferme de départ].
static func capitals(profile := "") -> Dictionary:
	return _table(profile)["capitals"]


## Royaumes de départ : case → [identifiant, nom, ordre].
static func kingdoms(profile := "") -> Dictionary:
	return _table(profile)["kingdoms"]


## Lieux nommés : case → [nom, terrain, qualité].
static func landmarks(profile := "") -> Dictionary:
	return _table(profile)["landmarks"]


static func raid_sites(profile := "") -> Array:
	return _table(profile)["raid_sites"]


## Filons d’essence : essence → cases.
static func essence_sites(profile := "") -> Dictionary:
	return _table(profile)["essence_sites"]


## Case de départ d’un royaume (« aube », « cendres »…), vide s’il n’existe pas.
static func kingdom_tile(kingdom: String, profile := "") -> String:
	var table := kingdoms(profile)
	for id: String in table:
		if table[id][0] == kingdom:
			return id
	return ""


## Nom imposé à un bourg fondé sur cette case, vide sinon.
static func bourg_name(id: String, profile := "") -> String:
	return _table(profile)["bourgs"].get(id, "")


## Rencontre d’un repaire (Strategy.ENCOUNTERS) : les esprits en forêt, une garnison ailleurs.
static func lair_site(id: String, profile := "") -> String:
	return "foret" if terrain(coordinates(id), profile) == "foret" else "tour"


static func _table(profile: String) -> Dictionary:
	var id := active if profile.is_empty() else profile
	if not _tables.has(id):
		_tables[id] = _build(id)
	return _tables[id]


static func _build(profile: String) -> Dictionary:
	if profile == VALLEY_V3:
		var named := {}
		for id: String in HISTORIC_LANDMARKS:
			var cell := coordinates(id)
			if distance(cell) <= 3 and HISTORIC_LANDMARKS[id][1] == Relief3.terrain(cell):
				named[id] = [HISTORIC_LANDMARKS[id][0], Relief3.terrain(cell), Relief3.quality(cell)]
		for id: String in V3_PLACES:
			var cell := coordinates(id)
			var grade: int = V3_PLACES[id][1]
			named[id] = [V3_PLACES[id][0], Relief3.terrain(cell), grade if grade > 0 else Relief3.quality(cell)]
		named.make_read_only()
		return _sealed({"capitals": V3_CAPITALS, "kingdoms": V3_KINGDOMS, "landmarks": named,
			"raid_sites": V3_RAID_SITES, "essence_sites": V3_ESSENCE_SITES, "bourgs": V3_BOURG_NAMES})
	if profile == VALLEY_V2:
		var places := HISTORIC_LANDMARKS.duplicate()
		for id: String in V2_PLACES:
			var cell := coordinates(id)
			var grade: int = V2_PLACES[id][1]
			places[id] = [V2_PLACES[id][0], terrain(cell, VALLEY_V2), grade if grade > 0 else _relief_quality(cell)]
		places.make_read_only()
		return _sealed({"capitals": V2_CAPITALS, "kingdoms": V2_KINGDOMS, "landmarks": places,
			"raid_sites": V2_RAID_SITES, "essence_sites": V2_ESSENCE_SITES, "bourgs": V2_BOURG_NAMES})
	if profile != HISTORIC:
		push_error("Géographie inconnue : %s. La géographie historique la remplace." % profile)
	return _sealed({"capitals": HISTORIC_CAPITALS, "kingdoms": HISTORIC_KINGDOMS, "landmarks": HISTORIC_LANDMARKS,
		"raid_sites": HISTORIC_RAID_SITES, "essence_sites": HISTORIC_ESSENCE_SITES, "bourgs": {}})


static func _sealed(table: Dictionary) -> Dictionary:
	var essence_of := {}
	for essence: String in table["essence_sites"]:
		for id: String in table["essence_sites"][essence]:
			essence_of[id] = essence
	table["essence_of"] = essence_of
	table.make_read_only()
	return table


# --- Relief commun ------------------------------------------------------------------

## Abscisse du cours à une rangée axiale. Les lieux fixes priment sur ce tracé.
static func river_column(row: int) -> int:
	return roundi(5.0 + sin(row * 0.21) * 4.6 + cos(row * 0.37) * 1.9)


static func _offshore(cell: Vector2i) -> bool:
	var bearing := atan2(cell.y * 1.5, cell.x + cell.y * .5)
	var shoreline := 35.0 + sin(bearing * 3.0) * 4.2 + cos(bearing * 5.0 + 1.15) * 2.65
	return distance(cell) > shoreline


## Case d’une rivière : le cours en colonne du relief commun, ou une rivière de la
## vallée v3. Sans profil, celui de l’affichage.
static func is_river(cell: Vector2i, profile := "") -> bool:
	if (active if profile.is_empty() else profile) == VALLEY_V3:
		return Relief3.river(cell)
	var id := key(cell)
	return cell.x == river_column(cell.y) and not HISTORIC_LANDMARKS.has(id) and not HISTORIC_KINGDOMS.has(id) \
		and not _offshore(cell)


## Vrai si les rivières de la géographie suivent le cours en colonne du relief commun
## (historique et vallée v2) ; le fond peint de l’atlas les dessine alors en ruban.
static func column_rivers(profile := "") -> bool:
	return (active if profile.is_empty() else profile) != VALLEY_V3


## Rayon peint par l’atlas : toute la vallée v3, la mer d’origine ailleurs.
static func radius(profile := "") -> int:
	return RADIUS if (active if profile.is_empty() else profile) == VALLEY_V3 else LEGACY_RADIUS


## Exception de terrain d’une géographie : [terrain, qualité], vide sinon.
static func terrain_exception(cell: Vector2i, profile := "") -> Array:
	if (active if profile.is_empty() else profile) != VALLEY_V2:
		return []
	return V2_TERRAIN.get(key(cell), [])


## Terrain d’une case : la carte figée de la vallée v3, sinon le relief commun sauf
## les exceptions de la géographie (V2_TERRAIN). Sans profil, celui de l’affichage (use_map).
static func terrain(cell: Vector2i, profile := "") -> String:
	var id := active if profile.is_empty() else profile
	if id == VALLEY_V3:
		return Relief3.terrain(cell)
	var exception := terrain_exception(cell, id)
	if not exception.is_empty():
		return exception[0]
	return relief(cell)


## Terrain du relief commun, identique dans toutes les géographies.
static func relief(cell: Vector2i) -> String:
	var id := key(cell)
	if HISTORIC_LANDMARKS.has(id):
		return HISTORIC_LANDMARKS[id][1]
	if HISTORIC_KINGDOMS.has(id):
		return "plaine"
	var q := float(cell.x)
	var r := float(cell.y)
	if _offshore(cell):
		return "eau"
	var river := river_column(cell.y)
	var moisture := cos((q + r) * 0.20) + sin(r * 0.42) * 0.63 + sin(q * 0.56 - r * 0.12) * 0.39
	var relief := cos(q * 0.3 - r * 0.12) * 0.66 + sin((q - r) * 0.24) * 0.76 + cos(r * 0.49) * 0.32
	if cell.x == river or (distance(cell) > 33 and moisture < -0.82):
		return "eau"
	if relief > 1.08:
		return "montagne"
	if relief > 0.57:
		return "colline"
	if moisture > 0.50:
		return "foret"
	return "lande" if moisture < -0.89 else "plaine"


static func quality(cell: Vector2i, profile := "") -> int:
	var landmark: Array = landmarks(profile).get(key(cell), [])
	if not landmark.is_empty():
		return landmark[2]
	if (active if profile.is_empty() else profile) == VALLEY_V3:
		return Relief3.quality(cell)
	var exception := terrain_exception(cell, profile)
	if not exception.is_empty():
		return exception[1]
	return _relief_quality(cell)


# Qualité de la géographie historique, base de la vallée v2.
static func _relief_quality(cell: Vector2i) -> int:
	var landmark: Array = HISTORIC_LANDMARKS.get(key(cell), [])
	if not landmark.is_empty():
		return landmark[2]
	var richness := sin(cell.x * 0.58 + cell.y * 0.23) + cos(cell.y * 0.42 - cell.x * 0.31)
	return 3 if richness > 0.95 else (1 if richness < -0.45 else 2)


## Richesse horaire par tranche de 1 000 travailleurs. Les essences remplacent le gisement ordinaire.
static func deposit(id: String, profile := "") -> Dictionary:
	if not valid(id):
		return {}
	var cell := coordinates(id)
	var ground := terrain(cell, profile)
	if ground == "eau":
		return {}
	var grade := quality(cell, profile)
	var essence: String = _table(profile)["essence_of"].get(id, "")
	if not essence.is_empty():
		return {"resource": essence, "richness": grade * ESSENCE_RATE}
	var resource := ""
	match ground:
		"foret": resource = "bois"
		"colline": resource = "pierre"
		"montagne": resource = "cristaux" if grade == 3 else "fer"
		"plaine": resource = "herbes" if grade == 1 else "vivres"
		"lande": resource = "herbes"
	return {"resource": resource, "richness": DEPOSIT_RICHNESS[resource][grade - 1] * PopulationUnits.resource_scale(resource)}


## Filons d’essence et leur gisement. Sans profil, le dictionnaire suit le profil actif.
static func essence_deposits(profile := "") -> Dictionary:
	if not profile.is_empty() and profile != active:
		return _essence_deposits_of(profile)
	if _live_essences.is_empty():
		_live_essences.merge(_essence_deposits_of(active))
	return _live_essences


static func _essence_deposits_of(profile: String) -> Dictionary:
	var result := {}
	for id: String in _table(profile)["essence_of"]:
		result[id] = deposit(id, profile)
	return result


static func deposit_slots(id: String, plot: Dictionary, profile := "") -> int:
	if plot.is_empty() or deposit(id, profile).is_empty():
		return 0
	var level := maxi(0, int(plot["level"])) if plot["building"] in ["ferme", "scierie", "carriere"] else 0
	return (quality(coordinates(id), profile) + level) * PopulationUnits.COHORT


static func deposit_output(id: String, plot: Dictionary, specialty: String, workers: int, profile := "") -> Dictionary:
	var site := deposit(id, profile)
	if site.is_empty() or plot.is_empty() or plot.get("damaged", false):
		return {}
	var resource: String = site["resource"]
	var bonus := SPECIALTY_BONUS if resource == specialty else 1.0
	var staffing := float(mini(workers, deposit_slots(id, plot, profile))) / PopulationUnits.COHORT
	return {resource: staffing * float(site["richness"]) * bonus}


static func deposit_assignment_blocker(plot: Dictionary) -> String:
	if plot.get("damaged", false):
		return "Cette exploitation est endommagée. Réparez-la avant d'y affecter un habitant."
	return ""


static func production_multiplier(atlas: Dictionary, id: String) -> float:
	var steady := UNSTABLE_YIELD if atlas.get("tiles", {}).get(id, {}).has(UNSTABLE_KEY) else 1.0
	return float(atlas.get("war_effects", {}).get(id, 1.0)) * steady


static func title(id: String, profile := "") -> String:
	var table := _table(profile)
	if table["kingdoms"].has(id):
		return table["kingdoms"][id][1]
	if table["landmarks"].has(id):
		return table["landmarks"][id][0]
	return TERRAINS[terrain(coordinates(id), profile)] + " · " + id.replace(":", ", ")
