extends RefCounted
## Un seul monde : chaque iPhone est relié à sa cité de la vallée, une fois pour toutes, par le
## déploiement du Mac mini (tools/macos/liaison-ios.sh). Le déploiement dépose dans les documents de
## l’app (user:// sur iOS) un petit fichier de liaison : adresse du serveur, port, siège et code.
## Le jeu le lit au lancement et rejoint directement sa cité ; aucun choix de mode n’est proposé.
##
## Sans fichier, l’iPhone affiche « Cet iPhone n’est relié à aucune cité ». Le moteur solo reste
## interne : tests, banc de mesure et démonstration sur PC. Sur PC, des arguments de lancement
## (après « -- ») choisissent la vallée :
##   --siege=1|2          rejoindre la vallée avec ce siège (liaison du dossier user:// complétée) ;
##   --vallee=adresse[:port] et --code=…   adresse et code, à défaut de fichier de liaison.
## Sans --siege, le PC ouvre la partie de démonstration locale (moteur solo, comme avant).

const FILE := "liaison-vallee.cfg"
const SECTION := "liaison"
const PORT := 24422
const CODE_LIMIT := 128
## Dossier local de l’appareil en vallée : le carnet du guide d’Iris (jamais l’ancienne partie solo).
const DEVICE_FOLDER := "appareil-vallee"
## Identifie la remise à neuf de la cité dans l’instantané serveur et dans le carnet local.
const CITY_RESET_KEY := "valley_city_reset"

const VALLEY := "vallee"
const UNLINKED := "sans_liaison"
const SOLO := "solo"

const UNLINKED_TITLE := "Cet iPhone n’est relié à aucune cité"
const UNLINKED_HELP := "Sur le Mac mini, relancez le déploiement : il relie chaque iPhone à sa cité de la vallée, puis le jeu s’ouvre tout seul."


## Liaison lue dans un fichier ({} si absent ou invalide) : address, port, seat, code.
static func read(path: String) -> Dictionary:
	var config := ConfigFile.new()
	if path.is_empty() or not FileAccess.file_exists(path) or config.load(path) != OK:
		return {}
	var link := {}
	for field in ["address", "port", "seat", "code"]:
		link[field] = config.get_value(SECTION, field, null)
	return link if valid(link) else {}


static func valid(link: Dictionary) -> bool:
	var address: Variant = link.get("address")
	var port: Variant = link.get("port")
	var seat: Variant = link.get("seat")
	var code: Variant = link.get("code")
	return address is String and not address.strip_edges().is_empty() and address.length() <= 253 \
		and port is int and port >= 1 and port <= 65535 \
		and seat is int and seat in [1, 2] \
		and code is String and code.length() >= 6 and code.length() <= CODE_LIMIT


## Écrit une liaison (outils, tests). Le déploiement du Mac écrit le même format.
static func write(path: String, link: Dictionary) -> Error:
	if not valid(link):
		return ERR_INVALID_PARAMETER
	var config := ConfigFile.new()
	for field in ["address", "port", "seat", "code"]:
		config.set_value(SECTION, field, link[field])
	return config.save(path)


## Mode de lancement : {"kind": VALLEY|UNLINKED|SOLO, "link": {…}}.
## required : la plateforme exige la vallée (iPhone) ; sinon (PC, web, tests) le solo reste la règle
## tant qu’aucun --siege n’est donné.
static func detect(folder := "user://", args: PackedStringArray = OS.get_cmdline_user_args(),
		required := OS.has_feature("ios")) -> Dictionary:
	var link := read(folder.path_join(FILE))
	var options := _options(args)
	if not required and not options.has("seat"):
		return {"kind": SOLO, "link": {}}
	if options.has("seat"):
		var chosen := link.duplicate()
		chosen.merge(options, true)
		chosen["port"] = chosen.get("port", PORT)
		link = chosen if valid(chosen) else {}
	return {"kind": VALLEY if not link.is_empty() else UNLINKED, "link": link}


## Arguments de développement (PC) : --siege=N, --vallee=adresse[:port], --code=….
static func _options(args: PackedStringArray) -> Dictionary:
	var options := {}
	for argument in args:
		if argument.begins_with("--siege="):
			var seat := argument.trim_prefix("--siege=")
			if seat in ["1", "2"]:
				options["seat"] = int(seat)
		elif argument.begins_with("--vallee="):
			var address := argument.trim_prefix("--vallee=").strip_edges()
			if address.count(":") == 1:
				var parts := address.split(":")
				address = parts[0]
				if parts[1].is_valid_int():
					options["port"] = parts[1].to_int()
			if not address.is_empty():
				options["address"] = address
		elif argument.begins_with("--code="):
			options["code"] = argument.trim_prefix("--code=")
	return options


## Dossier local de l’appareil relié à la vallée.
static func device_folder(folder: String) -> String:
	return folder.path_join(DEVICE_FOLDER)
