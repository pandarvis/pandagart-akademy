extends RefCounted
## Réglage d’affichage « Réduire les animations » de l’écran Réglages, mémorisé sur l’appareil
## (affichage.cfg, à côté de la sauvegarde) et relu par ui_motion.gd à travers son pont de jeu.
##
## Le pont n’est branché que lorsque le réglage est actif : réglage éteint, ui_motion garde son
## comportement de toujours (préférence du système, transitions immédiates des tests headless).

const Motion = preload("res://scripts/ui_motion.gd")
const FILE := "affichage.cfg"

## Vrai quand ce réglage a branché le pont de ui_motion.gd (et doit donc le débrancher).
static var _bridged := false


static func path_in(folder: String) -> String:
	return folder.path_join(FILE)


static func saved_reduce_motion(path: String) -> bool:
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return false
	var value: Variant = config.get_value("affichage", "reduire_animations", false)
	return value is bool and value


## Au lancement : applique le réglage mémorisé.
static func restore(path: String) -> void:
	apply(saved_reduce_motion(path))


## Enregistre puis applique le réglage. Renvoie faux si le fichier n’a pas pu être écrit.
static func set_reduce_motion(path: String, reduce: bool) -> bool:
	var config := ConfigFile.new()
	config.load(path)
	config.set_value("affichage", "reduire_animations", reduce)
	var saved := config.save(path) == OK
	if not saved:
		push_warning("Impossible d’enregistrer le réglage des animations.")
	apply(reduce)
	return saved


static func apply(reduce: bool) -> void:
	if reduce:
		Motion.set_reduce_motion_reader(func() -> bool: return true)
		_bridged = true
	elif _bridged:
		release()


## Débranche le pont posé par ce réglage (fermeture de la partie).
static func release() -> void:
	if _bridged:
		Motion.set_reduce_motion_reader(Callable())
		_bridged = false
