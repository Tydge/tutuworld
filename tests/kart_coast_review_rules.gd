extends SceneTree
## Covers the race through its public driving, clock, scene, and celebration entry points.
## Background: Godot --headless --fixed-fps 60 --script res://tests/kart_coast_review_rules.gd -- --test
const Session=preload("res://scripts/services/session.gd")
const Race=preload("res://scenes/kart_race.tscn")
const Heat=preload("res://scripts/kart/heat.gd")
const Evidence=preload("res://tests/test_support.gd")
const STEP:=1./60.
var session:Node
var race:Node3D
var failures:=0
var measurements:Dictionary={}
var pictures:=""

func _initialize() -> void:
	call_deferred("run")

func expect(value:bool, description:String) -> void:
	if not value:failures+=1
	print("PASS " if value else "FAIL ",description)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--test"):
		quit(1)
		return
	pictures=Evidence.output_dir()
	root.size=Vector2i(1280,800)
	session=Session.new()
	session.test_mode=true
	session.name="Session"
	root.add_child(session)
	session.create_character("海岸验收车手","bunny","scarf_red")
	session.settings.sound=false
	session.settings.background_throttle=false
	session.state().time=3450.
	race=Race.instantiate()
	root.add_child(race)
	current_scene=race
	race.set_physics_process(false)
	var start_clock:float=session.state().time
	for i in 36:await physics_frame
	expect(session.state().time>start_clock+.25,"Island clock advances after entering the race at 23:00")
	expect(session.state().time<start_clock+12.,"Race preserves the island clock on entry")
	if not race.get("circuit") or not race.circuit.get("lighting"):
		expect(false,"Race has a sky and light controller")
		await finish()
		return
	var light=race.circuit.lighting
	expect(light.day<.2,"Midnight uses night lighting")
	session.state().time=1800.
	session.time_adjusted.emit()
	for i in 100:await physics_frame
	expect(light.day>.8,"The same race reacts to the island clock changing to noon")
	# Verify actual impact detection and pose of three production species.
	for id in race.model.cars:
		var c:Dictionary=race.model.cars[id]
		var v:Node3D=race.views[id]
		if not v.get("rider"):
			expect(false,"Karts expose the visible rider")
			break
		check_pose(c,v)
	# Restore the grid. Let the normal race model determine order and finish times.
	await next_heat()
	race.set_physics_process(false)
	session.state().time=3450.
	session.time_adjusted.emit()
	await complete_heat(false)
	session.settings.reduce_motion=true
	session.state().time=1800.
	session.time_adjusted.emit()
	await next_heat()
	await complete_heat(true)
	await finish()

func next_heat() -> void:
	race.restart()
	await scene_changed
	race = current_scene
	while not race.initialized:await process_frame
	race.set_physics_process(false)

func relative_head(view:Node3D) -> Vector3:
	var relative:Transform3D=view.chassis.global_transform.affine_inverse()*view.rider.head.global_transform
	return relative.basis.orthonormalized().get_euler()

