extends SceneTree
## Recette ciblée du prototype, sans accès à une sauvegarde.
const City = preload("res://ville/prototype.gd")
const Plan = preload("res://ville/plan.gd")
const World = preload("res://scripts/world.gd")
var city: City
var failures := PackedStringArray()

func _initialize() -> void:
	AudioServer.set_bus_mute(0,true)
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func click(p: Vector2) -> void:
	for down: bool in [true,false]:
		var e:=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=p
		e.global_position=p
		e.pressed=down
		root.push_input(e,true)

func touch(finger: int, p: Vector2, down: bool) -> void:
	var e:=InputEventScreenTouch.new()
	e.index=finger
	e.position=p
	e.pressed=down
	root.push_input(e,true)

func drag(finger: int, p: Vector2, movement: Vector2) -> void:
	var e:=InputEventScreenDrag.new()
	e.index=finger
	e.position=p
	e.relative=movement
	root.push_input(e,true)

func pan_to(target: Vector3) -> void:
	var start:=root.get_visible_rect().size*Vector2(.50,.45)
	for j in 35:
		var step:=city.camera.unproject_position(city.center)-city.camera.unproject_position(target)
		if step.length()<1: break
		step=step.limit_length(154)
		touch(0,start,true)
		drag(0,start+step,step)
		touch(0,start+step,false)

