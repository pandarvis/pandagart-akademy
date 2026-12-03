extends RefCounted
## Partage d’une photo de la cité par la feuille native d’iOS (Messages, AirDrop, Enregistrer dans Photos…).
##
## Pas de singleton ni d’en-tête Godot : le plugin ios/plugins/pandagart_partage dialogue par fichiers dans
## user://partage/ (= Documents/partage/ sur iOS).
##   - pret.json : écrit par le plugin à chaque lancement ; sans lui, le partage n’est pas tenté ;
##   - le jeu écrit la photo (PNG), puis demande.json {"format", "identifiant", "chemin"} (renommé en place) ;
##   - le plugin supprime demande.json (accusé de réception), présente la feuille, puis écrit
##     partage-resultat.json {"identifiant", "etat": "termine" | "annule" | "erreur", "activite"}.
## poll() est appelé régulièrement (mode photo) jusqu’à ce qu’il rende autre chose que WAITING.

const DIRECTORY := "user://partage"
const REQUEST := "demande.json"
const RESULT := "partage-resultat.json"
const MARKER := "pret.json"
const FORMAT := 1
## Le plugin regarde toutes les 0,3 s : sans accusé de réception passé ce délai, il n’est pas là.
const ACK_TIMEOUT_MS := 3000
## Feuille ouverte (message en cours d’écriture…) : au-delà, le jeu cesse d’attendre, sans rien afficher.
const MAX_WAIT_MS := 15 * 60 * 1000
const POLL_INTERVAL := 0.25

const WAITING := ""
const DONE := "termine"
const CANCELLED := "annule"
const FAILED := "erreur"
## Le plugin n’a pas pris la demande : repli sur la capture d’écran système.
const MISSING := "indisponible"

var directory := DIRECTORY
## Identifiant de la demande en cours, vide sinon.
var pending := ""
var _image := ""
var _sent_at := 0


## Le plugin s’est annoncé (pret.json).
func available() -> bool:
	return FileAccess.file_exists(directory.path_join(MARKER))


func busy() -> bool:
	return not pending.is_empty()


## Écrit la photo puis la demande. Renvoie l’identifiant, ou "" si le plugin manque ou si l’écriture échoue.
func start(png: PackedByteArray, file_name: String, now_msec := -1) -> String:
	if busy() or png.is_empty() or not available():
		return ""
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		return ""
	_clean()
	var name := file_name.get_file()
	if name.get_extension().to_lower() != "png":
		name += ".png"
	var image := FileAccess.open(directory.path_join(name), FileAccess.WRITE)
	if image == null:
		return ""
	var written := image.store_buffer(png)
	image.close()
	var identifier := "photo-%d-%d" % [int(Time.get_unix_time_from_system()), Time.get_ticks_usec()]
	var request := {"format": FORMAT, "identifiant": identifier, "chemin": name}
	var temporary := directory.path_join(REQUEST + ".tmp")
	var file := FileAccess.open(temporary, FileAccess.WRITE) if written else null
	if file == null:
		DirAccess.remove_absolute(directory.path_join(name))
		return ""
	written = file.store_string(JSON.stringify(request))
	file.close()
	if not written or DirAccess.rename_absolute(temporary, directory.path_join(REQUEST)) != OK:
		DirAccess.remove_absolute(temporary)
		DirAccess.remove_absolute(directory.path_join(name))
		return ""
	pending = identifier
	_image = name
	_sent_at = _now(now_msec)
	return identifier


## État de la demande en cours : WAITING, puis DONE, CANCELLED, FAILED ou MISSING (une seule fois).
func poll(now_msec := -1) -> String:
	if pending.is_empty():
		return WAITING
	var outcome := _read_result()
	if not outcome.is_empty():
		_finish(false)
		return outcome
	var elapsed := _now(now_msec) - _sent_at
	if FileAccess.file_exists(directory.path_join(REQUEST)):
		if elapsed > ACK_TIMEOUT_MS:
			# pret.json date d’un lancement où le plugin était là : il ne l’est plus.
			DirAccess.remove_absolute(directory.path_join(MARKER))
			_finish(true)
			return MISSING
	elif elapsed > MAX_WAIT_MS:
		_finish(true)
		return CANCELLED
	return WAITING


## Renonce à la demande en cours (le résultat éventuel sera ignoré). Une demande déjà prise reste au plugin,
## qui supprimera la photo à la fermeture de la feuille.
func abandon() -> void:
	if busy():
		_finish(FileAccess.file_exists(directory.path_join(REQUEST)))


func _read_result() -> String:
	var path := directory.path_join(RESULT)
	if not FileAccess.file_exists(path):
		return ""
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	DirAccess.remove_absolute(path)
	if not parsed is Dictionary or str(parsed.get("identifiant", "")) != pending:
		return ""
	match str(parsed.get("etat", "")):
		"termine", "terminé":
			return DONE
		"annule", "annulé":
			return CANCELLED
	return FAILED


func _finish(remove_files: bool) -> void:
	if remove_files:
		DirAccess.remove_absolute(directory.path_join(REQUEST))
		if not _image.is_empty():
			DirAccess.remove_absolute(directory.path_join(_image))
	pending = ""
	_image = ""


## Avant une demande : photos, demande et résultat restés d’un partage précédent.
func _clean() -> void:
	for file in DirAccess.get_files_at(directory):
		if file == MARKER:
			continue
		if file.get_extension().to_lower() == "png" or file in [REQUEST, REQUEST + ".tmp", RESULT]:
			DirAccess.remove_absolute(directory.path_join(file))


func _now(now_msec: int) -> int:
	return Time.get_ticks_msec() if now_msec < 0 else now_msec
