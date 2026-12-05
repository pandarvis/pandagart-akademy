extends "res://scripts/screens/screen.gd"
## Quêtes scénarisées (story_quests.gd) dans l’interface : écran de récit à chaque nouvelle étape, carte
## de la quête dans la fiche de l’Académie (bouton d’action, coût, durée, progression) et section « Quêtes
## en cours » de la Chronique. Les ordres passent par context.submit_order : en vallée, le serveur calcule.

const StoryQuests = preload("res://scripts/story_quests.gd")
const Story = preload("res://scripts/screens/quest_story.gd")
const Portraits = preload("res://scripts/hero_portraits.gd")
const Format = preload("res://scripts/ui_format.gd")

## Écran de récit ouvert, s’il y en a un.
var story: Story
## Récits refermés pendant la session (« Plus tard », ×) : ils ne se rouvrent pas d’eux-mêmes, même si
## l’ordre de lecture n’a pas pu partir (vallée hors ligne).
var _dismissed := {}
## Page ouverte à la main (« Relire le récit ») : elle reste ouverte jusqu’à un bouton.
var _manual := false
## Partie observée au dernier rendu.
var _known_world := 0


## Ouvre le récit à lire, s’il y en a un, ou suit la page affichée. Appelé après chaque rendu.
## Comme la scène d’arrivée des héros, la première observation d’une partie (chargement, passage en
## vallée) mémorise le récit en attente sans l’ouvrir : la fiche de l’Académie propose de le lire.
func watch() -> void:
	if game_world == null:
		return
	var next := StoryQuests.story(game_world)
	var world_id := game_world.get_instance_id()
	if world_id != _known_world:
		_known_world = world_id
		_dismissed.clear()
		if story_open():
			story.close()
		if not next.is_empty():
			_dismissed[next["key"]] = true
		return
	if story_open():
		if not next.is_empty() and next["key"] != story.page.get("key"):
			# Étape suivante (action immédiate, choix fait) : le récit enchaîne sans se refermer.
			_manual = false
			story.present(next)
		elif story.waiting:
			if next.is_empty():
				# Action longue lancée : la fiche de l’Académie suit la progression.
				story.close()
			elif not context._remote_order_pending:
				# Ordre refusé ou perdu : la même page attend un autre choix.
				story.release()
		return
	if next.is_empty() or _dismissed.has(next["key"]) or not _can_interrupt():
		return
	open_page(next, false)


## Une autre scène occupe l’écran : le récit attend.
func _can_interrupt() -> bool:
	if context.demo_city or is_instance_valid(context.heroes.arrival) or is_instance_valid(context.heroes._hero_gallery):
		return false
	var report: Control = context.chronicle.report_view
	return not (is_instance_valid(report) and report.visible)


func story_open() -> bool:
	return is_instance_valid(story) and story.is_open()


## Ouvre une page de récit ; manual : relecture demandée depuis la fiche ou la Chronique.
func open_page(page: Dictionary, manual := true) -> void:
	if page.is_empty():
		return
	_manual = manual
	if not is_instance_valid(story) or story.closing:
		story = Story.new()
		story.fit_safe_area(context.safe_insets)
		story.chosen.connect(_chosen)
		story.finished.connect(_story_closed)
		context.add_child(story)
	story.present(page)


## Relit l’étape actuelle d’une quête (ou sa fin).
func reread(id: String) -> void:
	open_page(StoryQuests.page(game_world, id), true)


func fit_safe_area() -> void:
	if is_instance_valid(story):
		story.fit_safe_area(context.safe_insets)


func _chosen(action: String) -> void:
	var page: Dictionary = story.page
	var order := [StoryQuests.COMMAND, String(page["id"]), action]
	if action == StoryQuests.READ:
		_dismissed[page["key"]] = true
		story.close()
		if _manual and _already_read(page):
			return
	context.submit_order(order)


## La page relue est déjà marquée comme lue : rien à envoyer.
func _already_read(page: Dictionary) -> bool:
	var quest := StoryQuests.state(String(page["id"]), game_world)
	var mark := StoryQuests.ENDING if quest.get("status") == "done" else str(quest.get("step", ""))
	return str(quest.get("read", "")) == mark or not StoryQuests.job(game_world, String(page["id"])).is_empty()


func _story_closed() -> void:
	_manual = false
	if is_instance_valid(context) and context.is_inside_tree() and not context.is_queued_for_deletion():
		# Une arrivée de héros attendait la fin du récit (Agathe engagée).
		context.heroes._present_next_arrival()


# --- Fiche de l’Académie ------------------------------------------------------------------------------

## Carte de chaque quête en cours dans la fiche de l’Académie (onglet Bâtiment).
func academy_card(body: VBoxContainer) -> void:
	for row: Dictionary in StoryQuests.journal(game_world):
		_card(body, row)


