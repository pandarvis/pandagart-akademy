extends Control
## Écran de récit d’une quête scénarisée (story_quests.gd), dans le style des fiches parchemin :
## illustration du héros concerné (grisée tant qu’il ne s’est pas montré), texte court, citation, puis un
## ou deux boutons (action de l’étape, ou les deux options d’un choix). Il n’enregistre rien lui-même :
## quests_screen.gd envoie les ordres et lui passe la page suivante.
##
## « Réduire les animations » : simple fondu, sans glissement ; sans réglage, le parchemin monte de
## quelques points en apparaissant.

signal chosen(action: String)
## Fermeture terminée (après le fondu de sortie).
signal finished

const Ui = preload("res://scripts/ui.gd")
const Fiche = preload("res://scripts/ui_fiche.gd")
const Format = preload("res://scripts/ui_format.gd")
const Portraits = preload("res://scripts/hero_portraits.gd")
const Catalog = preload("res://scripts/army_catalog.gd")
const StoryQuests = preload("res://scripts/story_quests.gd")
const PAGE_INSET := Vector2(16, 20)
const PICTURE_HEIGHT := 230.0
const APPEAR := 0.32
const RISE := 18.0
const SHADE := Color("#081418d9")

## Page affichée (StoryQuests.page) : {id, key, title, hero, heading, text, quote?, reveal, buttons}.
var page: Dictionary = {}
## Vrai si la dernière apparition a glissé (mouvement permis), faux pour un simple fondu.
var last_motion := false
## Bouton pressé en attente de la réponse (vallée) : les boutons restent grisés.
var waiting := false
## Fermeture lancée (fondu de sortie) : l’écran ne reçoit plus de page.
var closing := false
var _margin: MarginContainer
var _paper: PanelContainer
var _header: HBoxContainer
var _scroll: ScrollContainer
var _body: VBoxContainer
var _actions: VBoxContainer
var _insets := Vector4i.ZERO


func _ready() -> void:
	name = "RecitQuete"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = SHADE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin = MarginContainer.new()
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_margin)
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_paper = Ui.panel(Ui.parchment(18, 14))
	_paper.name = "Parchemin"
	Fiche.grain_paper(_paper)
	_paper.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_margin.add_child(_paper)
	var content := Ui.stack(10)
	_paper.add_child(content)
	_header = Fiche.header("", "", Fiche.ACADEMY, _later)
	Fiche.bind_header(_header, Color("#57414b"))
	content.add_child(_header)
	_scroll = ScrollContainer.new()
	_scroll.name = "DefilementRecit"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	content.add_child(_scroll)
	_body = Ui.stack(9)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body)
	content.add_child(Fiche.rule())
	_actions = Ui.stack(8)
	_actions.name = "ActionsRecit"
	content.add_child(_actions)
	resized.connect(_queue_fit)
	_paper.minimum_size_changed.connect(_queue_fit)
	_body.minimum_size_changed.connect(_queue_fit)
	_fit_margins()
	if not page.is_empty():
		_fill()


func fit_safe_area(insets: Vector4i) -> void:
	_insets = insets
	if is_instance_valid(_margin):
		_fit_margins()


func _fit_margins() -> void:
	_margin.add_theme_constant_override("margin_left", _insets.x + int(PAGE_INSET.x))
	_margin.add_theme_constant_override("margin_right", _insets.z + int(PAGE_INSET.x))
	_margin.add_theme_constant_override("margin_top", _insets.y + int(PAGE_INSET.y))
	_margin.add_theme_constant_override("margin_bottom", _insets.w + int(PAGE_INSET.y))


## Montre une page (première ouverture ou page suivante, sans refermer l’écran).
func present(next: Dictionary) -> void:
	var fresh := page.is_empty() or not visible
	page = next
	waiting = false
	if not is_node_ready():
		return
	_fill()
	show()
	if fresh:
		_appear()


func _fill() -> void:
	var title := _header.find_child("Titre", true, false) as Label
	var note := _header.find_child("Contexte", true, false) as Label
	var close := _header.get_node("Fermer") as Button
	title.text = str(page.get("title", ""))
	note.text = "Quête de l’Académie"
	note.show()
	close.accessibility_name = "Fermer le récit " + title.text
	# La page suivante arrive pendant l’appui sur un bouton de la précédente : retirer, puis libérer
	# plus tard (un bouton ne peut pas être libéré pendant son propre signal).
	for container: Container in [_body, _actions]:
		for child in container.get_children():
			container.remove_child(child)
			child.queue_free()
	var hero := str(page.get("hero", ""))
	if Catalog.HEROES.has(hero):
		var picture := Portraits.Illustration.new()
		picture.setup(hero)
		picture.name = "IllustrationRecit"
		picture.radius_points = Portraits.CORNER
		picture.fade_from = 0.72
		picture.grey = 0.0 if page.get("reveal", false) else 1.0
		picture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not page.get("reveal", false):
			# Le héros ne s’est pas encore montré : silhouette grise, sans nom.
			picture.accessibility_name = "Une silhouette dans l’ombre"
		Ui.point_layout(picture, func(points: float) -> void:
			picture.custom_minimum_size.y = PICTURE_HEIGHT / points)
		_body.add_child(picture)
	var heading := Fiche.words(str(page.get("heading", "")), "section", Fiche.GREEN)
	heading.name = "EtapeRecit"
	_body.add_child(heading)
	var text := Fiche.words(str(page.get("text", "")))
	text.name = "TexteRecit"
	_body.add_child(text)
	if page.has("quote"):
		var quote := Fiche.words("« %s »" % page["quote"], "body", Fiche.RED)
		quote.name = "Citation"
		_body.add_child(quote)
	if page.has("job"):
		var left := maxi(0, int(page["job"]["due_at"]) - _now())
		var running := Fiche.words("%s · encore %s" % [page.get("running", ""), Format.duration(left)], "caption", Fiche.SECONDARY)
		running.name = "ActionEnCours"
		_body.add_child(running)
	var buttons: Array = page.get("buttons", [])
	var choice := buttons.size() == 2 and str(buttons[1].get("action", "")) not in ["read"]
	for index in buttons.size():
		var spec: Dictionary = buttons[index]
		_add_button(spec, index == 0 or choice)
	_queue_fit()


