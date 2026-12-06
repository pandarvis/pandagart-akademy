extends RefCounted
## Démarrage — ce que l’écran de chargement (scripts/boot/loading_screen.gd) prépare avant d’entrer
## dans le jeu, et le relevé du démarrage.
##
## Les coulisses sont un nœud caché sous la racine, hors de la scène courante : elles survivent aux
## changements de scène (chargement → titre → partie). Elles gardent la cité du joueur, construite et
## cuite à son niveau. L’écran titre l’emprunte pour son survol (borrow_city_stage, puis
## return_city_stage) et la partie la reprend (take_city_stage) au lieu de la reconstruire : une seule
## cité est construite au lancement. Sans écran de chargement (tests, outils), rien n’est préparé et
## chacun construit sa scène comme avant.
##
## kept retient les ressources chargées en tâche de fond (scènes et leurs scripts, illustrations et
## portraits des héros, polices) : sans référence, le cache de Godot les libérerait aussitôt.
##
## Une fois la partie ouverte (enter_game), plus aucune préparation n’est permise : warmups compte les
## passes de réchauffage lancées et seal refuse les suivantes (tests/boot_loading_test.gd).

const HOLDER_NAME := "Coulisses"

static var holder: Control
static var kept: Array = []
static var _city_stage: Control
static var _city_folder := ""
## Passes de réchauffage lancées pendant ce lancement (shaders, matériaux, plan, météo, carte, polices).
static var warmups := 0
## La partie est ouverte : les préparations sont terminées pour ce lancement.
static var sealed := false
## Relevé du dernier chargement : durée totale, étapes, pire image, puis 30 premières secondes de jeu.
static var last_report: Dictionary = {}
## Instant (µs) où le joueur a demandé d’entrer dans la partie : la première image relevée part de là.
static var entry_usec := 0


## Nœud caché des coulisses, créé à la demande sous la racine.
static func coulisses(tree: SceneTree) -> Control:
	if is_instance_valid(holder) and holder.is_inside_tree():
		return holder
	holder = Control.new()
	holder.name = HOLDER_NAME
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	holder.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	tree.root.add_child(holder)
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return holder


## Une passe de réchauffage commence ; refusée une fois la partie ouverte.
static func begin_warmup() -> bool:
	if sealed:
		return false
	warmups += 1
	return true


## L’écran titre ouvre la partie (après un écran de chargement seulement).
static func note_entry() -> void:
	if not last_report.is_empty() and not sealed:
		entry_usec = Time.get_ticks_usec()


static func keep(resource: Resource) -> void:
	if resource != null and not kept.has(resource):
		kept.append(resource)


static func offer_city_stage(stage: Control, folder: String) -> void:
	_city_stage = stage
	_city_folder = folder


## La cité préparée pour ce dossier de sauvegarde (null sinon). Elle reste à l’appelant, qui la range.
static func take_city_stage(folder: String) -> Control:
	var stage := _city_stage
	if not is_instance_valid(stage) or stage.is_queued_for_deletion() or _city_folder != folder:
		return null
	_city_stage = null
	return stage


## L’écran titre emprunte la cité pour son survol ; elle reste promise à la partie.
static func borrow_city_stage(folder: String) -> Control:
	if not is_instance_valid(_city_stage) or _city_stage.is_queued_for_deletion() or _city_folder != folder:
		return null
	return _city_stage


## La cité empruntée retourne, cachée, dans les coulisses (le joueur entre à l’Académie).
static func return_city_stage(stage: Control) -> void:
	if not is_instance_valid(stage) or stage != _city_stage or not stage.is_inside_tree():
		return
	var tree := stage.get_tree()
	var parent := coulisses(tree)
	if stage.get_parent() != parent:
		stage.reparent(parent, false)
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	park()


static func has_city_stage() -> bool:
	return is_instance_valid(_city_stage)


## Coulisses rangées : cachées et sans traitement, en attendant que le titre et la partie s’en servent.
static func park() -> void:
	if not is_instance_valid(holder):
		return
	holder.hide()
	holder.process_mode = Node.PROCESS_MODE_DISABLED


## La partie est ouverte (fin de son _ready, qui a repris la cité préparée) : plus aucune préparation,
## et ce qui n’a pas servi (cité d’un autre dossier) est libéré avec les coulisses. Les ressources
## retenues restent en mémoire pour la session.
static func enter_game() -> void:
	sealed = true
	if is_instance_valid(_city_stage) and not _city_stage.is_queued_for_deletion():
		_city_stage.queue_free()
	_city_stage = null
	if is_instance_valid(holder):
		holder.queue_free()
	holder = null


## Remise à zéro complète (tests).
static func reset() -> void:
	for node: Node in [_city_stage, holder]:
		if is_instance_valid(node):
			node.queue_free()
	_city_stage = null
	_city_folder = ""
	holder = null
	kept.clear()
	warmups = 0
	sealed = false
	entry_usec = 0
	last_report = {}
