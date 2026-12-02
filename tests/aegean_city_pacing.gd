extends SceneTree
## Real Metal/Vulkan frames across boarding, landing and walking into the town.
const Routes = preload("res://scripts/services/map_routes.gd")
const Land = preload("res://scripts/aegean/layout.gd")
const Evidence = preload("res://tests/test_support.gd")
var session: Node
var stage := "crossing"
var previous_tick := 0
var samples := {"crossing": [], "quay": [], "street": []}
var failure := false

func _initialize() -> void:
	run.call_deferred()

func frame_drawn() -> void:
	var now := Time.get_ticks_usec()
	if previous_tick:
		var elapsed:=(now-previous_tick)/1000.0
		samples[stage].append(elapsed)
		if elapsed>100.:
			var actor:Node3D=current_scene.get("bunny") if is_instance_valid(current_scene) else null
			print("AEGEAN_LONG_FRAME stage=",stage," frame=",samples[stage].size()," ms=",elapsed,
				" position=",actor.global_position if is_instance_valid(actor) else null,
				" draw_calls=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				" physics_ms=",Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.)
	previous_tick = now

func ready_map(id: String) -> Node:
	var deadline := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < deadline:
		if is_instance_valid(current_scene) and current_scene.scene_file_path == Routes.scene(id):
			if is_instance_valid(current_scene.camera) and not current_scene.preparing:
				return current_scene
		await process_frame
	push_error("City did not become playable: "+id)
	return null

func run() -> void:
	if DisplayServer.get_name()=="headless" or not OS.get_cmdline_user_args().has("--warmup-test"):
		push_error("Run aegean_city_pacing through tools/dev.py with a rendering device.")
		quit(2)
		return
	root.size=Vector2i(1280,800)
	session=preload("res://scripts/services/session.gd").new()
	session.name="Session"
	root.add_child(session)
	session.create_character("海港帧测","bunny","scarf_green")
	session.settings.background_throttle=false
	session.settings.render_quality="balanced"
	session.settings.sound=false
	session.set_testing_time(18,38)
	session.state().player_position=Routes.arrival("city")
	Engine.max_fps=60
	change_scene_to_file(Routes.scene("city"))
	var town:Node=await ready_map("city")
	if not town:quit(1);return
	var quay:Vector2=Routes.dock("city")
	town.bunny.position=Vector3(quay.x,.26,quay.y)
	town.bunny.velocity=Vector3.ZERO
	town.bunny.reset_physics_interpolation()
	for i in 20:await physics_frame
	town.update_target()
	town.interact()
	for i in 3:await process_frame
	var passage:Button=town.hud.modal.find_child("Travel_aegean",true,false)
	if not passage or passage.disabled:
		push_error("Unable to buy the ticket at the dock.");quit(1);return
	RenderingServer.frame_post_draw.connect(frame_drawn)
	passage.pressed.emit()
	var island:Node=await ready_map("aegean")
	if not island:quit(1);return
	stage="quay"
	for i in 120:await RenderingServer.frame_post_draw
	stage="street"
	var way:=Land.harbour_walk()
	for i in range(1,way.size()):
		var target:=Vector2(way[i].x,way[i].z)
		var arrived:=false
		Input.action_press("move_up")
		for tick in 520:
			var offset:=target-Vector2(island.bunny.position.x,island.bunny.position.z)
			if offset.length()<.8:
				arrived=true
				break
			island.yaw=atan2(-offset.x,-offset.y)
			await physics_frame
		Input.action_release("move_up")
		if not arrived:
			push_error("Harbour street blocked at "+str(target));failure=true;break
	RenderingServer.frame_post_draw.disconnect(frame_drawn)
	var report={"adapter":RenderingServer.get_video_adapter_name(),"viewport":str(root.size),"quality":"balanced"}
	var max_active:=OS.get_environment("TUTU_MAX_ACTIVE_FRAME_MS").to_float()
	for label:String in samples:
		var frames:Array=samples[label]
		if frames.is_empty():failure=true;continue
		frames.sort()
		var count:=frames.size()
		report[label]={"frames":count,"p50_ms":frames[floori(count*.50)],"p95_ms":frames[ceili(count*.95)-1],"max_ms":frames[-1],"over_100ms":frames.filter(func(ms):return ms>100.).size()}
		if max_active>0. and label!="crossing" and frames[-1]>max_active:failure=true
	print("AEGEAN_CITY_PACING ",JSON.stringify(report))
	var file:=FileAccess.open(Evidence.output_dir().path_join("frames.json"),FileAccess.WRITE)
	if file:file.store_string(JSON.stringify(report,"  "))
	quit(1 if failure else 0)