func _run() -> void:
	city=preload("res://ville/prototype.tscn").instantiate()
	root.add_child(city)
	await process_frame
	await process_frame
	for id: String in World.LOTS:
		check(Plan.SITES[id][1]==World.LOT_REQUIREMENTS[id],"Seuil "+id)
	check(city.rank==1 and city.levels.values().count(0)==14,"Fondation")
	var p:=city.camera.unproject_position(Plan.location("atelier"))
	touch(0,p,true)
	touch(0,p,false)
	check(city.chosen=="atelier","Toucher la parcelle Atelier")
	var start_id: int=city.parcel_nodes["serre"].get_instance_id()
	for target in [-1,1,2,3,4,5]:
		click(city.action.get_global_rect().get_center())
		check(city.levels.atelier==target,"Transition du chantier vers %d"%target)
	check(city.action.disabled,"Plafond du bâtiment")
	check(city.parcel_nodes.serre.get_instance_id()==start_id,"Seule la parcelle modifiée est reconstruite")
	pan_to(Plan.location("porte"))
	click(city.camera.unproject_position(Plan.location("porte")+Vector3.UP*.60))
	check(city.chosen=="porte" and city.action.disabled,"Frontière fermée")
	click(city.home_button.get_global_rect().get_center())
	check(city.width<12 and city.center.z<3,"Retour tactile au parvis")
	click(city.camera.unproject_position(Plan.ACADEMY+Vector3.UP*2))
	check(city.chosen=="academie","Sélection de l’Académie")
	for lv in range(2,6):
		click(city.action.get_global_rect().get_center())
		check(city.rank==lv,"Extension %d"%lv)
		var count:=0
		for data: Array in Plan.UNLOCK_ZONES:
			if data[0]<=lv: count+=1
		check(city.fog.get_shader_parameter("count")==count,"Clairières au niveau %d"%lv)
	click(city.tabs[1].get_global_rect().get_center())
	check(city.levels.values().count(1)==3 and city.rank==1,"Onglet trois bâtiments")
	var pos:=Vector2(185,358)
	var initial:=city.center
	touch(0,pos,true)
	drag(0,pos+Vector2(48,42),Vector2(48,42))
	touch(0,pos+Vector2(48,42),false)
	check(city.center.distance_to(initial)>.1 and city.chosen=="","Glissement sans sélection")
	if city.motion_enabled:
		var coast_start:=city.center
		var initial_speed:=city.camera_speed.length()
		city._coast(.04)
		check(city.center.distance_to(coast_start)>.001 and city.camera_speed.length()<initial_speed,"Inertie amortie au lâcher")
	var before:=city.width
	touch(0,Vector2(140,310),true)
	touch(1,Vector2(240,310),true)
	drag(1,Vector2(290,310),Vector2(50,0))
	touch(1,Vector2(290,310),false)
	touch(0,Vector2(140,310),false)
	check(city.width<before and city.chosen=="","Pincement sans sélection")
	click(city.tabs[3].get_global_rect().get_center())
	check(city.rank==5 and not city.veil.visible,"Grande cité")
	click(city.map_button.get_global_rect().get_center())
	check(city.visibility.overview and city.visibility.map_entries.size()>0,"Secteurs et LOD du plan")
	for id: String in Plan.SITES:
		var screen:=city.camera.unproject_position(Plan.location(id)+Vector3.UP*.65)
		check(root.get_visible_rect().has_point(screen) and city._pick(screen)==id,"Parcelle identifiable en vue générale : "+id)
	var marker: Button=city.map_buttons["habitations"]
	check(marker.is_visible_in_tree(),"Repère des Hauts accessible sur le plan")
	click(marker.get_global_rect().get_center())
	check(city.center.z>30 and not city.visibility.overview,"Voyage du plan vers les Hauts")
	await process_frame
	await process_frame
	var retained_streets: int=city.roads.get_child(1).get_instance_id()
	var mature_houses: int=city.scenery.borough.house_count
	check(city.census.is_visible_in_tree() and mature_houses>30,"Faubourg résidentiel visité")
	click(city.fewer_residents.get_global_rect().get_center())
	check(city.rank==5 and city.population==City.MATURE_POPULATION-32 and city.scenery.borough.house_count<mature_houses,"Variation du bâti à rang égal (%d habitants, %d maisons)"%[city.population,city.scenery.borough.house_count])
	await process_frame
	click(city.more_residents.get_global_rect().get_center())
	check(city.scenery.borough.house_count==mature_houses,"Nouvelles maisons au retour des habitants")
	check(city.roads.get_child(1).get_instance_id()==retained_streets,"Aucune reconstruction de rue au changement de densité")
	var stable_geometry: int=city.roads.get_child(0).get_instance_id()
	city.set_population(City.MATURE_POPULATION-1)
	check(city.roads.get_child(0).get_instance_id()==stable_geometry,"Géométrie conservée dans la même tranche")
	city.set_population(City.MATURE_POPULATION)
	pan_to(Vector3(38,.2,48))
	city.camera_speed=Vector3.ZERO
	var edge:=city._bounded(city.center)
	check(city.center.distance_to(edge)<2.05,"Dépassement du bord borné")
	for i in 120: city._coast(1.0/60)
	check(city.center.distance_to(edge)<.04,"Retour élastique au bord")
	click(city.home_button.get_global_rect().get_center())
	check(city.center.z<3 and city.width<12 and city.visibility.culled_count>0,"Retour de la frontière et rejet hors champ")
	check(city.population==City.MATURE_POPULATION and city.residents.travelers.size()==16,"Population et circulation de la grande cité")
	for count in [0,4,12,32,64,City.MATURE_POPULATION]:
		city.set_population(count)
		var expected:=0 if count==0 else mini(16,1+ceili(count*.25))
		check(city.residents.travelers.size()==expected,"Densité des habitants : %d"%count)
	city._overview()
	var baked_count:=city.visibility.map_entries.size()
	city.set_population(32)
	for record: Array in city.visibility.map_entries:
		if record[5]>city.built_housing_band:
			check(not record[0].visible,"Maison à venir masquée sur le plan")
	city.set_population(City.MATURE_POPULATION)
	check(city.visibility.map_entries.size()==baked_count,"Les lots du plan sont conservés au recensement")
	city._return_academy()
	city._select("futaie")
	check(city.work_button.is_visible_in_tree() and city.producing.get("futaie",false),"Fiche de production et poste actif")
	click(city.work_button.get_global_rect().get_center())
	check(not city.producing["futaie"],"Mise au repos du poste")
	click(city.work_button.get_global_rect().get_center())
	check(city.producing["futaie"],"Reprise du poste")
	city._select("academie")
	check(city.power_button.is_visible_in_tree(),"Réglage économie accessible au toucher")
	var eco_before: bool=city.power_saving
	click(city.power_button.get_global_rect().get_center())
	check(city.power_saving!=eco_before,"Interrupteur économie")
	click(city.power_button.get_global_rect().get_center())
	click(city.street_button.get_global_rect().get_center())
	check(city.chosen=="" and is_equal_approx(city.width,7.1),"Visite tactile de la rue animée")
	if city.motion_enabled and not city.power_saving:
		city._process(.05)
		var running: float=city.clock
		city.set_power_saving(true)
		city._process(.5)
		check(is_equal_approx(city.clock,running) and not city.life_running,"Horloge arrêtée en mode économie")
		city.set_power_saving(false)
		city._overview()
		city._process(.5)
		check(city.clock>running and city.landscape_running and not city.life_running,"Moulin et cultures actifs sur le plan, circulation de rue endormie")
		check(city.farmland.enabled and city.farmland.visible and city.farmland.overview,"Plantations de la périphérie présentes sur le plan")
		check(city.glasshouses.visible_stations==4,"Trois verrières et la serre jouable visibles du plan")
		var rotor_angle: float=city.farmland.rotor.rotation.z
		city._process(.34)
		check(not is_equal_approx(rotor_angle,city.farmland.rotor.rotation.z),"Ailes du moulin en mouvement sur le plan")
		city.set_power_saving(true)
		rotor_angle=city.farmland.rotor.rotation.z
		var paused_plan: float=city.clock
		city._process(.5)
		check(is_equal_approx(city.clock,paused_plan) and not city.landscape_running,"Cultures et maisons au repos en mode éco sur le plan")
		check(is_equal_approx(rotor_angle,city.farmland.rotor.rotation.z),"Pose du moulin conservée au repos")
		city.set_power_saving(false)
		city._return_academy()
		city._process(.05)
		check(city.clock>running and city.life_running,"Vie relancée au retour à la rue")
		var before_idle: float=city.clock
		var os_idle:=OS.low_processor_usage_mode
		OS.low_processor_usage_mode=true
		city._process(.5)
		check(is_equal_approx(city.clock,before_idle) and not city.residents.visible,"Repos du moteur respecté")
		OS.low_processor_usage_mode=os_idle
		city.center=Vector3(120,.2,120)
		city._place()
		check(not city.farmland.visible and city.glasshouses.visible_stations==0 and city.lit_windows.multimesh.visible_instance_count==0,"Paysage vivant hors champ écarté")
		check(city.activity.visible_stations==0,"Aucun atelier ou effet calculé hors champ")
		for actor in city.residents.travelers:
			check(not actor.node.is_visible_in_tree(),"Trajet hors champ masqué")
		city._return_academy()
		city.clock=1.0
		city._sample_life()
		check(city.activity.visible_stations>0 and city.residents.visible,"Reprise de la circulation et des effets")
	if "--mesurer-ville" in OS.get_cmdline_user_args(): city._overview()
	if "--modeles-ville" in OS.get_cmdline_user_args():
		_check_models()
	if "--mesurer-ville" in OS.get_cmdline_user_args():
		await _measure()
	print("Vérification de la cité : ", "OK" if failures.is_empty() else str(failures))
	quit(0 if failures.is_empty() else 1)

