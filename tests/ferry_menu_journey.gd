extends SceneTree

const Routes = preload("res://scripts/services/map_routes.gd")
const Evidence = preload("res://tests/test_support.gd")
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(passed: bool, description: String) -> void:
	print("PASS " if passed else "FAIL ", description)
	if not passed:
		failures.append(description)

func wait_map(id: String) -> Node:
	var deadline := Time.get_ticks_msec() + 45000
	while Time.get_ticks_msec() < deadline:
		if is_instance_valid(current_scene) and current_scene.scene_file_path == Routes.scene(id):
			if is_instance_valid(current_scene.bunny) and not current_scene.preparing:
				return current_scene
		await process_frame
	check(false, "Reached "+id)
	return null

func interact_at_dock(city: Node) -> void:
	var arrival: Array = Routes.arrival(city.map_id)
	city.bunny.position = Vector3(arrival[0], arrival[1], arrival[2])
	city.bunny.velocity = Vector3.ZERO
	city.bunny.reset_physics_interpolation()
	for i in 8: await physics_frame
	city.update_target()
	check(city.current_target == "boat", "Dock offers boarding on "+city.map_id)
	city.interact()

func test_load_retry() -> void:
	var file := ProjectSettings.localize_path(Evidence.output_dir().path_join("retry_%d.tscn"%Time.get_ticks_usec()))
	var fixture := FileAccess.open(file,FileAccess.WRITE)
	fixture.store_string('[gd_scene format=3]\n[ext_resource type="PackedScene" path="missing_ferry_fixture.tscn" id="1"]\n[node name="Pier" instance=ExtResource("1")]\n')
	fixture.close()
	const Ferry = preload("res://scripts/valley/boat_travel.gd")
	var failed := await Ferry.load_crossing_scene(self,file)
	check(failed==null,"Incomplete scene returns a failed ticket load")
	fixture = FileAccess.open(file,FileAccess.WRITE)
	fixture.store_string('[gd_scene format=3]\n[node name="Pier" type="Node"]\n')
	fixture.close()
	var restored := await Ferry.load_crossing_scene(self,file)
	check(restored!=null,"Repaired scene loads on the next attempt in the same game")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))

func run() -> void:
	if not OS.get_cmdline_user_args().has("--test"):
		quit(2)
		return
	await test_load_retry()
	var session := preload("res://scripts/services/session.gd").new()
	session.name = "Session"
	root.add_child(session)
	session.create_character("海城船票验收","bunny","scarf_green")
	session.settings.background_throttle = false
	session.settings.reduce_motion = true
	session.settings.sound = false
	session.state().player_position = Routes.arrival("city")
	var coins: int = session.state().coins
	change_scene_to_file(Routes.scene("city"))
	var city := await wait_map("city")
	if city == null: quit(1); return
	await interact_at_dock(city)
	# Keep the project’s normal canvas scaling for the Retina fullscreen dimensions.
	root.size = Vector2i(3024,1890)
	for i in 12: await process_frame
	check(root.get_visible_rect().encloses(city.hud.modal.get_global_rect()), "Ticket window fits the native 3024×1890 surface with project scaling")
	for window_size in [Vector2i(1440,900), Vector2i(1280,720), Vector2i(640,480), Vector2i(480,320), Vector2i(1280,800)]:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = window_size
		for i in 12: await process_frame
		var modal: Control = city.hud.modal
		var frame := modal.get_global_rect()
		var bounds := root.get_visible_rect()
		check(bounds.encloses(frame), "Ticket window fits %s, actual %s inside %s"%[window_size, frame, bounds])
		var scroll := modal.find_child("FerryRoutes",true,false) as ScrollContainer
		if not scroll:
			check(false,"Destinations can scroll without displacing the title and back button")
			continue
		if window_size == Vector2i(480,320):
			scroll.scroll_vertical = 0
			var wheel := InputEventMouseButton.new()
			wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
			wheel.pressed = true
			wheel.position = scroll.get_global_rect().get_center()
			wheel.global_position = wheel.position
			root.push_input(wheel,true)
			wheel.pressed = false
			root.push_input(wheel,true)
			await process_frame
			check(scroll.scroll_vertical>0,"Mouse wheel scrolls the narrow ticket list")
		var back: Button = city.hud.content.get_child(0).get_child(-1)
		check(bounds.encloses(back.get_global_rect()),"Back button stays visible at "+str(window_size))
		for id in Routes.IDS:
			if id == "city": continue
			var button := modal.find_child("Travel_"+id,true,false) as Button
			if not is_instance_valid(button):
				check(false,"Missing ticket for "+id)
				continue
			if window_size.x < 700:
				button.grab_focus()
				for i in 4: await process_frame
			check(scroll.get_global_rect().encloses(button.get_global_rect()), "Ticket for %s reachable at %s"%[id,window_size])
		if window_size == Vector2i(1280,800):
			RenderingServer.force_draw()
			root.get_texture().get_image().save_png(Evidence.output_dir().path_join("乘船选目的地.png"))
	var ticket := city.hud.modal.find_child("Travel_aegean", true, false) as Button
	if not ticket or ticket.disabled: check(false,"Can purchase Aegean ticket"); quit(1); return
	var point := ticket.get_global_rect().get_center()
	var hover := InputEventMouseMotion.new()
	hover.position = point
	hover.global_position = point
	root.push_input(hover,true)
	for down in [true,false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = point
		click.global_position = point
		click.pressed = down
		root.push_input(click,true)
		await process_frame
	var island := await wait_map("aegean")
	if island == null: quit(1); return
	check(session.state().coins == coins-10, "Ticket clicked with the mouse charges exactly once")
	await interact_at_dock(island)
	var returned := await wait_map("city")
	check(returned != null and session.state().coins == coins-10, "Return ferry is free")
	if is_instance_valid(returned):
		while root.has_node("FerryCrossing"): await process_frame
		returned.navigation.stop_for_departure()
		returned.queue_free()
		for i in 3: await process_frame
	session.queue_free()
	await create_timer(.3).timeout
	print("FERRY_MENU_JOURNEY failures=",failures)
	quit(0 if failures.is_empty() else 1)
