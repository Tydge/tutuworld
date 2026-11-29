extends SceneTree
## Two ordinary loopback clients with separate test accounts and disposable world storage.
const Server = preload("res://server/world_server.gd")
const Transport = preload("res://scripts/services/remote_transport.gd")

var server: Node
var clients: Array = [null, null]
var ids: Array = ["", ""]
var received: Array = [{}, {}]
var snapshots: Array = [{}, {}]
var endpoint := ""
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> bool:
	print("PASS " if ok else "FAIL ", description)
	if not ok: failures += 1
	return ok

func new_connection(index: int) -> bool:
	var client := Transport.new()
	root.add_child(client)
	clients[index] = client
	received[index].clear()
	client.snapshot_received.connect(func(message: Dictionary): snapshots[index] = message)
	client.message_received.connect(func(message: Dictionary):
		if message.get("type", "") == "motion":
			for row: Dictionary in message.actors:
				received[index][row.id] = row)
	if not check(await client.ensure_connected(endpoint), "Connect local client %d" % index):
		return false
	# Session creation, map travel and in-game actions use the normal protocol.
	server.peers[server.serial].account = "loopback-%d" % index
	if ids[index] == "":
		var create: Dictionary = await client.request("create_character", {
			"name":"联机验收%d" % index, "species":["bunny", "panda"][index], "starter":"bow_rose"})
		if not check(create.get("ok", false), "Create independent character %d" % index):
			return false
		ids[index] = create.character
	var join: Dictionary = await client.request("join", {"character":ids[index]})
	return check(join.get("ok", false), "Join character %d" % index)

func place(index: int, position: Vector3) -> void:
	var pawn: CharacterBody3D = server.pawns[ids[index]]
	pawn.position = position
	pawn.velocity = Vector3.ZERO
	pawn.reset_physics_interpolation()

func start_server(label: String, old_save: Dictionary = {}) -> bool:
	Engine.max_fps = 45
	var reserve := TCPServer.new()
	if not check(reserve.listen(0, "127.0.0.1") == OK, "Reserve an isolated game port"):
		return false
	var port := reserve.get_local_port()
	reserve.stop()
	var state_dir := ProjectSettings.globalize_path("res://.qa-artifacts/%s-%d" % [label, Time.get_ticks_usec()])
	if not old_save.is_empty():
		DirAccess.make_dir_recursive_absolute(state_dir)
		var file := FileAccess.open(state_dir.path_join("world.json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(old_save))
		file.close()
	OS.set_environment("TUTU_GAME_PORT", str(port))
	OS.set_environment("TUTU_STATE_DIR", state_dir)
	endpoint = "ws://127.0.0.1:%d" % port
	server = Server.new()
	root.add_child(server)
	while not server.ready_for_players: await process_frame
	return true

func finish_test(label: String) -> void:
	for client in clients:
		if is_instance_valid(client):
			client.close()
			client.queue_free()
	if is_instance_valid(server):
		server.listener.stop()
		server.queue_free()
	await process_frame
	await process_frame
	print(label, " failures=", failures)
	quit(1 if failures else 0)