func check_pose(car:Dictionary, view:Node3D) -> void:
	var baseline:Dictionary=car.duplicate(true)
	car.speed=20.
	car.steer=0.
	for i in 80:view.present(car,1./60.,true)
	var neutral:=relative_head(view)
	car.steer=-1.
	for i in 35:view.present(car,1./60.)
	var left:=angle_difference(neutral.y,relative_head(view).y)
	car.steer=1.
	for i in 35:view.present(car,1./60.)
	var right:=angle_difference(neutral.y,relative_head(view).y)
	expect(left>deg_to_rad(1.) and right<-deg_to_rad(1.),
		str(car.species)+" looks in opposite directions when steering left and right")
	# A counter-steered slide should still differ from an ordinary straight run.
	car.steer=0.
	car.turn=1
	car.drifting=true
	for i in 35:view.present(car,STEP)
	var drift:=angle_difference(neutral.y,relative_head(view).y)
	expect(drift<-deg_to_rad(1.),str(car.species)+" holds the turn through a drift")
	car.drifting=false
	car.prev=Heat.BRAKE
	for i in 70:view.present(car,STEP)
	var braking:=angle_difference(neutral.x,relative_head(view).x)
	car.prev=0
	car.boost=.9
	for i in 70:view.present(car,STEP)
	var boosting:=angle_difference(neutral.x,relative_head(view).x)
	expect(boosting*braking<0. and minf(absf(boosting),absf(braking))>deg_to_rad(1.),str(car.species)+" braking and boost pitch in opposite directions")
	car.boost=0.
	for i in 70:view.present(car,STEP)
	var track=race.model.track
	var s:=40.
	var axis:Vector2=track.tangent_at(s)
	var outward:=axis.orthogonal()
	car.p=track.at_distance(s)+outward*7.42
	car.s=s
	car.heading=outward.angle()
	car.course=car.heading
	car.speed=23.
	var hit_before:int=car.get("hit_seq",0)
	var low:=0.
	var high:=0.
	var touched:=false
	for i in 45:
		if not touched:race.model.drive(car,Heat.GAS,1./60.)
		if int(car.get("hit_seq",0))>hit_before:touched=true
		view.present(car,1./60.)
		var pitch:=angle_difference(neutral.x,relative_head(view).x)
		if touched:
			low=minf(low,pitch)
			high=maxf(high,pitch)
	for i in 120:view.present(car,1./60.)
	var rest:=absf(angle_difference(neutral.x,relative_head(view).x))
	expect(touched,str(car.species)+" actual front-rail collision reaches the rider")
	expect(maxf(absf(low),absf(high))>deg_to_rad(2.) and minf(absf(low),absf(high))>deg_to_rad(.12),
		str(car.species)+" head pitches and rebounds after contact")
	expect(rest<maxf(absf(low),absf(high))*.5,str(car.species)+" head settles after one impact")
	measurements[car.species]={"left_deg":rad_to_deg(left),"right_deg":rad_to_deg(right),"drift_deg":rad_to_deg(drift),"brake_deg":rad_to_deg(braking),"boost_deg":rad_to_deg(boosting),"pitch_min_deg":rad_to_deg(low),"pitch_max_deg":rad_to_deg(high),"settled_deg":rad_to_deg(rest)}
	car.merge(baseline,true)

