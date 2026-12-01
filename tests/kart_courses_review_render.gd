extends "res://tests/kart_coast_review.gd"
## One warmed, full-lap replay per course. The timed pass takes one wall-clock
## sample per rendered frame. Capture images outside the timed pass with render counters disabled.
const IDS := preload("res://scripts/kart/courses.gd").IDS
const STATIONS := [0.04,0.23,0.43,0.64,0.86]
const COURSE_FRAMES := 300
const Routes = preload("res://scripts/services/map_routes.gd")
const Racers = preload("res://scripts/kart/city_racers.gd")

func run() -> void:
	if not OS.get_cmdline_user_args().has("--test") or DisplayServer.get_name()=="headless":
		push_error("Use the background GPU test runner with a disposable session.")
		quit(1)
		return
	var course := OS.get_environment("TUTU_KART_COURSE")
	if course not in IDS:
		push_error("Set TUTU_KART_COURSE to a supported course ID.")
		quit(1)
		return
	root.size=Vector2i(1280,800)
	output=Evidence.output_dir()
	session=Session.new()
	session.name="Session"
	session.test_mode=true
	root.add_child(session)
	session.create_character("巡回试车手","bunny","scarf_red")
	session.settings.sound=false
	session.settings.background_throttle=false
	session.apply_audio_settings()
	session.state().time=1800.
	Engine.max_fps=60
	var variant := OS.get_environment("TUTU_KART_LAYOUT")
	var layout := variant.to_int()
	if not variant.is_empty() and (not variant.is_valid_int() or layout < 0 or layout > 3):
		push_error("TUTU_KART_LAYOUT must be 0, 1, 2 or 3.")
		quit(1)
		return
	var origin:="city" if course=="coast" else course
	session.state().map_id=origin
	session.state().player_position=Routes.arrival(origin)
	var world:Node=load(Routes.scene(origin)).instantiate()
	root.add_child(world)
	current_scene=world
	var deadline:=Time.get_ticks_msec()+90000
	while (world.preparing or world.npcs.size()<3) and Time.get_ticks_msec()<deadline:await process_frame
	var grid:=Racers.roster(world)
	if grid.size()<3:
		push_error("Too few residents in the benchmark source world.")
		quit(1)
		return
	current_scene=null
	world.queue_free()
	await process_frame
	await process_frame
	seed(20261201)
	session.set_meta("kart_ticket",{"origin_map":origin,"course":course,"layout":layout,"residents":grid})
	race=load("res://scenes/kart_race.tscn").instantiate()
	root.add_child(race)
	current_scene=race
	race.set_physics_process(false)
	if race.model.track.id!=course or race.model.track.layout!=layout or not make_full_lap():
		push_error("Selected course did not produce a complete replay: "+course)
		quit(1)
		return
	if OS.get_environment("TUTU_KART_REFLECTION_ONLY")=="1" and course=="icefield":
		for period:String in ["day","night"]:
			session.state().time=1800. if period=="day" else 3450.
			session.time_adjusted.emit()
			await inspect_ice(period)
		await finish_render()
		return
	if OS.get_environment("TUTU_KART_FIRST_LOOK")=="1":
		var fraction:=.43 if not OS.has_environment("TUTU_KART_PREVIEW_FRACTION") else clampf(OS.get_environment("TUTU_KART_PREVIEW_FRACTION").to_float(),0.,1.)
		var preview:=roundi(fraction*(COURSE_FRAMES-1))
		for frame in 36:
			apply_sample(preview)
			await RenderingServer.frame_post_draw
		save_frame("first-look")
		session.state().time=3450.
		session.time_adjusted.emit()
		for frame in 36:
			apply_sample(preview)
			await RenderingServer.frame_post_draw
		save_frame("first-look-night")
		await finish_render()
		return
	if OS.get_environment("TUTU_KART_NO_HEADLAMP")=="1":
		for view in race.views.values():
			if is_instance_valid(view.headlamp):
				view.headlamp.hide()
				view.headlamp=null
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,false)
	summary={"course":course,"layout":layout,"title":race.model.track.title,"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),
		"drivers":race.model.cars.values().map(func(driver):return [driver.name,driver.species]),"size":str(root.size),"drawable_size":str(DisplayServer.window_get_size()),"msaa":root.msaa_3d,"scale":root.scaling_3d_scale,"fps_cap":Engine.max_fps,"samples":COURSE_FRAMES}
	for period:String in ["day","night"]:
		var requested:=OS.get_environment("TUTU_KART_PERIOD")
		if not requested.is_empty() and period!=requested:continue
		session.state().time=1800. if period=="day" else 3450.
		session.time_adjusted.emit()
		if OS.get_environment("TUTU_KART_QUICK_SHOTS")!="1":
			for i in COURSE_FRAMES:
				apply_sample(i)
				await RenderingServer.frame_post_draw
			var intervals:Array[float]=[]
			intervals.resize(COURSE_FRAMES)
			var previous:=Time.get_ticks_usec()
			for i in COURSE_FRAMES:
				apply_sample(i)
				await RenderingServer.frame_post_draw
				var now:=Time.get_ticks_usec()
				intervals[i]=(now-previous)*.001
				previous=now
			var slowest:=intervals.find(intervals.max())
			var car:Dictionary=replay[slowest].cars[race.self_id]
			var stats:=distribution(intervals)
			stats["over_100ms"]=intervals.filter(func(ms):return ms>100.).size()
			summary[period]={"wall_ms":stats,"raw_ms":intervals,"slowest_track_m":car.s}
			var budget:=OS.get_environment("TUTU_KART_MAX_FRAME_MS").to_float()
			if budget>0. and intervals[slowest]>budget:
				failed=true
				print("KART_FRAME_BUDGET_EXCEEDED ",course," ",period," at ",car.s," m: ",intervals[slowest]," ms (budget ",budget," ms)")
			print("KART_COURSE_TIMING ",course," ",period," ",JSON.stringify(summary[period].wall_ms))
		if OS.get_environment("TUTU_KART_TIMING_ONLY")=="1":continue
		for station:float in STATIONS:
			var index:=roundi(station*(COURSE_FRAMES-1))
			for i in 26:
				apply_sample(index)
				race.hud.flash_time=0.
				await RenderingServer.frame_post_draw
			var image:=root.get_texture().get_image()
			var label:="%02d"%roundi(station*100.)
			if image!=null:reading(image,period,label)
			if image==null or image.save_png(output.path_join("%s-%s.png"%[period,label]))!=OK:failed=true
		# Capture the start gantry exactly as the live camera passes beneath it.
		for i in 20:
			apply_sample((COURSE_FRAMES-6+i)%COURSE_FRAMES)
			race.hud.flash_time=0.
			await RenderingServer.frame_post_draw
			if i in [3,6,10]:save_frame("%s-moving-gantry-%02d"%[period,i])
		if course=="icefield":await inspect_ice(period)
	if OS.get_environment("TUTU_KART_TIMING_ONLY")!="1":await review_ceremony()
	summary["pixel_samples"]=readings
	var file:=FileAccess.open(output.path_join("course-timing.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(summary,"  "))
	file.close()
	print("KART_COURSE_RENDER_RESULT ",course," ","FAIL" if failed else "PASS")
	await finish_render()

func finish_render() -> void:
	for player in root.find_children("*","AudioStreamPlayer",true,false):player.stop()
	race.queue_free()
	await process_frame
	session.queue_free()
	await process_frame
	var deadline:=Time.get_ticks_msec()+250
	while Time.get_ticks_msec()<deadline:await process_frame
	quit(1 if failed else 0)

func make_full_lap() -> bool:
	var model=race.model
	var index:=0
	for step in 11000:
		var driver:Dictionary=model.cars[race.self_id]
		model.tick(1./60.,{race.self_id:model.bot_input(driver)})
		if model.phase!="racing":continue
		var threshold:float=model.track.length*index/COURSE_FRAMES
		if driver.progress>=threshold:
			replay.append({"cars":model.cars.duplicate(true),"clock":model.clock})
			index+=1
			if index==COURSE_FRAMES:return true
	return false



func save_frame(label:String) -> void:
	var image:=root.get_texture().get_image()
	if image==null or image.save_png(output.path_join(label+".png"))!=OK:failed=true

func review_ceremony() -> void:
	apply_sample(COURSE_FRAMES-1)
	var model=race.model
	for tick in 18000:
		if model.phase=="results":break
		model.tick(1./60.,{race.self_id:model.bot_input(model.cars[race.self_id])})
	if model.phase!="results":
		failed=true
		return
	for i in 120:
		if is_instance_valid(race.podium):break
		await RenderingServer.frame_post_draw
	if not is_instance_valid(race.podium) or race.podium.actors.size()!=3:
		failed=true
		return
	for period:String in ["day","night"]:
		session.state().time=1800. if period=="day" else 3450.
		session.time_adjusted.emit()
		race.podium.age=0.
		var next:=0
		var times:=[.75,1.9,3.2,5.65]
		while next<times.size():
			await RenderingServer.frame_post_draw
			if race.podium.age>=times[next]:
				save_frame("%s-podium-%d"%[period,next])
				next+=1


func inspect_ice(period:String) -> void:
	var capture:=race.find_child("IceMirror",true,false) as SubViewport
	if capture==null:
		failed=true
		push_error("Ice mirror viewport is missing")
		return
	var reflection:=capture.get_parent()
	var index:=roundi(.365*(COURSE_FRAMES-1))
	for frame in 30:
		apply_sample(index)
		await RenderingServer.frame_post_draw
	race.set_process(false)
	var old_camera:Transform3D=race.camera.global_transform
	var old_fov:float=race.camera.fov
	var old_running:bool=session.active
	session.active=false
	for subject:String in ["road","lake","lakeside"]:
		if subject!="road":
			race.camera.global_position=Vector3(63.,1.58,26.) if subject=="lake" else Vector3(66.,1.82,2.)
			race.camera.look_at(Vector3(35.,3.3,-35.) if subject=="lake" else Vector3(20.,3.85,-11.))
			race.camera.fov=48.
			race.hud.hide()
		reflection.set_process(true)
		for frame in 18:await RenderingServer.frame_post_draw
		reflection.set_process(false)
		var captured:=capture.get_texture().get_image()
		var expected_width:=mini(1280,roundi(root.size.x*root.scaling_3d_scale))
		if captured==null or captured.get_width()!=expected_width:
			failed=true
			push_error("Ice mirror did not match the balanced 3D render width on "+subject)
		if captured!=null:captured.save_png(output.path_join("%s-%s-mirror-source.png"%[period,subject]))
		var with_mirror:=root.get_texture().get_image()
		with_mirror.save_png(output.path_join("%s-%s-mirror-on.png"%[period,subject]))
		for mat in reflection.materials:mat.set_shader_parameter("reflection_ready",false)
		for frame in 3:await RenderingServer.frame_post_draw
		var without_mirror:=root.get_texture().get_image()
		without_mirror.save_png(output.path_join("%s-%s-mirror-off.png"%[period,subject]))
		var changed:=0
		var total:=0
		var sum:=0.
		for y in range(roundi(with_mirror.get_height()*.53),roundi(with_mirror.get_height()*.89),3):
			for x in range(roundi(with_mirror.get_width()*.18),roundi(with_mirror.get_width()*.82),3):
				var a:=with_mirror.get_pixel(x,y)
				var b:=without_mirror.get_pixel(x,y)
				var d:=maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b)))
				total+=1
				sum+=d
				if d>.025:changed+=1
		var result:={"changed_percent":100.*changed/maxi(total,1),"mean_max_channel_delta":sum/maxi(total,1),"source_size":str(capture.size)}
		if result.changed_percent<.5:
			failed=true
			push_error("No visible reflection in the ice sample at "+period+" "+subject)
		summary[period+"-"+subject+"-mirror"]=result
		print("KART_ICE_MIRROR ",period," ",subject," ",JSON.stringify(result))
	reflection.set_process(true)
	race.camera.global_transform=old_camera
	race.camera.fov=old_fov
	race.hud.show()
	race.set_process(true)
	session.active=old_running
