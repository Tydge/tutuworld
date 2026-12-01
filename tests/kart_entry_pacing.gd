extends "res://tests/kart_playtest.gd"
## Measure the real marshal-to-grid transition, including every loading frame.
const Registration=preload("res://scripts/kart/registration.gd")
const Routes=preload("res://scripts/services/map_routes.gd")
var intervals:=PackedFloat32Array()
var last_draw:=0
var last_stage:="报名"
var slowest_stage:=""
var slowest_ms:=0.

func record_draw() -> void:
	var now:=Time.get_ticks_usec()
	var elapsed:=(now-last_draw)*.001
	intervals.append(elapsed)
	if elapsed>slowest_ms:
		slowest_ms=elapsed
		slowest_stage=last_stage
	var cover:=root.get_node_or_null("KartLoading")
	last_stage=cover.detail.text if cover and is_instance_valid(cover.detail) else "发车区"
	last_draw=now

func run() -> void:
	if not OS.get_cmdline_user_args().has("--test") or DisplayServer.get_name()=="headless":
		push_error("Measure actual GPU frames with a disposable race character.")
		quit(1)
		return
	var course:=OS.get_environment("TUTU_KART_COURSE")
	if course=="":course="icefield"
	if course not in preload("res://scripts/kart/courses.gd").IDS:
		push_error("Unknown course: "+course)
		quit(1)
		return
	var origin:="city" if course=="coast" else course
	screenshots=Evidence.output_dir()
	root.size=Vector2i(1280,800)
	session=preload("res://scripts/services/session.gd").new()
	session.name="Session"
	session.save_path=screenshots.path_join("entry-world.json")
	root.add_child(session)
	session.create_character("报名试车手","bunny","scarf_red")
	session.settings.background_throttle=false
	session.settings.render_quality="balanced"
	session.state().map_id=origin
	session.set_player_position(Registration.location(origin)+Vector3(0,.1,1.6))
	session.set_testing_time(22,0)
	change_scene_to_file(Routes.scene(origin))
	await scene_changed
	var world:=current_scene
	var deadline:=Time.get_ticks_msec()+90000
	while world.preparing and Time.get_ticks_msec()<deadline:await process_frame
	world.bunny.position=world.target_position("kart_marshal")+Vector3(0,.15,1.6)
	world.bunny.velocity=Vector3.ZERO
	world.bunny.reset_physics_interpolation()
	for tick in 12:await physics_frame
	world.update_target()
	key(KEY_E,true)
	for tick in 2:await physics_frame
	key(KEY_E,false)
	var button:=await wait_button(world,"开始比赛")
	if not check(is_instance_valid(button),"Registration opens while the map is playable"):
		await finish()
		return
	session.test_mode=false
	button.grab_focus()
	var started:=Time.get_ticks_usec()
	last_draw=started
	RenderingServer.frame_post_draw.connect(record_draw)
	key(KEY_ENTER,true)
	await physics_frame
	key(KEY_ENTER,false)
	deadline=Time.get_ticks_msec()+90000
	while Time.get_ticks_msec()<deadline:
		var active:=current_scene
		if is_instance_valid(active) and active.scene_file_path==RACE and active.initialized and not root.has_node("KartLoading"):break
		await process_frame
	await RenderingServer.frame_post_draw
	RenderingServer.frame_post_draw.disconnect(record_draw)
	var ready:bool=is_instance_valid(current_scene) and current_scene.scene_file_path==RACE and current_scene.initialized and not root.has_node("KartLoading")
	check(ready,"The race becomes visible and ready to drive")
	var limit:=250.
	if OS.has_environment("TUTU_KART_MAX_FRAME_MS"):limit=OS.get_environment("TUTU_KART_MAX_FRAME_MS").to_float()
	var report:={"course":course,"drawable":str(DisplayServer.window_get_size()),"elapsed_ms":(last_draw-started)*.001,
		"slowest_ms":slowest_ms,"stage":slowest_stage,"budget_ms":limit,"frames":Array(intervals)}
	var file:=FileAccess.open(screenshots.path_join("entry-timing.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(report))
	file.close()
	print("KART_ENTRY_TIMING ",course," total_ms=",report.elapsed_ms," longest_ms=",slowest_ms," stage=",slowest_stage," frames=",intervals.size())
	check(limit>0. and intervals.size()>1 and slowest_ms<=limit,"Every loading frame is within the selected wall-clock budget")
	await finish()

