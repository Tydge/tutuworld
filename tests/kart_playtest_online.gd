extends "res://tests/kart_playtest.gd"
## Two real loopback drivers and a third entrant who withdraws during the race.
## python3 tools/dev.py test kart_playtest_online --timeout 300

const MapRoutes = preload("res://scripts/services/map_routes.gd")
const Heat := preload("res://scripts/kart/heat.gd")
var heat_id := ""
var peer_model := Heat.new()
var peer_inputs_sent := 0
var schedule_withdrawal := false
var withdraw_result := {}
var seen_peer_finishes := {}
var owner_id := ""
var fixture_dir := ""
var server_pid := 0
var server_time := -1.
var boost_seen_by_peer:=false
var heartbeat_timer:=Timer.new()

func peer_state(message: Dictionary) -> void:
	if message.get("type", "") != "kart_state" or message.get("heat_id", "") != heat_id:
		return
	var state: Dictionary = message.state
	peer_model.unpack_state(state)
	if peer_model.cars.has(owner_id) and peer_model.cars[owner_id].boost_kind=="mini" and peer_model.cars[owner_id].boost>0.:boost_seen_by_peer=true
	var id: String = ids[1]
	if not peer_model.cars.has(id):
		return
	for driver: String in peer_model.cars:
		if peer_model.cars[driver].finished >= 0.:
			seen_peer_finishes[driver] = peer_model.cars[driver].finished
	if peer_model.phase != "racing":
		return
	var car: Dictionary = peer_model.cars[id]
	var road: Dictionary = peer_model.track.sample(car.p)
	var aim: Vector2 = peer_model.track.at_distance(road.s + 11.)
	var turn := angle_difference(car.heading, (aim - Vector2(car.p)).angle())
	var bits := Heat.GAS if car.speed < 20.5 else 0
	if absf(turn) > .05:
		bits |= Heat.LEFT if turn < 0. else Heat.RIGHT
	clients[1].send({"type":"kart_input", "heat_id":heat_id, "bits":bits})
	peer_inputs_sent += 1
	if not schedule_withdrawal and peer_model.clock > 1.0:
		schedule_withdrawal = true
		withdraw.call_deferred()

func withdraw() -> void:
	withdraw_result = await clients[0].request("kart_leave", {"heat_id":heat_id})
	check(withdraw_result.get("ok", false), "Third racer can withdraw during the race")

func prepare_people() -> bool:
	if not await launch_server():
		return false
	session = preload("res://scripts/services/session.gd").new()
	session.name = "Session"
	root.add_child(session)
	session.settings.background_throttle = false
	session.ensure_remote()
	# The fixture supplies temporary accounts; all race traffic uses loopback WebSockets.
	if not check(await session.remote.ensure_connected(endpoint), "Real game session connects to the isolated world"):
		return false
	session.transport_mode = "remote_authority"
	session.server_endpoint = endpoint
	var join: Dictionary = await session.create_online_character("海风联机试车", "bunny", "scarf_red")
	if not check(join.get("ok", false), "Actual session creates and joins the driver's island character"):
		return false
	owner_id = session.active_character_id
	session.online_message.connect(func(packet:Dictionary):
		if packet.get("type")=="kart_state" and packet.get("heat_id")==heat_id:
			server_time=packet.get("world_time",-1.))
	return true

