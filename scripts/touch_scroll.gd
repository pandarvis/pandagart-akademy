extends ScrollContainer
## Défilement vertical d’un doigt, partout sur le contenu, avec inertie.
##
## Le glisser peut partir d’une vignette, d’un bouton, d’un panneau ou d’une illustration : les
## Controls du contenu qui arrêtaient le toucher (mouse_filter STOP) le laissent remonter jusqu’ici
## (PASS) ; ils réagissent toujours à l’appui. Un toucher qui a bougé de plus de DRAG_POINTS devient
## un défilement : les boutons sous le doigt perdent leur appui et aucun clic n’est émis.
## Le suivi du focus ne fait défiler que pour un focus venu du clavier ou de l’accessibilité : un
## appui sur une carte à moitié visible ne fait pas sauter la liste sous le doigt.
## Le double souris d’un toucher (DEVICE_ID_EMULATION) n’alimente pas le défilement natif, pour
## ne jamais défiler deux fois. La molette et la barre de défilement restent natives.

const Ui = preload("res://scripts/ui.gd")

## Distance, en points, au-delà de laquelle un toucher n’est plus un clic.
const DRAG_POINTS := 7.0
## Freinage de l’inertie : la vitesse est multipliée par exp(-FRICTION) chaque seconde.
const FRICTION := 4.2
## Vitesses de lâcher, en points par seconde : en dessous, pas d’inertie ; au-dessus, plafonnée.
const MIN_FLING_POINTS := 60.0
const MAX_FLING_POINTS := 5200.0
## Un doigt immobile plus longtemps que ce délai avant le lâcher ne lance pas d’inertie.
const REST_MSEC := 90

const NO_FINGER := -2
const MOUSE := -1

## Doigt suivi : index tactile, MOUSE pour la souris réelle, NO_FINGER sinon.
var _finger := NO_FINGER
var _dragging := false
var _start := Vector2.ZERO
var _start_scroll := 0.0
var _last_y := 0.0
var _last_usec := 0
## Vitesse du défilement, en unités du contrôle par seconde (positive : le contenu monte).
var velocity := 0.0
var _position := 0.0
var _gliding := false
var _sweep_queued := false
## Fait défiler jusqu’au Control qui reçoit le focus du clavier ou de l’accessibilité.
var follow_keyboard_focus := true


func _init() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	set_process(false)


func _enter_tree() -> void:
	# follow_focus natif suivrait aussi le focus pris à l’appui : _focus_changed le remplace.
	follow_focus = false
	get_viewport().gui_focus_changed.connect(_focus_changed)
	get_tree().node_added.connect(_node_added)
	_queue_sweep()


func _exit_tree() -> void:
	get_viewport().gui_focus_changed.disconnect(_focus_changed)
	get_tree().node_added.disconnect(_node_added)
	_finger = NO_FINGER
	_dragging = false
	stop_glide()


func is_dragging() -> bool:
	return _dragging


func is_gliding() -> bool:
	return _gliding


## Arrête l’inertie, par exemple quand le contenu est remplacé.
func stop_glide() -> void:
	_gliding = false
	velocity = 0.0
	set_process(false)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			# Les événements tactiles du même doigt sont suivis plus bas.
			if event is InputEventMouseMotion or event.button_index == MOUSE_BUTTON_LEFT:
				accept_event()
			return
		if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT:
			if event.pressed:
				stop_glide()
			return
	var finger := NO_FINGER
	var pressed := false
	var moving := false
	if event is InputEventScreenTouch:
		finger = event.index
		pressed = event.pressed
	elif event is InputEventScreenDrag:
		finger = event.index
		moving = true
	elif event is InputEventMouseButton:
		finger = MOUSE
		pressed = event.pressed
	elif event is InputEventMouseMotion:
		finger = MOUSE
		moving = true
	else:
		return
	if moving:
		if finger == _finger:
			_move(event.position)
			if _dragging:
				accept_event()
		return
	if pressed:
		if _finger == NO_FINGER:
			_begin(finger, event.position)
		return
	if finger != _finger:
		return
	var canceled: bool = event is InputEventScreenTouch and event.canceled
	var was_dragging := _dragging
	_finger = NO_FINGER
	_dragging = false
	if was_dragging:
		accept_event()
		_release(canceled)