func _add_button(spec: Dictionary, primary: bool) -> void:
	var price: Dictionary = spec.get("cost", {})
	if not price.is_empty() or int(spec.get("seconds", 0)) > 0:
		var quote := Ui.row(8)
		quote.name = "CoutRecit"
		_actions.add_child(quote)
		var lines := Ui.stack(2)
		lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		quote.add_child(lines)
		if not str(spec.get("cost_note", "")).is_empty():
			lines.add_child(Fiche.words(spec["cost_note"], "caption", Fiche.SECONDARY))
		var world = _world()
		for resource: String in price:
			var stock := floorf(float(world.resources.get(resource, 0.0))) if world != null else 0.0
			var name_text: String = world.resource_name(resource) if world != null else resource
			lines.add_child(Fiche.cost(resource, name_text, stock, price[resource]))
		quote.add_child(Fiche.duration_chip(int(spec.get("seconds", 0))))
	var button := Fiche.button(str(spec["label"]), primary)
	button.name = "Recit_" + str(spec["action"])
	button.accessibility_name = str(spec["label"])
	button.disabled = waiting
	_actions.add_child(button)
	button.pressed.connect(_press.bind(str(spec["action"])))
	var current = _world()
	if spec["action"] == StoryQuests.ACT and current != null:
		# Action impossible (herbes manquantes) : le bouton reste grisé, avec sa raison.
		var reason := StoryQuests.blocker(current, str(page.get("id", "")), StoryQuests.ACT)
		if not reason.is_empty():
			Fiche.availability(button, reason)
			var hint := Fiche.words(reason, "caption", Fiche.RED)
			hint.name = "RaisonRecit"
			_actions.add_child(hint)
	if not str(spec.get("summary", "")).is_empty():
		var summary := Fiche.words(spec["summary"], "caption", Fiche.SECONDARY)
		summary.name = "Consequences_" + str(spec["action"])
		_actions.add_child(summary)
		button.accessibility_description = spec["summary"]


func _press(action: String) -> void:
	if waiting:
		return
	waiting = true
	for button: Button in _actions.find_children("Recit_*", "Button", true, false):
		button.disabled = true
	chosen.emit(action)


## La réponse est arrivée sans nouvelle page (refus, connexion perdue) : les boutons reviennent.
func release() -> void:
	waiting = false
	if is_node_ready() and not page.is_empty():
		_fill()


func _later() -> void:
	_press("read")


func _appear() -> void:
	last_motion = Ui.Motion.has_movement() and not Ui.Motion.power_saving()
	_paper.modulate.a = 0.0
	var moving := last_motion
	Ui.Motion.Transition.run(self, &"_recit", APPEAR if moving else Ui.Motion.FADE_REDUCED * 2.0,
		func(t: float) -> void:
			_paper.modulate.a = t
			_margin.position.y = RISE * (1.0 - t) if moving and Ui.Motion.has_movement() else 0.0,
		Callable(), Tween.TRANS_CUBIC if moving else Tween.TRANS_LINEAR)


## Ferme l’écran (fondu court), puis le retire : l’écran suivant (arrivée d’un héros) peut s’ouvrir.
func close() -> void:
	if closing:
		return
	closing = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Ui.Motion.Transition.run(self, &"_recit", 0.16 if Ui.Motion.has_movement() else Ui.Motion.FADE_REDUCED,
		func(t: float) -> void: modulate.a = 1.0 - t,
		func() -> void:
			var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
			if is_instance_valid(focused) and is_ancestor_of(focused):
				focused.release_focus()
			hide()
			finished.emit()
			queue_free())


func is_open() -> bool:
	return is_inside_tree() and visible and not closing and not page.is_empty()


## Ajuste la hauteur du récit au plus une fois par image : la barre de défilement qui apparaît resserre
## le texte, qui change de hauteur ; un ajustement immédiat pourrait se relancer sans fin.
func _queue_fit() -> void:
	set_process(true)


func _process(_delta: float) -> void:
	set_process(false)
	_fit()


func _fit() -> void:
	if not is_inside_tree() or not visible:
		return
	var fixed := _paper.get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y
	var available := size.y - _insets.y - _insets.w - PAGE_INSET.y * 2.0 - fixed
	var height := roundf(clampf(_body.get_combined_minimum_size().y, 0.0, maxf(available, 0.0)))
	if absf(height - _scroll.custom_minimum_size.y) >= 1.0:
		_scroll.custom_minimum_size.y = height


func _world():
	var game := get_parent()
	return game.get("world") if game != null else null


func _now() -> int:
	var world = _world()
	return int(world.now) if world != null else 0


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_later()
