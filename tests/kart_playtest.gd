extends "res://tests/two_player_world.gd"
## Drive three laps through real keyboard events and the city's registration panel.
## python3 tools/dev.py test kart_playtest --timeout 240

const Wardrobe = preload("res://tests/kart_wardrobe_fixture.gd")
const CITY := "res://scenes/city.tscn"
const RACE := "res://scenes/kart_race.tscn"
const Evidence := preload("res://tests/test_support.gd")

var session: Node
var held_keys := {}
var screenshots := ""
var trace_started := Time.get_ticks_msec()

func key(code: Key, pressed: bool) -> void:
	if bool(held_keys.get(code, false)) == pressed:
		return
	held_keys[code] = pressed
	var input := InputEventKey.new()
	input.keycode = code
	input.physical_keycode = code
	input.pressed = pressed
	Input.parse_input_event(input)
	Input.flush_buffered_events()

func release_keys() -> void:
	for code: Key in held_keys.keys():
		key(code, false)

func await_scene(path: String, timeout: int = 90000) -> Node:
	var deadline := Time.get_ticks_msec() + timeout
	while Time.get_ticks_msec() < deadline:
		if is_instance_valid(current_scene) and current_scene.scene_file_path == path and not root.has_node("KartLoading"):
			if path == CITY and (current_scene.preparing or not current_scene.navigation.ready_for_paths):
				await process_frame
				continue
			print("Scene ready ", path, " at ", (Time.get_ticks_msec() - trace_started) / 1000., " s")
			return current_scene
		await process_frame
	print("Scene timed out ", path, "; active=", current_scene.scene_file_path if is_instance_valid(current_scene) else "<none>")
	return null

func visible_button(parent: Node, part: String) -> Button:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and not button.disabled and part in button.text:
			return button
	return null

func wait_button(parent: Node, part: String) -> Button:
	var deadline := Time.get_ticks_msec() + 4000
	while is_instance_valid(parent) and Time.get_ticks_msec() < deadline:
		var result := visible_button(parent, part)
		if result != null:
			return result
		await process_frame
	return null

func shot(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image != null and image.save_png(screenshots.path_join(label + ".png")) == OK, "Capture " + label)

func open_registration(city: Node, start_text: String = "开始比赛") -> bool:
	if not check(city.targets.has("kart_marshal"), "Race marshal is present in the island"):
		return false
	city.bunny.position = city.target_position("kart_marshal") + Vector3(0, .15, 1.5)
	city.bunny.velocity = Vector3.ZERO
	city.bunny.reset_physics_interpolation()
	for tick in 12:
		await physics_frame
	city.update_target()
	if city.current_target != "kart_marshal":
		print("Selected target=", city.current_target, " local=", city.bunny.position, " saved=", session.state().player_position, " joined=", session.online_joined)
	if not check(city.current_target == "kart_marshal", "Standing next to the marshal selects race registration"):
		return false
	await shot("01-marshal")
	key(KEY_E, true)
	await physics_frame
	key(KEY_E, false)
	var button := await wait_button(city, start_text)
	if not check(is_instance_valid(button), "E opens registration with an enabled start button"):
		return false
	await shot("02-registration")
	button.pressed.emit()
	return true

func check_hud(race: Node) -> void:
	var frame: Rect2 = race.hud.root.get_global_rect()
	for control: Control in [race.hud.map, race.hud.speed, race.hud.boost_text, race.hud.instruction]:
		var bounds := control.get_global_rect()
		check(bounds.has_area() and frame.encloses(bounds), "Visible race instruments fit the viewport: " + str(control.name))

func drive(race: Node) -> bool:
	check_hud(race)
	var track = race.model.track
	var max_lap := 0
	var cornered := false
	var exited_drift := false
	var boosted_after_drift := false
	var release_ticks := 0
	var drift_ticks := 0
	var drift_sign := 0.
	var retry_after := 0
	var previous_drift := false
	var snapshots := {}
	var deadline := Time.get_ticks_msec() + 180000
	for frame in 18000:
		await physics_frame
		if Time.get_ticks_msec() > deadline or not is_instance_valid(race):
			break
		if race.model == null or not race.model.cars.has(race.self_id):
			continue
		var car: Dictionary = race.model.cars[race.self_id]
		var point: Vector2 = car.p
		var sample: Dictionary = track.sample(point)
		var ahead: Vector2 = track.at_distance(float(sample.s) + 11.)
		var future: Vector2 = track.at_distance(float(sample.s) + 19.)
		var turn := wrapf((ahead - point).angle() - float(car.heading), -PI, PI)
		var bend := absf(wrapf((future - ahead).angle() - Vector2(sample.tangent).angle(), -PI, PI))
		if not boosted_after_drift and frame>=retry_after and car.speed>12. and bend>.24 and absf(turn)>.08 and frame>240:
			# Hold the chosen direction through the initiation. Tiny corrections to
			# the racing line would otherwise counter-steer before the qualifying slide.
			drift_sign=signf(turn)
			drift_ticks=21
			retry_after=frame+150
		var steering:float=drift_sign if drift_ticks>0 else turn
		key(KEY_LEFT, steering < -.025)
		key(KEY_RIGHT, steering > .025)
		key(KEY_SHIFT, drift_ticks > 0)
		drift_ticks = maxi(0, drift_ticks - 1)
		if car.drifting:
			cornered = true
		if previous_drift and not car.drifting:
			exited_drift = true
			release_ticks = 8
		key(KEY_UP, release_ticks == 0)
		if release_ticks > 0:
			release_ticks -= 1
		if car.boost_kind == "mini" and car.boost > 0.:
			boosted_after_drift = true
		previous_drift = car.drifting
		if car.drifting and not snapshots.has("drift"):
			snapshots.drift = true
			await shot("04-drift")
		max_lap = maxi(max_lap, int(car.lap))
		if max_lap > 0 and not snapshots.has("lap"):
			snapshots.lap = true
			await shot("05-lap")
		if frame % 600 == 0:
			print("Driving frame=%d lap=%d track=%.1f side=%.1f drift=%s" % [frame, int(car.lap), sample.s, sample.side, car.drifting])
		if float(car.finished) >= 0.:
			break
	release_keys()
	check(cornered and exited_drift and boosted_after_drift, "Steering and Shift start a drift, releasing and reapplying throttle activates a short boost")
	if not check(max_lap >= 3 and race.model.cars[race.self_id].finished >= 0., "Real steering and throttle complete three laps"):
		return false
	return true