func _begin(finger: int, at: Vector2) -> void:
	_finger = finger
	_dragging = false
	_start = at
	_last_y = at.y
	_last_usec = Time.get_ticks_usec()
	stop_glide()
	velocity = 0.0


func _move(at: Vector2) -> void:
	var y := at.y
	if not _dragging:
		if at.distance_to(_start) <= DRAG_POINTS / Ui.point_scale(self):
			return
		_start_drag(at)
	var now := Time.get_ticks_usec()
	var elapsed := float(now - _last_usec) / 1_000_000.0
	if elapsed > 0.0:
		var sample := -(y - _last_y) / elapsed
		# Lissage sur les derniers échantillons ; un échantillon après une pause compte entièrement.
		velocity = sample if elapsed > REST_MSEC / 1000.0 else lerpf(velocity, sample, 0.6)
	_last_y = y
	_last_usec = now
	_scroll_to(_start_scroll - (y - _start.y))


func _start_drag(at: Vector2) -> void:
	_dragging = true
	# Le défilement part de la position du doigt : le contenu ne saute pas du seuil.
	_start = at
	_last_y = at.y
	_start_scroll = float(scroll_vertical)
	_position = _start_scroll
	var held: Array[BaseButton] = []
	_pressed_buttons(self, held)
	propagate_notification(NOTIFICATION_SCROLL_BEGIN)
	for button in held:
		# Le relâcher ne reviendra pas à ce bouton : son dessin d’appui se relâche maintenant.
		button.button_up.emit()
	scroll_started.emit()


func _release(canceled: bool) -> void:
	var idle := Time.get_ticks_usec() - _last_usec > REST_MSEC * 1000
	var points := Ui.point_scale(self)
	var speed := clampf(velocity, -MAX_FLING_POINTS / points, MAX_FLING_POINTS / points)
	if canceled or idle or absf(speed) * points < MIN_FLING_POINTS:
		stop_glide()
		scroll_ended.emit()
		return
	velocity = speed
	_position = float(scroll_vertical)
	_gliding = true
	set_process(true)


func _process(delta: float) -> void:
	if not _gliding:
		set_process(false)
		return
	var target := _position + velocity * delta
	velocity *= exp(-FRICTION * delta)
	var limit := _scroll_limit()
	if target <= 0.0 or target >= limit or absf(velocity) * Ui.point_scale(self) < MIN_FLING_POINTS * 0.25:
		_scroll_to(clampf(target, 0.0, limit))
		stop_glide()
		scroll_ended.emit()
		return
	_scroll_to(target)


func _scroll_to(value: float) -> void:
	_position = clampf(value, 0.0, _scroll_limit())
	scroll_vertical = roundi(_position)


func _scroll_limit() -> float:
	var bar := get_v_scroll_bar()
	return maxf(0.0, bar.max_value - bar.page)


func _pressed_buttons(node: Node, found: Array[BaseButton]) -> void:
	for child in node.get_children():
		if child is BaseButton and not child.toggle_mode and child.is_pressed():
			found.append(child)
		_pressed_buttons(child, found)


func _focus_changed(control: Control) -> void:
	# Un focus pris par l’appui du doigt ne déplace pas la liste.
	if not follow_keyboard_focus or _finger != NO_FINGER or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	if control != null and is_ancestor_of(control) and is_visible_in_tree():
		ensure_control_visible(control)


func _node_added(node: Node) -> void:
	if node is Control and is_ancestor_of(node):
		_queue_sweep()


func _queue_sweep() -> void:
	if not _sweep_queued:
		_sweep_queued = true
		_let_touch_through.call_deferred()


## Les Controls du contenu qui arrêtaient le toucher le laissent remonter jusqu’au défilement.
func _let_touch_through() -> void:
	_sweep_queued = false
	if is_inside_tree():
		_pass_through(self)


func _pass_through(node: Node) -> void:
	for child in node.get_children():
		if child is Control and child.mouse_filter == Control.MOUSE_FILTER_STOP:
			child.mouse_filter = Control.MOUSE_FILTER_PASS
		_pass_through(child)
