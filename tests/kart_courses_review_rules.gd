extends "res://tests/kart_playtest.gd"
## Select all courses through the marshal. Drive the production heat in fixed ticks,
## then exercise the live results controls without using the player's saved character.
const IDS := preload("res://scripts/kart/courses.gd").IDS
const STEP := 1./60.
const ResidentDriver=preload("res://scripts/city/npc_driver.gd")
const Routes=preload("res://scripts/services/map_routes.gd")
const Titles=preload("res://scripts/kart/courses.gd")
var local_people:Dictionary={}
var line_shapes:Dictionary={}
var line_stats:Dictionary={}
var grids:Dictionary={}

func run() -> void:
	if not OS.get_cmdline_user_args().has("--test"):
		quit(1)
		return
	screenshots=Evidence.output_dir()
	root.size=Vector2i(1280,800)
	session=preload("res://scripts/services/session.gd").new()
	session.name="Session"
	session.save_path=screenshots.path_join("world.json")
	root.add_child(session)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"),true)
	session.settings.sound=false
	session.settings.background_throttle=false
	session.create_character("四岛验收车手","bunny","scarf_red")
	session.state().build_layout=preload("res://scripts/building/templates.gd").two_storey()
	for course:String in IDS:
		var origin:="city" if course=="coast" else course
		var path:=Routes.scene(origin)
		session.state().time=12.*150.
		session.state().map_id=origin
		session.state().player_position=Routes.arrival(origin)
		change_scene_to_file(path)
		var city:=await ready_world(path)
		if not check(is_instance_valid(city),"Loads original "+origin+" world"):break
		if course=="coast":
			var cover:=preload("res://scripts/kart/loading_screen.gd").new()
			root.add_child(cover)
			cover.open("正在前往赛道")
			city.preparing=true
			session.set_meta("kart_ticket",{"course":course})
			var missing:Array[String]=[screenshots.path_join("missing-kart-resource.res")]
			await cover.transfer(city,RACE,missing,true)
			check(current_scene==city and not city.preparing and not session.has_meta("kart_ticket"),"A missing track releases registration and allows an immediate retry")
			await process_frame
		local_people=people_in(city)
		if not check(local_people.size()>=3,"Original "+origin+" has enough residents to race"):break
		var race:=await register_course(city,course)
		if not check(is_instance_valid(race),"Local marshal starts "+course):break
		race.set_physics_process(false)
		if not check(race.model.track.id==course and session.state().map_id==origin,"Ticket opens this world's course and retains its origin"):break
		await check_course_music(course)
		grids.clear()
		for draw in 7:
			check_grid(race,course)
			if grids.size()>1:break
			seed(20261201+IDS.find(course)*97+draw)
			var previous_layout: int = race.model.track.layout
			race.restart()
			await scene_changed
			race = await await_scene(RACE)
			race.set_physics_process(false)
			check(race.model.track.layout != previous_layout, "Next heat draws a different local circuit")
		check(grids.size()>1,"Restart randomly redraws the "+origin+" grid")
		if course=="coast":
			await check_audio_controls(race)
			race = current_scene
			race.set_physics_process(false)
		check_route(race,course)
		check_finish_clearance(race,course)
		var clock_start:float=session.state().time
		for frame in 35:await physics_frame
		check(session.state().time>clock_start,"World clock advances during "+course)
		var model=race.model
		# A controlled field makes the waiting UI reachable even when all three
		# randomized opponents happened to draw expert pace in this run.
		for driver in model.cars.values():
			if driver.bot and driver.has("skill"):driver.skill=.03
		if not check(await drive_first(race), "Driver finishes three laps before third place on "+course):
			break
		session.save_game()
		check(session.character_entry_scene()==RACE,"Reopening this character leads to the saved heat on "+course)
		var saved:Dictionary=session.get_meta("kart_ticket",{})
		check(saved.get("snapshot",{}).get("cars",{}).get(race.self_id,{}).get("lap")==3,"The recovery ticket retains the finishing lap on "+course)
		if session.has_meta("kart_ticket"):session.remove_meta("kart_ticket")
		if not await choose_return(race,course):break
		if course!="jade":
			drive_field(model,race.self_id)
			session.settings.sound=course=="coast"
			race._process(.3)
			await process_frame
			check(is_instance_valid(race.podium) and race.podium.actors.size()==3,"Three ranked podium actors on "+course)
			check(not race.hud.leave_confirm.is_visible_in_tree(),"A running ceremony clears the early departure prompt")
			if course=="coast":
				check(race.effects.crowd.playing,"Podium entrance starts the crowd recording")
				session.settings.sound=false
				race._process(.05)
				check(not race.effects.crowd.playing,"Disabling sound silences the podium crowd")
			var back:=await wait_button(race,"返回")
			if not check(is_instance_valid(back),"Return is immediately available after the ceremony"):break
			back.pressed.emit()
		else:
			# Keep the authority model to verify the remaining drivers can finish
			# while the actual local view returns from the confirmation.
			drive_field(model,race.self_id)
		var finished:=true
		for c in model.cars.values():finished=finished and c.finished>=0. and c.lap==3
		check(finished and model.phase=="results","All four finish all three laps on "+course)
		line_stats[course].winning_s=model.cars[model.order()[0]].finished
		line_stats[course].last_s=model.cars[model.order().back()].finished
		city=await ready_world(path)
		if not check(is_instance_valid(city) and session.state().map_id==origin,"Exit returns to original "+origin+" world"):break
		var island_tracks: Array = session.background_music.playlist(origin, session.state().time, false)
		check(await wait_for_music(island_tracks), "Returning to " + origin + " restores its time-of-day music")
		check(session.character_entry_scene()==path,"An intentional exit clears the race checkpoint on "+course)
		check(city.bunny.position.distance_to(city.target_position("kart_marshal"))<4.5,"Return restores the starting marshal location")
		if course in ["coast","valley","icefield"]:
			await check_returned_residents(city,course)
		var returned:=people_in(city)
		check(returned.size()==local_people.size() and local_people.keys().all(func(id):return returned.has(id) and returned[id].name==local_people[id].name and returned[id].species==local_people[id].species),"All original residents remain in "+origin+" after racing")
	print("KART_COURSES_ROUTE ",JSON.stringify(line_stats))
	print("KART_COURSES_RULES_RESULT ","PASS" if failures==0 else "FAIL"," ",failures)
	await finish()