func wait_for_awards(race:Node) -> bool:
	var deadline:=Time.get_ticks_msec()+70000
	while Time.get_ticks_msec()<deadline and not is_instance_valid(race.podium):
		await process_frame
	if not check(is_instance_valid(race.podium),"Finishing the heat enters the harbour awards ceremony"):return false
	var order_:Array=race.model.order()
	var finishers:=0
	for id in order_:
		if race.model.cars[id].finished>=0.:finishers+=1
	if not check(race.podium.actors.size()==mini(3,finishers),"Only classified drivers receive medals"):return false
	for i in race.podium.actors.size():
		check(race.podium.actors[i].get_meta("driver_id")==order_[i],"Podium place matches the time sheet")
	return true

func check_barriers() -> void:
	var model := preload("res://scripts/kart/heat.gd").new()
	model.add_driver("probe", "", "bunny")
	var car: Dictionary = model.cars.probe
	var marker := 20.
	var tangent := model.track.tangent_at(marker)
	var normal := Vector2(-tangent.y, tangent.x)
	for side: float in [-1., 1.]:
		var p := model.track.at_distance(marker) + normal * (model.track.WIDTH + 1.05) * side
		car.p = p
		car.s = marker
		car.heading = (tangent + normal * side * .2).angle()
		car.course = car.heading
		car.speed = 18.
		model.drive(car, model.GAS, 1. / 60.)
		check(signf(model.track.sample(car.p).side) == side and p.distance_to(car.p) < 1.,
			"Contact keeps the car at the same roadside barrier")

func run() -> void:
	check_barriers()
	screenshots = Evidence.output_dir()
	root.size = Vector2i(1280, 800)
	session = preload("res://scripts/services/session.gd").new()
	session.name = "Session"
	root.add_child(session)
	session.settings.background_throttle = false
	if not check(session.test_mode, "Playtest uses a disposable character"):
		await finish()
		return
	session.create_character("海风试车手", "bunny", "scarf_red")
	Wardrobe.wear(session.state())
	var start_character: String = session.active_character_id
	var city: Node = load(CITY).instantiate()
	root.add_child(city)
	current_scene = city
	city = await await_scene(CITY)
	if not check(is_instance_valid(city), "Island city loads") or not await open_registration(city):
		await finish()
		return
	var race := await await_scene(RACE)
	if not check(is_instance_valid(race), "Registering changes to the dedicated race scene"):
		await finish()
		return
	check(Wardrobe.dressed(race.views[race.self_id].rider),"Local driver wears all three pieces with the saved dye and fabric pattern")
	await shot("03-grid")
	# This fixture needs the dressed local racer on the podium for outfit checks.
	for car in race.model.cars.values():
		if car.bot:car.skill=.12
	if not await drive(race):
		await finish()
		return
	if await wait_for_awards(race):
		var winner:CharacterBody3D
		for actor in race.podium.actors:
			if actor.get_meta("driver_id")==race.self_id:winner=actor
		check(is_instance_valid(winner) and Wardrobe.dressed(winner),"Local podium finisher keeps all pieces, both dye channels and pattern")
	var back: Button = await wait_button(race, "海岛")
	if check(is_instance_valid(back), "Finish shows a return-to-island button"):
		await shot("06-results")
		back.pressed.emit()
		city = await await_scene(CITY)
		if check(is_instance_valid(city), "Result button returns to the island"):
			check(session.active_character_id == start_character and session.state().map_id == "city", "Same character retains its island state")
			await shot("07-return")
	await finish()

func finish() -> void:
	release_keys()
	for voice in root.find_children("*","AudioStreamPlayer",true,false):
		voice.stop()
	for voice in root.find_children("*","AudioStreamPlayer3D",true,false):
		voice.stop()
	if is_instance_valid(current_scene):
		var old_scene := current_scene
		current_scene = null
		old_scene.queue_free()
	await process_frame
	await physics_frame
	if is_instance_valid(session):session.queue_free()
	# Accelerated headless frames can finish before the audio mixer releases stopped voices.
	var drain_until:=Time.get_ticks_msec()+200
	while Time.get_ticks_msec()<drain_until:await process_frame
	print("KART_PLAYTEST_RESULT ", "PASS" if failures == 0 else "FAIL", " ", failures)
	quit(0 if failures == 0 else 1)
