extends "res://tests/support/muted_scene_tree.gd"
## Partage de la photo de la cité sur iOS (plugin PandagartPartage, sans en-tête Godot) : écriture du PNG et de
## demande.json, lecture de partage-resultat.json, repli sur la capture d’écran système sans plugin.
## Le plugin natif est simulé ici : il supprime demande.json (accusé de réception) puis écrit le résultat.

const PhotoShare = preload("res://scripts/photo_share.gd")
const PhotoMode = preload("res://scripts/screens/city_photo.gd")

var failures := 0
var _folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_folder = OS.get_user_data_dir().path_join("test-partage-%d" % Time.get_ticks_usec())
	_check_without_plugin()
	_check_request_files()
	_check_results()
	_check_missing_plugin()
	_check_cleanup_and_abandon()
	await _check_photo_mode()
	_remove(_folder)
	if failures == 0:
		print("OK — partage de photo iOS : PNG et demande écrits, résultat lu, repli sans plugin")
	quit(failures)


func _share(name: String) -> PhotoShare:
	var share := PhotoShare.new()
	share.directory = _folder.path_join(name)
	return share


func _announce(share: PhotoShare) -> void:
	DirAccess.make_dir_recursive_absolute(share.directory)
	_write(share.directory.path_join(PhotoShare.MARKER), {"format": 1, "plugin": "PandagartPartage"})


func _png() -> PackedByteArray:
	var picture := Image.create(6, 4, false, Image.FORMAT_RGBA8)
	picture.fill(Color("#c8a24a"))
	return picture.save_png_to_buffer()


func _write(path: String, value: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()


func _request(share: PhotoShare) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(share.directory.path_join(PhotoShare.REQUEST)))
	return parsed if parsed is Dictionary else {}


## Ce que fait le plugin natif : prendre la demande, puis répondre à la fermeture de la feuille.
func _native_answer(share: PhotoShare, state: String, identifier := "") -> void:
	var request := _request(share)
	DirAccess.remove_absolute(share.directory.path_join(PhotoShare.REQUEST))
	_write(share.directory.path_join(PhotoShare.RESULT), {"format": 1,
		"identifiant": identifier if not identifier.is_empty() else str(request.get("identifiant", "")),
		"etat": state, "activite": "com.apple.UIKit.activity.Message"})


func _check_without_plugin() -> void:
	var share := _share("sans-plugin")
	_expect(not share.available(), "Sans pret.json, le plugin n’est pas annoncé")
	_expect(share.start(_png(), "Pandagart-sans.png").is_empty(), "Sans plugin, aucune demande n’est écrite")
	_expect(not share.busy(), "Sans plugin, rien n’est en attente")
	_expect(not DirAccess.dir_exists_absolute(share.directory), "Sans plugin, user://partage n’est pas créé")
	_expect(share.poll() == PhotoShare.WAITING, "Sans demande, poll() ne rend rien")


func _check_request_files() -> void:
	var share := _share("demande")
	_announce(share)
	_expect(share.available(), "pret.json annonce le plugin")
	var png := _png()
	var identifier := share.start(png, "Pandagart-2026-12-03T18-30-00-1.png", 1000)
	_expect(not identifier.is_empty() and share.busy() and share.pending == identifier, "La demande est en cours : %s" % identifier)
	var image := share.directory.path_join("Pandagart-2026-12-03T18-30-00-1.png")
	_expect(FileAccess.file_exists(image) and FileAccess.get_file_as_bytes(image) == png, "Le PNG est écrit tel quel dans user://partage")
	var request := _request(share)
	_expect(int(request.get("format", 0)) == PhotoShare.FORMAT, "demande.json porte le format")
	_expect(request.get("identifiant") == identifier, "demande.json porte l’identifiant")
	_expect(request.get("chemin") == "Pandagart-2026-12-03T18-30-00-1.png", "demande.json donne le nom du PNG dans user://partage : %s" % request.get("chemin"))
	_expect(not FileAccess.file_exists(share.directory.path_join(PhotoShare.REQUEST + ".tmp")), "Le fichier temporaire est renommé")
	_expect(share.start(png, "Pandagart-autre.png", 1100).is_empty(), "Une seule demande à la fois")
	_expect(share.poll(1200) == PhotoShare.WAITING, "Avant l’accusé de réception, le jeu attend")
	DirAccess.remove_absolute(share.directory.path_join(PhotoShare.REQUEST))
	_expect(share.poll(60_000) == PhotoShare.WAITING, "Demande prise, feuille ouverte : le jeu attend sans délai d’accusé")
	var escape := _share("evasion")
	_announce(escape)
	_expect(not escape.start(png, "../../evasion").is_empty() and _request(escape).get("chemin") == "evasion.png"
		and FileAccess.file_exists(escape.directory.path_join("evasion.png")), "Le nom du PNG reste dans user://partage, avec l’extension .png")