func check_returned_residents(city:Node,course:String) -> void:
	var start:Dictionary={}
	var headings:Dictionary={}
	for resident in city.npcs:
		for child in resident.get_children():
			if child is ResidentDriver:
				start[resident.name]=resident.position
				headings[roundi(rad_to_deg(resident.visual_heading())/10.)]=true
	check(headings.size()>=2,"Returning "+course+" residents have individual headings before their first path")
	var walkers:Dictionary={}
	for frame in 240:
		await physics_frame
		for id in start:
			var actor:CharacterBody3D=city.targets[id].node
			var displacement:Vector3=actor.position-start[id]
			if actor.walking and Vector2(displacement.x,displacement.z).length()>.25:walkers[id]=true
		if walkers.size()==start.size():break
	check(not walkers.is_empty() and walkers.size()==start.size(),"All returning "+course+" walkers move within four seconds")
	if course=="coast":await check_resident_faces_player(city,"Passerby0")
	if course=="icefield":
		await check_resident_faces_player(city,"SnowCat")
		await check_resident_faces_player(city,"SnowBaker")

func check_resident_faces_player(city:Node, id:String) -> void:
	var resident:CharacterBody3D=city.targets[id].node
	var heading:float=resident.visual_heading()
	for turn in [PI*.5,-PI*.5,PI]:
		var near:=resident.position+Vector3(sin(heading+turn)*1.6,.03,cos(heading+turn)*1.6)
		if not city.can_walk(near):continue
		city.bunny.position=near
		city.bunny.velocity=Vector3.ZERO
		city.bunny.reset_physics_interpolation()
		city.update_target()
		if city.current_target==id:break
	check(city.current_target==id,"Returning player can select "+id+" at their side")
	city.interact()
	for frame in 35:await physics_frame
	var toward:Vector3=city.bunny.position-resident.position
	check(city.talking_npc==id and absf(angle_difference(resident.visual_heading(),atan2(toward.x,toward.z)))<.15,id+" faces the player during conversation after returning")
	city.end_dialogue()

func ready_world(path:String) -> Node:
	var city:=await await_scene(path)
	if not is_instance_valid(city):return null
	var deadline:=Time.get_ticks_msec()+90000
	# A player can register as soon as the island accepts input, while NPC paths are still building.
	while city.preparing:
		if Time.get_ticks_msec()>deadline:return null
		await process_frame
	return city

func people_in(world:Node) -> Dictionary:
	var people:Dictionary={}
	for actor in world.npcs:
		var id:=str(actor.name)
		var target:Dictionary=world.targets.get(id,{})
		if target.has("name"):
			people[id]={"name":target.name,"species":actor.rig_profile.species_id,"equipment":actor.get_meta("equipment",{}).duplicate(true)}
	return people