func launch_server() -> bool:
	var port_probe := TCPServer.new()
	if not check(port_probe.listen(0, "127.0.0.1") == OK, "Reserve a private game port"):
		return false
	var port := port_probe.get_local_port()
	port_probe.stop()
	fixture_dir = Evidence.output_dir().get_base_dir().path_join("server-" + str(Time.get_ticks_usec()))
	DirAccess.make_dir_recursive_absolute(fixture_dir)
	OS.set_environment("TUTU_GAME_PORT", str(port))
	# Godot on macOS cannot use waitpid to poll the parent from the child.
	var heartbeat_path:=fixture_dir.path_join("heartbeat")
	FileAccess.open(heartbeat_path,FileAccess.WRITE).close()
	root.add_child(heartbeat_timer)
	heartbeat_timer.wait_time=2.
	heartbeat_timer.timeout.connect(func():FileAccess.open(heartbeat_path,FileAccess.WRITE).close())
	heartbeat_timer.start()
	OS.set_environment("TUTU_KART_FIXTURE", fixture_dir)
	endpoint = "ws://127.0.0.1:%d" % port
	const FIXTURE := "res://tests/kart_playtest_server.gd"
	var child_args := PackedStringArray(["--headless", "--log-file", fixture_dir.path_join("world.log")])
	var fixture_arg := ""
	var companion := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--qa-fixtures="): fixture_arg = arg
		if arg.begins_with("--qa-server-pack="): companion = arg
	if fixture_arg.is_empty():
		child_args.append_array(["--path", ProjectSettings.globalize_path("res://"), "--script", FIXTURE, "--", "--test"])
	else:
		# A shipped PCK has no filesystem project root. Give the second process
		# the same immutable pack and test-only mount as its parent.
		var harness := fixture_arg.trim_prefix("--qa-fixtures=").get_base_dir()
		child_args.append_array(["--path", harness, "--main-pack", harness.path_join("under-test.pck"),
			"--script", harness.path_join("test_pack.gd"), "--", "--test", fixture_arg, "--qa-script=" + FIXTURE])
		if not companion.is_empty(): child_args.append(companion)
	server_pid = OS.create_process(OS.get_executable_path(), child_args)
	var deadline := Time.get_ticks_msec() + 90000
	while server_pid > 0 and OS.is_process_running(server_pid) and Time.get_ticks_msec() < deadline:
		if FileAccess.file_exists(fixture_dir.path_join("ready")):
			return true
		await process_frame
	return check(false, "Headless race authority starts")

func connect_guest(index: int) -> bool:
	var client := Transport.new()
	root.add_child(client)
	clients[index] = client
	if not check(await client.ensure_connected(endpoint), "Independent game client connects"):
		return false
	client.snapshot_received.connect(func(data: Dictionary): snapshots[index] = data)
	var made: Dictionary = await client.request("create_character", {"name":"联机验收%d" % index, "species":["bunny","panda"][index], "starter":"bow_rose"})
	if not check(made.get("ok", false), "Independent driver's character is created"):
		return false
	ids[index] = made.character
	var joined: Dictionary = await client.request("join", {"character":ids[index]})
	return check(joined.get("ok", false), "Independent driver enters the island")

func join_guests() -> bool:
	# Friends enter from the island while the first driver waits in the lobby.
	for index in [1,0]:
		if not await connect_guest(index):
			return false
		if index == 1:
			clients[index].message_received.connect(peer_state)
		var joined: Dictionary = await clients[index].request("kart_join",{"kart_layouts":true})
		if not check(joined.get("ok", false), "Client %d registers at the marshal through the game server" % index):
			print(joined)
			return false
		if heat_id.is_empty():
			heat_id = str(joined.heat_id)
		elif not check(heat_id == str(joined.heat_id), "Independent entrants land in one lobby"):
			return false
		var ready: Dictionary = await clients[index].request("kart_ready", {"heat_id":heat_id})
		if not check(ready.get("ok", false), "Client %d is ready" % index):
			return false
	return true