func _check_results() -> void:
	for case in [["termine", PhotoShare.DONE], ["terminé", PhotoShare.DONE], ["annule", PhotoShare.CANCELLED],
			["annulé", PhotoShare.CANCELLED], ["erreur", PhotoShare.FAILED], ["inconnu", PhotoShare.FAILED]]:
		var share := _share("resultat-" + str(case[0]).uri_encode())
		_announce(share)
		share.start(_png(), "Pandagart-resultat.png", 0)
		_native_answer(share, case[0])
		_expect(share.poll(400) == case[1], "« %s » se lit %s" % [case[0], case[1]])
		_expect(not share.busy(), "Après « %s », plus rien n’est en attente" % case[0])
		_expect(not FileAccess.file_exists(share.directory.path_join(PhotoShare.RESULT)), "Le résultat lu est supprimé")
		_expect(share.poll(500) == PhotoShare.WAITING, "Le résultat n’est rendu qu’une fois")
	var stale := _share("resultat-ancien")
	_announce(stale)
	stale.start(_png(), "Pandagart-ancien.png", 0)
	_native_answer(stale, "termine", "photo-d-un-autre-partage")
	_expect(stale.poll(400) == PhotoShare.WAITING and stale.busy(), "Un résultat d’une autre demande est ignoré")
	_expect(not FileAccess.file_exists(stale.directory.path_join(PhotoShare.RESULT)), "Le résultat étranger est retiré")
	_write(stale.directory.path_join(PhotoShare.RESULT), {"identifiant": stale.pending, "etat": "termine"})
	_expect(stale.poll(500) == PhotoShare.DONE, "Le bon résultat arrive ensuite")


func _check_missing_plugin() -> void:
	var share := _share("plugin-absent")
	_announce(share)
	share.start(_png(), "Pandagart-absent.png", 10_000)
	_expect(share.poll(10_000 + PhotoShare.ACK_TIMEOUT_MS) == PhotoShare.WAITING, "Le plugin a %d ms pour prendre la demande" % PhotoShare.ACK_TIMEOUT_MS)
	_expect(share.poll(10_001 + PhotoShare.ACK_TIMEOUT_MS) == PhotoShare.MISSING, "Sans accusé de réception, le plugin est déclaré absent")
	_expect(not share.busy(), "La demande abandonnée n’est plus en cours")
	_expect(not FileAccess.file_exists(share.directory.path_join(PhotoShare.REQUEST)), "La demande sans réponse est retirée")
	_expect(not FileAccess.file_exists(share.directory.path_join("Pandagart-absent.png")), "Le PNG sans réponse est retiré")
	_expect(not share.available(), "Le pret.json d’un ancien lancement est retiré : le repli est immédiat la fois suivante")
	var waiting := _share("feuille-oubliee")
	_announce(waiting)
	waiting.start(_png(), "Pandagart-oubli.png", 0)
	DirAccess.remove_absolute(waiting.directory.path_join(PhotoShare.REQUEST))
	_expect(waiting.poll(PhotoShare.MAX_WAIT_MS + 1) == PhotoShare.CANCELLED, "Une feuille sans réponse finit par être oubliée, sans message")


func _check_cleanup_and_abandon() -> void:
	var share := _share("menage")
	_announce(share)
	FileAccess.open(share.directory.path_join("Pandagart-vieux.png"), FileAccess.WRITE).close()
	_write(share.directory.path_join(PhotoShare.RESULT), {"identifiant": "photo-vieille", "etat": "termine"})
	_write(share.directory.path_join(PhotoShare.REQUEST), {"identifiant": "photo-vieille", "chemin": "Pandagart-vieux.png"})
	share.start(_png(), "Pandagart-neuf.png", 0)
	_expect(not FileAccess.file_exists(share.directory.path_join("Pandagart-vieux.png")), "Les photos d’un partage précédent sont retirées")
	_expect(not FileAccess.file_exists(share.directory.path_join(PhotoShare.RESULT)), "Un ancien résultat est retiré avant la demande")
	_expect(_request(share).get("chemin") == "Pandagart-neuf.png", "La demande neuve remplace l’ancienne")
	_expect(share.available(), "pret.json reste en place")
	share.abandon()
	_expect(not share.busy() and not FileAccess.file_exists(share.directory.path_join(PhotoShare.REQUEST))
		and not FileAccess.file_exists(share.directory.path_join("Pandagart-neuf.png")), "Une demande non prise est retirée à la fermeture du mode photo")
	share.start(_png(), "Pandagart-pris.png", 0)
	DirAccess.remove_absolute(share.directory.path_join(PhotoShare.REQUEST))
	share.abandon()
	_expect(not share.busy() and FileAccess.file_exists(share.directory.path_join("Pandagart-pris.png")), "Une demande déjà prise laisse la photo au plugin")


