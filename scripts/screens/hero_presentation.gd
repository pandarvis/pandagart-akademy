extends CanvasLayer
## Présentations d’un même déblocage, au rythme du joueur.

signal closed(open_gallery: bool)

const Ui = preload("res://scripts/ui.gd")
const Bubble = preload("res://scripts/screens/hero_bubble.gd")
const DIALOGUE := {
	"flamme": "Je viens du Cercle de l’Aube. Je passe la première et je compte les miens jusqu’à ce que tout le monde soit à l’abri.",
	"runes": "Je trace les remparts du Cercle de l’Aube. Je vérifie chaque rune et chaque nom sur le registre, même le mien.",
	"vie": "Je soigne les blessés du Cercle de l’Aube avec mes racines. Apprends-moi le nom d’une plante de chez toi, je saurai m’en souvenir.",
	"agathe": "Je garde les clés de l’Académie pour le Cercle de l’Aube. Je connais toutes les serrures, même celles que vous avez oubliées.",
	"givre": "Je sers le Pacte des Cendres. Je peux geler le premier qui bouge et je me souviens de chaque faveur que j’accorde.",
	"ombre": "Je travaille pour le Pacte des Cendres. Je repère la jointure faible avant de sortir ma lame.",
	"silve": "J’ai rejoint le Pacte des Cendres pour protéger les apprentis de la fonderie. Je siffle pour leur donner du courage quand ils sortent de derrière mon pavois.",
	"izel": "Je prépare les potions du Pacte des Cendres. Je goûte mes remèdes avant de les servir, et je garde pour moi les rêves qu’ils font venir.",
	"constance": "Je commande un régiment des Royaumes humains. Je connais le prénom de chaque recrue et je garde toujours un ordre de repli dans ma poche.",
	"bastien": "J’étais contremaître avant de régler les canons des Royaumes humains. Je montre le métier aux jeunes et je mange quand je sais que tout le monde a sa part.",
	"aubin": "Je tiens les comptes des Royaumes humains. Je veille au grain, et je fais payer jusqu’au papier sur lequel on me le demande.",
	"ysee": "Je porte le courrier des Royaumes humains avec ma chouette. Je veille autant sur les lettres des renvoyés que sur les plis des recteurs.",
}
const GUIDED_TIMEOUT := 8.0
const FOOTER_SPACE := 70.0

var hero_id := ""
var root: Control
var _pending: Array[String]
var _guided: bool
var _closed := false
var _insets := Vector4i.ZERO
var _bubble: Bubble
var _controls: MarginContainer
var _skip: Button
var _next: Button
var _gallery: Button
var _previous_focus: WeakRef


func _init(ids: Array[String], guided := false) -> void:
	_pending = ids
	_guided = guided
	layer = 9
	name = "ArriveeHeros"


func _ready() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null:
		_previous_focus = weakref(focused)
		focused.release_focus()
	root = Control.new()
	root.name = "Scene"
	root.theme = Ui.theme()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tap := Button.new()
	tap.flat = true
	tap.focus_mode = Control.FOCUS_NONE
	tap.accessibility_name = "Continuer la présentation"
	tap.pressed.connect(advance)
	root.add_child(tap)
	tap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_bubble = Bubble.new()
	root.add_child(_bubble)
	_bubble.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_controls = MarginContainer.new()
	_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_controls)
	_controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := Ui.stack(0)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls.add_child(column)
	_skip = _action("Passer", close)
	_skip.size_flags_horizontal = Control.SIZE_SHRINK_END
	column.add_child(_skip)
	var space := Control.new()
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(space)
	var footer := Ui.row(8)
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(footer)
	_next = _action("Suivant", advance)
	footer.add_child(_next)
	_gallery = _action("Voir les héros", close.bind(true), true)
	footer.add_child(_gallery)
	Ui.point_layout(root, _layout)
	advance()
	_next.grab_focus()
	if _guided:
		get_tree().create_timer(GUIDED_TIMEOUT, false).timeout.connect(close)


func _action(caption: String, action: Callable, primary := false) -> Button:
	var button := Ui.button(caption, primary)
	if not primary:
		Ui.button_surfaces(button, Ui.box(Color("#182a33"), Color("#51616a"), 10, 14, 4),
			Ui.box(Color("#2b424d"), Ui.GOLD, 10, 14, 4))
	button.pressed.connect(action)
	return button


func enqueue(ids: Array[String]) -> void:
	_pending.append_array(ids)
	_update_actions()


func advance() -> void:
	if _closed:
		return
	if _pending.is_empty():
		close()
		return
	hero_id = _pending.pop_front()
	_bubble.present(hero_id, DIALOGUE[hero_id])
	_update_actions()


func _update_actions() -> void:
	_gallery.visible = _pending.is_empty()
	_next.text = "Fermer" if _pending.is_empty() else "Suivant"
	_next.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if _pending.is_empty() else Control.SIZE_EXPAND_FILL
	_gallery.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var actions: Array[Button] = [_skip, _next]
	if _gallery.visible:
		actions.append(_gallery)
	for index in actions.size():
		var button := actions[index]
		button.focus_next = button.get_path_to(actions[(index + 1) % actions.size()])
		button.focus_previous = button.get_path_to(actions[posmod(index - 1, actions.size())])


func fit_safe_area(insets: Vector4i) -> void:
	_insets = insets
	if is_instance_valid(root):
		_layout(Ui.point_scale(root))


func _layout(points: float) -> void:
	var sides := roundi(22.0 / points)
	_controls.add_theme_constant_override("margin_left", _insets.x + sides)
	_controls.add_theme_constant_override("margin_right", _insets.z + sides)
	_controls.add_theme_constant_override("margin_top", _insets.y + roundi(12.0 / points))
	_controls.add_theme_constant_override("margin_bottom", _insets.w + roundi(12.0 / points))
	for button: Button in [_skip, _next, _gallery]:
		button.custom_minimum_size = Vector2(ceilf(44.0 / points), ceilf(46.0 / points))
		button.add_theme_font_size_override("font_size", roundi(15.0 / points))
	_bubble.fit_safe_area(_insets, FOOTER_SPACE)


func is_open() -> bool:
	return is_inside_tree() and not _closed


func close(open_gallery := false) -> void:
	if _closed:
		return
	_closed = true
	root.hide()
	var previous: Control = _previous_focus.get_ref() as Control if _previous_focus != null else null
	if not open_gallery and previous != null and previous.is_visible_in_tree():
		previous.grab_focus()
	queue_free()
	closed.emit(open_gallery)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
	elif event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		advance()