func register_course(world:Node,course:String) -> Node:
	if not check(world.targets.has("kart_marshal"),"Original world exposes a local marshal"):return null
	var attempts:=[]
	for offset:Vector2 in [Vector2(0,1.45),Vector2(1.2,0),Vector2(-1.2,0),Vector2(0,-1.1)]:
		world.bunny.position=world.target_position("kart_marshal")+Vector3(offset.x,.15,offset.y)
		world.bunny.velocity=Vector3.ZERO
		world.bunny.reset_physics_interpolation()
		for i in 12:await physics_frame
		world.update_target()
		attempts.append([world.current_target,str(world.bunny.position)])
		if world.current_target=="kart_marshal":break
	print("KART_APPROACH ",course," ",attempts)
	if not check(world.current_target=="kart_marshal","Player can reach and target the local marshal"):return null
	key(KEY_E,true)
	await physics_frame
	key(KEY_E,false)
	var button:=await wait_button(world,"开始比赛")
	if not check(is_instance_valid(button) and str(button.name)=="KartRegister","Interaction opens the course register"):return null
	var titled:=false
	for label:Label in world.find_children("*","Label",true,false):
		if label.is_visible_in_tree() and Titles.title_for(course,0) in label.text:titled=true
	check(titled and world.find_child("KartCourse",true,false)==null,"Registration advertises the local course alone")
	button.pressed.emit()
	return await await_scene(RACE)

func check_grid(race:Node,course:String) -> void:
	var names:Array=[]
	var unique:Dictionary={}
	var matching:=true
	for id in race.model.cars:
		var c:Dictionary=race.model.cars[id]
		if not c.bot:continue
		names.append(c.name)
		unique[c.name]=true
		var actual:Dictionary=local_people.get(c.get("npc",""),{})
		matching=matching and actual.get("name")==c.name and actual.get("species")==c.species
		if not actual.is_empty():
			var look:Dictionary=race.driver_look(id)
			for slot in actual.equipment:
				if look.get("equipment",{}).get(slot,"")!=actual.equipment[slot]:matching=false
			matching=matching and is_instance_valid(race.views[id].rider)
	grids[str(names)]=true
	check(names.size()==3 and unique.size()==3 and matching,"Three distinct local NPC names, species and outfits on "+course)

func check_finish_clearance(race:Node,course:String) -> void:
	var parked:Array[Vector3]=[]
	var clear:=true
	var line:Vector2=race.model.track.at_distance(0.)
	for id in race.model.cars:
		var original:Dictionary=race.model.cars[id]
		var finisher:=original.duplicate()
		finisher.p=line
		finisher.s=0.
		finisher.finished=60.
		var view:Node3D=race.views[id]
		view.present(finisher,0.,true,63.)
		for spot in parked:clear=clear and view.position.distance_to(spot)>3.
		clear=clear and Vector2(view.position.x,view.position.z).distance_to(line)>10. and finisher.p==line
		parked.append(view.position)
		view.present(original,0.,true)
	check(clear,"Finished karts clear the timing line and park separately on "+course)

func wait_for_music(tracks: Array) -> bool:
	var music: Node = session.background_music
	var deadline := Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < deadline:
		if music.current_track in tracks and music.fade_elapsed == music.FADE_SECONDS:
			return music.voices[music.leading].playing
		await process_frame
	return false

func check_course_music(course: String) -> void:
	var track := "kart_coast" if course=="aegean" else "kart_" + course
	if not check(await wait_for_music([track]), "Starts the assigned race music on " + course):
		return
	var music: Node = session.background_music
	var player: AudioStreamPlayer = music.voices[music.leading]
	check(player.bus == "Music", "Race music uses the player's music settings on " + course)
	var capture := AudioEffectCapture.new()
	var bus := AudioServer.get_bus_index("Music")
	AudioServer.add_bus_effect(bus, capture)
	# The audio driver mixes in real time even when physics uses accelerated fixed ticks.
	player.seek(10.0)
	var audible := false
	var sample_deadline := Time.get_ticks_msec() + 3000
	while not audible and Time.get_ticks_msec() < sample_deadline:
		await process_frame
		for sample in capture.get_buffer(capture.get_frames_available()):
			if sample.length_squared() > 0.0000001:
				audible = true
				break
	AudioServer.remove_bus_effect(bus, AudioServer.get_bus_effect_count(bus) - 1)
	check(audible, "The mixer produces race music samples on " + course)
	player.play(player.stream.get_length() - 2.0)
	var deadline := Time.get_ticks_msec() + 6000
	while music.voices[music.leading] == player and Time.get_ticks_msec() < deadline:
		await process_frame
	check(music.voices[music.leading] != player and player.playing and music.current_track == track,
		"Course music overlaps its next loop on " + course)