func _check_models() -> void:
	var types: Array[String] = ["academie"]
	for spec: Array in Plan.SITES.values():
		if not types.has(spec[4]): types.append(spec[4])
	for kind in types:
		var previous := 0
		for level in range(1,6):
			var item := Node3D.new()
			if kind=="academie": city.plots.academy(item,level)
			else: city.plots.plot(item,kind,level)
			city.batch.combine(item)
			var instance: MeshInstance3D=item.get_child(0)
			var triangles:=instance.mesh.get_faces().size()/3
			check(instance.mesh.get_surface_count()==1 and instance.get_active_material(0)==city.batch.finish,
				"%s %d : une surface avec le matériau partagé"%[kind,level])
			check(triangles>previous,"%s %d : ajout géométrique de niveau"%[kind,level])
			previous=triangles
			item.free()
	print("Maquettes contrôlées : %d familles × 5 niveaux"%types.size())

func _measure() -> void:
	for i in 45: await process_frame
	var samples: Array[float]=[]
	var previous:=Time.get_ticks_usec()
	for i in 300:
		await process_frame
		var now:=Time.get_ticks_usec()
		samples.append((now-previous)/1000.)
		previous=now
	samples.sort()
	print("300 intervalles stabilisés · médiane %.2f ms · P95 %.2f ms · P99 %.2f ms"%[samples[150],samples[284],samples[296]])


	city._return_academy()
	var route: Array[Vector3]=[city.center,Plan.DISTRICT_VIEWS.artisans[0],Plan.DISTRICT_VIEWS.cultures[0],Plan.DISTRICT_VIEWS.marche[0],Plan.location("hauts"),Plan.ACADEMY]
	samples.clear()
	for i in 12: await process_frame
	previous=Time.get_ticks_usec()
	var draws:=0
	var primitives:=0
	for i in 300:
		var leg:=floori(i/60.0)
		city.center=route[leg].lerp(route[leg+1],float(i%60)/59.0)
		city._place()
		await process_frame
		var now:=Time.get_ticks_usec()
		samples.append((now-previous)/1000.)
		previous=now
		draws=maxi(draws,int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		primitives=maxi(primitives,int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
	samples.sort()
	print("Défilement 300 images, cinq trajets · médiane %.2f ms · P95 %.2f ms · P99 %.2f ms · pics %d appels / %d primitives"%[samples[150],samples[284],samples[296],draws,primitives])