func run() -> void:
	var origin := OS.get_environment("TUTU_KART_PLAYTEST_MAP")
	if origin.is_empty():origin = "city"
	if not check(origin in MapRoutes.IDS, "Select a playable race region"):
		quit(2)
		return
	OS.set_environment("TUTU_KART_FIXTURE_MAPS", JSON.stringify({"海风联机试车":origin,"联机验收0":origin,"联机验收1":origin}))
	var source_scene := MapRoutes.scene(origin)
	var expected_music := "kart_coast" if origin in ["city","aegean"] else "kart_" + origin
	screenshots = Evidence.output_dir()
	root.size = Vector2i(1280, 800)
	if not await prepare_people():
		await finish_online()
		return
	var city: Node = load(source_scene).instantiate()
	root.add_child(city)
	current_scene = city
	city = await await_scene(source_scene)
	if not check(is_instance_valid(city), "Online island is rendered") or not await open_registration(city, "候场区"):
		await finish_online()
		return
	root.scaling_3d_scale = .5
	var race := await await_scene(RACE)
	if not check(is_instance_valid(race), "Online registration opens a real race scene") or not await join_guests():
		await finish_online()
		return
	var music: Node = session.background_music
	var music_deadline := Time.get_ticks_msec() + 10000
	while music.current_track != expected_music and Time.get_ticks_msec() < music_deadline:
		await process_frame
	check(music.current_track == expected_music and music.voices[music.leading].playing,
		"Online starting grid plays the course music from the server ticket")
	var roster_deadline:=Time.get_ticks_msec()+5000
	while Time.get_ticks_msec()<roster_deadline and (race.views.size()!=3 or race.ready_count!=3):
		await process_frame
	var start: Button = await wait_button(race, "发车")
	if not check(is_instance_valid(start), "Registered driver can start the heat from its lobby"):
		await finish_online()
		return
	check(race.views.has(ids[1]) and Wardrobe.dressed(race.views[ids[1]].rider),"Other driver wears the saved hat, top, scarf, both dyes and pattern in the race")
	await shot("03-online-lobby")
	start.pressed.emit()
	if not await drive(race):
		await finish_online()
		return
	var deadline := Time.get_ticks_msec() + 65000
	while Time.get_ticks_msec() < deadline and (not seen_peer_finishes.has(owner_id) or not seen_peer_finishes.has(ids[1])):
		await process_frame
	check(boost_seen_by_peer,"Independent client receives the driver\'s mini boost from the authority")
	check(peer_inputs_sent > 20, "Peer sends its own real-time steering over the game socket")
	check(seen_peer_finishes.has(owner_id) and seen_peer_finishes.has(ids[1]), "Both real drivers finish on the same authoritative clock")
	if seen_peer_finishes.has(owner_id) and seen_peer_finishes.has(ids[1]):
		var first: String = owner_id if seen_peer_finishes[owner_id] < seen_peer_finishes[ids[1]] else ids[1]
		var other: String = ids[1] if first == owner_id else owner_id
		var order: Array = race.model.order()
		check(order.find(first) >= 0 and order.find(first) < order.find(other), "UI model ranks the two finishers by server time")
	var outside: Dictionary = await clients[0].request("kart_ready", {"heat_id":heat_id})
	check(withdraw_result.get("ok", false) and not outside.get("ok", false) and snapshots[0].get("state", {}).get("map_id", "") == origin,
		"Withdrawn client is back on the island and no longer enrolled in the heat")
	var leave: Dictionary = await clients[1].request("kart_leave", {"heat_id":heat_id})
	check(leave.get("ok", false), "Other finisher leaves independently")
	await wait_for_awards(race)
	check(server_time>=0. and absf(float(session.state().time)-server_time)<2.,"Client and server share island time at the podium")
	if is_instance_valid(race.podium):
		for actor in race.podium.actors:
			if actor.get_meta("driver_id")==ids[1]:
				check(Wardrobe.dressed(actor),"Remote podium finisher retains all three pieces with the saved dyes and pattern")
	var back: Button = await wait_button(race, "返回"+MapRoutes.title(origin))
	if check(is_instance_valid(back), "Online scoreboard offers return to the island"):
		await shot("06-online-results")
		back.pressed.emit()
		city = await await_scene(source_scene)
		check(is_instance_valid(city) and session.state().map_id == origin, "Result exit returns the host's actual game session to its island")
	await finish_online()

func finish_online() -> void:
	release_keys()
	if is_instance_valid(session) and session.is_online():
		await session.leave_online()
	if is_instance_valid(current_scene):
		current_scene.queue_free()
		current_scene = null
	await process_frame
	if is_instance_valid(heartbeat_timer):
		heartbeat_timer.stop()
		heartbeat_timer.queue_free()
	if server_pid > 0 and OS.is_process_running(server_pid):
		FileAccess.open(fixture_dir.path_join("stop"), FileAccess.WRITE).close()
		var deadline := Time.get_ticks_msec() + 7000
		while OS.is_process_running(server_pid) and Time.get_ticks_msec() < deadline:
			await process_frame
		if OS.is_process_running(server_pid):
			OS.kill(server_pid)
	await finish_test("KART_PLAYTEST_ONLINE_RESULT")