func check_audio_controls(race:Node) -> void:
	var model=race.model
	var car:Dictionary=model.cars[race.self_id]
	var effects=race.effects
	session.settings.sound=true
	model.phase="racing"
	car.speed=19.
	model.drive(car,model.GAS|model.LEFT|model.DRIFT,STEP)
	race._process(.08)
	check(car.drifting and effects.skid.playing and effects.skid.stream.loop,"Production drift triggers the looping skid audio")
	car.tanks=1
	model.drive(car,model.GAS|model.BOOST,STEP)
	race._process(.1)
	check(car.boost_kind=="nitro" and effects.boost.playing,"Production nitro input triggers acceleration audio")
	check(effects.skid.stream.get_length()>.10 and effects.boost.stream.get_length()>.10 and effects.crowd.stream.get_length()>.5,"All three imported recordings decode")
	race.restart()
	await scene_changed
	race = await await_scene(RACE)
	check(not is_instance_valid(effects) and not race.effects.skid.playing and not race.effects.boost.playing and not race.effects.crowd.playing,"Restart clears audio from the previous heat")
	session.settings.sound=false

func check_route(race:Node,course:String) -> void:
	var track=race.model.track
	var angles:Array[float]=[]
	var samples:=48
	var inside:=true
	var bounds:=Rect2(Vector2.ZERO,race.hud.map.size)
	for i in samples:
		var a:float=track.length*float(i)/samples
		var b:float=track.length*float(i+1)/samples
		angles.append(angle_difference(track.tangent_at(a).angle(),track.tangent_at(b).angle()))
		inside=inside and bounds.has_point(race.hud.map.xy(track.at_distance(a)))
	for previous in line_shapes:
		var closest:=INF
		var other:Array=line_shapes[previous]
		for shift in samples:
			var error:=0.
			for i in samples:
				error+=absf(angles[i]-float(other[(i+shift)%samples]))
			closest=minf(closest,error/samples)
		check(closest>.035,course+" has a distinct sequence of bends from "+str(previous))
	line_shapes[course]=angles
	line_stats[course]={"metres":snappedf(track.length,.1)}
	check(inside,"Every part of "+course+" fits its minimap")
	check(track.at_distance(0.).distance_to(track.at_distance(track.length))<.01,"Continuous start/finish seam on "+course)

func drive_first(race:Node) -> bool:
	var model=race.model
	for i in 18000:
		var car:Dictionary=model.cars[race.self_id]
		# Keep a staggered field to exercise the between-finishers result buttons on any drawn route.
		var driver_input: int = model.bot_input(car)
		car.skill = 1.0
		for peer in model.cars.values():
			if peer.bot and i < 180 and model.phase == "racing":peer.speed = 0.
		model.tick(STEP,{race.self_id:driver_input})
		if car.finished>=0.:
			var finishers:=0
			for peer in model.cars.values():
				if peer.finished>=0.:finishers+=1
			return car.lap==3 and finishers<3
		if model.phase=="results":return false
		if i%90==0:await process_frame
	return false

func drive_field(model,owner:String) -> void:
	for tick in 18000:
		if model.phase=="results":return
		model.tick(STEP,{owner:0})

func choose_return(race:Node,course:String) -> bool:
	race._process(.05)
	var back:=await wait_button(race,"返回")
	if not check(is_instance_valid(back),"Finisher can choose return while other cars keep racing"):return false
	if course=="coast":
		await process_frame
		await process_frame
		var point:=back.get_global_rect().get_center()
		var order_:Array=race.model.order()
		# Two trailing cars change places while the player is holding Return.
		var tail=order_.pop_back()
		order_.insert(order_.size()-1,tail)
		for down in [true,false]:
			var click:=InputEventMouseButton.new()
			click.position=point
			click.global_position=point
			click.button_index=MOUSE_BUTTON_LEFT
			click.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
			click.pressed=down
			root.push_input(click,true)
			if down:
				if not check(back.button_pressed,"Mouse-down reaches the return button"):return false
				race.hud.show_finish(order_,race.model.cars[race.self_id])
				await process_frame
	else:
		back.pressed.emit()
	await process_frame
	if not check(current_scene==race and is_instance_valid(race.hud.leave_confirm) and race.hud.leave_confirm.is_visible_in_tree(),"Returning before the podium opens confirmation and preserves race"):return false
	check(Routes.title("city" if course=="coast" else course) in race.hud.leave_copy.text and "跳过" in race.hud.leave_copy.text,"Confirmation identifies the destination and skipped ceremony")
	var stay:=visible_button(race,"继续等候")
	var leave:=visible_button(race,"跳过结算并返回")
	if not check(is_instance_valid(stay) and is_instance_valid(leave),"Both waiting and skipping are offered"):return false
	stay.pressed.emit()
	await process_frame
	if not check(current_scene==race and not race.hud.leave_confirm.is_visible_in_tree(),"Cancel returns to the finish-line view"):return false
	if course in ["jade","icefield"]:
		back=await wait_button(race,"返回")
		back.pressed.emit()
		await process_frame
		leave=visible_button(race,"跳过结算并返回")
		if not check(is_instance_valid(leave),"Skip can be explicitly confirmed"):return false
		if course=="jade":leave.pressed.emit()
	return true