func _check_photo_mode() -> void:
	var host := Control.new()
	host.size = Vector2(430, 932)
	root.add_child(host)
	var alerts: Array[String] = []
	var outcomes: Array[String] = []
	var photo := PhotoMode.new()
	_expect(not photo.native_share, "Hors iOS, le mode photo enregistre le PNG sans feuille de partage")
	photo._host = host
	host.add_child(photo)
	photo._make_controls()
	photo.alert = func(text: String, _title: String) -> void: alerts.append(text)
	photo.shared.connect(func(outcome: String) -> void: outcomes.append(outcome))
	photo.share.directory = _folder.path_join("mode-photo")
	var picture := Image.create(12, 8, false, Image.FORMAT_RGBA8)
	picture.fill(Color("#2f6b5e"))

	# Repli sans plugin : image figée et consigne de capture d’écran, comme avant.
	photo.share_picture(picture)
	_expect(is_instance_valid(photo._frozen) and photo.status.text == "Masquer les commandes", "Sans plugin, la photo est figée pour la capture système")
	_expect(alerts.size() == 1 and alerts[0].contains("capture d’écran"), "Sans plugin, la consigne de capture s’affiche")
	_expect(not FileAccess.file_exists(photo.share.directory.path_join(PhotoShare.REQUEST)), "Sans plugin, aucune demande")
	photo._frozen.free()
	photo._frozen = null
	photo.controls.show()

	# Plugin présent : feuille partagée.
	_announce(photo.share)
	photo.share_picture(picture)
	_expect(photo.status.visible and photo.status.text == "Partage…" and photo._pending, "La photo part vers la feuille de partage")
	_expect(photo._share_timer != null and not photo._share_timer.is_stopped(), "Le mode photo guette la réponse du plugin")
	var request := _request(photo.share)
	var image := photo.share.directory.path_join(str(request.get("chemin", "")))
	_expect(FileAccess.file_exists(image) and Image.load_from_file(image).get_size() == Vector2i(12, 8), "Le PNG écrit est la photo prise")
	photo.take_photo()
	_expect(photo.share.pending == request.get("identifiant"), "Le déclencheur attend la fin du partage")
	photo.poll_share()
	_expect(photo._pending and outcomes.is_empty(), "Sans réponse, le mode photo attend")
	_native_answer(photo.share, "termine")
	await _wait_outcome(outcomes, 1)
	_expect(outcomes == ["termine"] and photo.status.text == "Photo partagée" and photo.status.visible, "Partage terminé : « Photo partagée »")
	_expect(not photo._pending and photo._share_timer.is_stopped(), "Après le partage, le déclencheur revient")
	_expect(alerts.size() == 1 and not is_instance_valid(photo._frozen), "Partage réussi : pas de repli")

	# Feuille fermée sans choix : rien ne s’affiche.
	photo.share_picture(picture)
	_native_answer(photo.share, "annule")
	photo.poll_share()
	_expect(outcomes.back() == "annule" and not photo.status.visible and not photo._pending, "Partage annulé : aucun message")

	# pret.json d’un ancien lancement, plugin absent : repli après le délai d’accusé de réception.
	photo.share_picture(picture)
	photo.share._sent_at -= PhotoShare.ACK_TIMEOUT_MS + 1
	photo.poll_share()
	_expect(outcomes.back() == PhotoShare.MISSING and is_instance_valid(photo._frozen) and alerts.size() == 2, "Plugin muet : repli sur la capture système")
	_expect(not photo.share.available(), "Plugin muet : la prochaine photo passe directement au repli")
	host.free()


func _wait_outcome(outcomes: Array[String], count: int) -> void:
	for frame in 60:
		if outcomes.size() >= count:
			return
		await create_timer(0.05).timeout


func _remove(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for directory in DirAccess.get_directories_at(folder):
		_remove(folder.path_join(directory))
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("ÉCHEC — ", message)