func _card(body: VBoxContainer, row: Dictionary) -> void:
	var id: String = row["id"]
	var card := Ui.panel(Ui.box(Color(Fiche.RED, 0.07), Fiche.RED, 7, 12, 9))
	card.name = "Quete_" + id
	body.add_child(card)
	var lines := Ui.stack(5)
	card.add_child(lines)
	var top := Ui.row(9)
	lines.add_child(top)
	var portrait := Portraits.icon(row["hero"], 40)
	portrait.name = "PortraitQuete"
	Portraits.set_grey(portrait, 0.0 if row["reveal"] else 1.0)
	top.add_child(portrait)
	var titles := Ui.stack(0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(titles)
	titles.add_child(Fiche.words("Quête · " + String(row["title"]), "section", Fiche.RED))
	titles.add_child(Fiche.words(row["step_title"], "caption", Fiche.SECONDARY))
	lines.add_child(Fiche.words(row["text"], "caption"))
	var todo := Fiche.words(row["todo"], "caption", Fiche.GREEN)
	todo.name = "ConsigneQuete"
	lines.add_child(todo)
	if row.has("job"):
		var running: Dictionary = row["job"]
		var start := int(running["started_at"])
		var end := int(running["due_at"])
		var block := Fiche.progress(row["running"], game_world.now - start, end - start, Format.duration(end - game_world.now))
		block.name = "ProgressionQuete"
		lines.add_child(block)
		var remaining := block.find_child("Valeur", true, false) as Label
		var bar := block.get_node("Jauge") as ProgressBar
		context.live_updates.append(func() -> void:
			if not is_instance_valid(bar):
				return
			var left := maxi(0, end - game_world.now)
			remaining.text = Format.duration(left)
			bar.value = clampf(game_world.now - start, 0, bar.max_value)
			todo.text = "%s : encore %s." % [row["running"], Format.duration(left)])
	elif row.has("action"):
		_action_row(lines, row)
	elif row.has("choices"):
		var decide := Fiche.button("Décider", true)
		decide.name = "QueteChoix"
		decide.size_flags_horizontal = Control.SIZE_SHRINK_END
		lines.add_child(decide)
		decide.pressed.connect(reread.bind(id))
	var unread: bool = StoryQuests.story(game_world).get("id") == id
	var again := Fiche.link("Lire le récit" if unread else "Relire le récit", reread.bind(id))
	again.name = "RelireQuete"
	lines.add_child(again)


## Coût, durée et bouton de l’action de l’étape (« Ouvrir l’enquête », « Fouiller la loge »).
func _action_row(lines: VBoxContainer, row: Dictionary) -> void:
	var id: String = row["id"]
	var price: Dictionary = row["cost"]
	var costs := {}
	for resource: String in price:
		var line := Fiche.cost(resource, game_world.resource_name(resource), floorf(game_world.resources.get(resource, 0.0)), price[resource])
		lines.add_child(line)
		costs[resource] = line
	var command := Ui.row(8)
	lines.add_child(command)
	command.add_child(Fiche.duration_chip(int(row["seconds"])))
	var order := [StoryQuests.COMMAND, id, StoryQuests.ACT]
	var button := Fiche.button(row["action"], true)
	button.name = "QueteAction"
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.set_meta("guide_order", order)
	command.add_child(button)
	button.pressed.connect(context.submit_order.bind(order))
	var hint := Fiche.words("", "caption", Fiche.RED)
	lines.add_child(hint)
	var update := func() -> void:
		if not is_instance_valid(button):
			return
		for resource: String in costs:
			Fiche.update_cost(costs[resource], resource, floorf(game_world.resources.get(resource, 0.0)), price[resource])
		var reason: String = context.shell.action_reason(order, func() -> String:
			return StoryQuests.blocker(game_world, id, StoryQuests.ACT))
		var missing := Format.missing_cost(price, game_world.resources)
		if not missing.is_empty() and reason in ["", "Ressources insuffisantes."]:
			reason = "Il manque " + Format.cost_shortage(missing)
		Fiche.availability(button, reason)
		hint.text = reason
		hint.visible = not reason.is_empty()
	update.call()
	context.live_updates.append(update)


# --- Chronique ----------------------------------------------------------------------------------------

## Section « Quêtes en cours » de la Chronique : étape actuelle et ce qu’il faut faire.
func chronicle_section(parent: VBoxContainer) -> void:
	var rows := StoryQuests.journal(game_world)
	if rows.is_empty():
		return
	parent.add_child(Fiche.chapter("Quêtes en cours", Fiche.RED))
	var section := Ui.stack(8)
	section.name = "QuetesEnCours"
	parent.add_child(section)
	for row: Dictionary in rows:
		var line := Ui.row(10)
		line.name = "QueteChronique_" + String(row["id"])
		section.add_child(line)
		var portrait := Portraits.icon(row["hero"], 44)
		Portraits.set_grey(portrait, 0.0 if row["reveal"] else 1.0)
		line.add_child(portrait)
		var text := Ui.stack(2)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(text)
		text.add_child(Fiche.words(row["title"], "section"))
		text.add_child(Fiche.words("Étape · " + String(row["step_title"]), "caption", Fiche.SECONDARY))
		var todo := Fiche.words(row["todo"], "caption", Fiche.GREEN)
		todo.name = "ConsigneQuete"
		text.add_child(todo)
		if row.has("job"):
			var end := int(row["job"]["due_at"])
			var running := String(row["running"])
			context.live_updates.append(func() -> void:
				if is_instance_valid(todo):
					todo.text = "%s : encore %s." % [running, Format.duration(maxi(0, end - game_world.now))])
		var visit := action_button(line, "Voir", context.city.visit_site.bind("academie"), false, true)
		visit.name = "VoirQuete"
		visit.accessibility_name = "Voir la quête « %s » dans la fiche de l’Académie" % row["title"]
		visit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