func complete_heat(reduced:bool) -> void:
	var h=race.model
	var clock_before:float=session.state().time
	for frame in 18000:
		var own:Dictionary=h.cars[race.self_id]
		h.tick(STEP,{race.self_id:h.bot_input(own)})
		if h.phase=="results":break
		if frame%60==0:await process_frame
	await process_frame
	expect(h.phase=="results" and h.cars.values().all(func(c):return c.finished>=0 and c.lap==Heat.LAPS),"All four drivers finish three laps")
	expect(session.state().time>clock_before,"Island time continues through the finish")
	for i in 90:
		if is_instance_valid(race.get("podium")):break
		await physics_frame
	var podium=race.get("podium")
	if not is_instance_valid(podium):
		expect(false,"Completed race opens its podium")
		return
	var actors:Array=podium.actors
	expect(actors.size()==3,"Exactly three finishers celebrate on the podium")
	if actors.size()!=3:return
	var order:Array=h.order()
	var heights:Array[float]=[]
	for i in actors.size():
		var actor=actors[i]
		heights.append(actor.global_position.y)
		expect(actor.get_meta("driver_id")==order[i] and actor.rig_profile.species_id==h.cars[order[i]].species,"Species at place %d matches the finisher"%(i+1))
	expect(heights[0]>heights[1] and heights[1]>=heights[2],"Podium height follows result order")
	var gestures:={}
	var arms:Array[Vector3]=[]
	var max_arm_rotation:Array[float]=[]
	var cam_start:Vector3=race.camera.global_position
	var cam_previous:=cam_start
	var largest_camera_step:=0.
	var largest_camera_distance:=0.
	var settled:Vector3
	var stable_camera_drift:=0.
	var end_rect:Rect2=root.get_visible_rect()
	var head_pixels:Array=[]
	var ear_meshes:Array[MeshInstance3D]=[]
	for actor in actors:
		for ear in actor.ears:
			for child in ear.find_children("*","MeshInstance3D",true,false):
				if child.is_visible_in_tree() and child.mesh:ear_meshes.append(child)
	var numbers:Array[Label3D]=[]
	for node in podium.get_children():
		if node is Label3D and node.text in ["1","2","3"]:numbers.append(node)
	expect(not ear_meshes.is_empty() and numbers.size()==3,"Rendered ear meshes and all podium numerals are present")
	var min_ear_margin:=INF
	var min_number_margin:=INF
	var worst_ear_age:=0.
	var worst_number: Dictionary={}
	var captured_approach:=false
	for actor in actors:
		arms.append(actor.left_arm.rotation)
		max_arm_rotation.append(0.)
	for frame in 660:
		await physics_frame
		if frame%3==0:
			for ear_mesh in ear_meshes:
				var ear_top:=project_bounds(ear_mesh).position.y-end_rect.position.y
				if ear_top<min_ear_margin:
					min_ear_margin=ear_top
					worst_ear_age=podium.age
			var result_panel:Rect2=race.hud.results.get_global_rect()
			for numeral in numbers:
				var number_bottom:=project_bounds(numeral).end.y
				var margin:=result_panel.position.y-number_bottom
				if margin<min_number_margin:
					min_number_margin=margin
					worst_number={"age":podium.age,"place":numeral.text,"panel_y":result_panel.position.y,"glyph_bottom_y":number_bottom,"curtain_alpha":race.hud.curtain.color.a}
		for i in actors.size():
			var actor=actors[i]
			if actor.emote!="":gestures[actor.emote]=true
			max_arm_rotation[i]=maxf(max_arm_rotation[i],arms[i].distance_to(actor.left_arm.rotation))
		var camera_pos:Vector3=race.camera.global_position
		largest_camera_step=maxf(largest_camera_step,camera_pos.distance_to(cam_previous))
		largest_camera_distance=maxf(largest_camera_distance,camera_pos.distance_to(cam_start))
		cam_previous=camera_pos
		if frame==360:settled=camera_pos
		if frame>360:stable_camera_drift=maxf(stable_camera_drift,camera_pos.distance_to(settled))
		if frame==78:
			await photo("podium-day-reduced-cheer" if reduced else "podium-night-cheer")
		if not reduced and not captured_approach and podium.age>=3.10:
			captured_approach=true
			await photo("podium-night-approach")
		if frame==530 and not reduced:await photo("podium-night-laugh")
	for i in actors.size():
		var point:Vector3=actors[i].head.global_position
		var uv:Vector2=race.camera.unproject_position(point)
		head_pixels.append(str(uv))
		expect(not race.camera.is_position_behind(point) and end_rect.grow(-12.).has_point(uv),"Podium head %d fits inside camera framing"%(i+1))
		var feet:Vector2=race.camera.unproject_position(actors[i].global_position)
		var results_rect:Rect2=race.hud.results.get_global_rect()
		expect(not results_rect.has_point(uv) and not results_rect.has_point(feet),"Result panel leaves both head and feet visible at place %d"%(i+1))
	expect(min_ear_margin>=end_rect.size.y*.02,"Animated ear outlines keep at least 2% viewport headroom through both emotes")
	expect(min_number_margin>=end_rect.size.y*.01,"All three podium numerals remain clear of the finish panel through the dolly")
	expect(stable_camera_drift<.015,"Group portrait holds steady at the end of the ceremony move")
	expect(gestures.has("cheer") and gestures.has("laugh"),"Celebration uses the existing cheer and laugh actions")
	if reduced:
		expect(largest_camera_distance<.015,"Reduced-motion ceremony keeps a fixed camera")
	else:
		expect(max_arm_rotation[0]>.15,"The winner visibly animates on the podium")
		expect(largest_camera_distance>.07 and largest_camera_step<.85,"Ceremony camera moves smoothly without settling jumps")
	var label:="podium-day-reduced" if reduced else "podium-night"
	measurements[label]={"heights":heights,"gestures":gestures.keys(),"finishers":order,"camera_step_m":largest_camera_step,"camera_travel_m":largest_camera_distance,"settled_drift_m":stable_camera_drift,"ear_top_margin_px":min_ear_margin,"ear_margin_age_s":worst_ear_age,"number_panel_gap_px":min_number_margin,"worst_number":worst_number,"head_pixels":head_pixels,"max_arm_delta_rad":max_arm_rotation}
	await photo(label)

func project_bounds(instance:VisualInstance3D) -> Rect2:
	var box:=instance.get_aabb()
	var result:=Rect2()
	for corner in 8:
		var pixel:Vector2=race.camera.unproject_position(instance.to_global(box.get_endpoint(corner)))
		if corner==0:result.position=pixel
		else:result=result.expand(pixel)
	return result

func photo(name_:String) -> void:
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	expect(img!=null and img.save_png(pictures.path_join(name_+".png"))==OK,"Capture "+name_)

func finish() -> void:
	print("KART_COAST_RULES_DETAILS ",JSON.stringify(measurements))
	race.queue_free()
	session.queue_free()
	await process_frame
	var until:=Time.get_ticks_msec()+200
	while Time.get_ticks_msec()<until:await process_frame
	print("KART_COAST_RULES_RESULT ", "PASS" if failures==0 else "FAIL", " failures=",failures)
	quit(0 if failures==0 else 1)
