extends SceneTree
## Headless subprocess for kart_playtest_online, with disposable local accounts.
const World := preload("res://server/world_server.gd")
var world: Node
var placed := {}
var fixture_maps := {}
var directory := ""
var next_probe := 0
var end_time := 0

func _initialize() -> void:
	call_deferred("serve")

func serve() -> void:
	# Starting this script directly must never touch a player's data.
	directory = OS.get_environment("TUTU_KART_FIXTURE")
	if directory.is_empty() or not FileAccess.file_exists(directory.path_join("heartbeat")) or not OS.get_cmdline_user_args().has("--test"):
		quit(1)
		return
	OS.set_environment("TUTU_STATE_DIR", directory.path_join("state"))
	var by_name=JSON.parse_string(OS.get_environment("TUTU_KART_FIXTURE_MAPS")) if OS.has_environment("TUTU_KART_FIXTURE_MAPS") else {}
	if by_name is Dictionary:fixture_maps=by_name
	world = World.new()
	root.add_child(world)
	while not world.ready_for_players:
		await process_frame
		if not runner_alive():
			quit()
			return
	FileAccess.open(directory.path_join("ready"), FileAccess.WRITE).close()
	end_time = Time.get_ticks_msec() + 600000
	while runner_alive() and Time.get_ticks_msec() < end_time and not FileAccess.file_exists(directory.path_join("stop")):
		for peer in world.peers:
			var login: Dictionary = world.peers[peer]
			if login.account == "":
				login.account = "local-kart-%d" % peer
			var id: String = login.character
			if id == "" or placed.has(id) or not world.pawns.has(id):
				continue
			var pawn: CharacterBody3D = world.pawns[id]
			var actor=world.actors[id]
			var map_id:String=fixture_maps.get(actor.actor_name(),"city")
			var host:Node=world.maps[map_id]
			if pawn.get_parent()!=host:
				pawn.reparent(host,false)
				pawn.world=host
				actor.state.map_id=map_id
			var marshal:Vector3=host.targets.kart_marshal.position
			pawn.position = marshal + Vector3([0., -1., 1.][placed.size() % 3], .03, 1.45)
			pawn.velocity = Vector3.ZERO
			pawn.reset_physics_interpolation()
			world.actors[id].state.player_position = world.vector_array(pawn.position)
			if world.actors[id].state.species=="panda":
				preload("res://tests/kart_wardrobe_fixture.gd").wear(world.actors[id].state)
			placed[id] = true
			world.send_snapshot(peer)
		await process_frame
	world.listener.stop()
	world.queue_free()
	await process_frame
	quit()

func runner_alive() -> bool:
	if Time.get_ticks_msec()<next_probe:return true
	next_probe=Time.get_ticks_msec()+2000
	return Time.get_unix_time_from_system()-FileAccess.get_modified_time(directory.path_join("heartbeat"))<45.
