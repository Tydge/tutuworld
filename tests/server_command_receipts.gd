extends SceneTree
## Run against an isolated loopback server with no account service.
const Server = preload("res://server/world_server.gd")
const Land = preload("res://scripts/building/parcels.gd")
const Sites = preload("res://scripts/spa/sites.gd")
const DB = preload("res://scripts/services/game_data.gd")
var server: Node
var id: String
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, label_: String) -> void:
	checks += 1
	if not value:
		failures += 1
		print("FAIL ", label_)

func command(token: String, verb: String, args: Dictionary = {}) -> Dictionary:
	return server.execute_player(1, {"id":token}, verb, args)

func place(at: Vector3) -> void:
	var pawn: CharacterBody3D = server.pawns[id]
	pawn.position = at
	pawn.velocity = Vector3.ZERO
	pawn.reset_network_motion()

func run() -> void:
	OS.set_environment("TUTU_GAME_PORT", "0")
	OS.set_environment("TUTU_STATE_DIR", ProjectSettings.globalize_path("res://.qa-artifacts/receipts-%d" % Time.get_ticks_usec()))
	server = Server.new()
	root.add_child(server)
	var deadline := Time.get_ticks_msec() + 30000
	while not server.ready_for_players and Time.get_ticks_msec() < deadline:
		await process_frame
	if not server.ready_for_players:
		print("FAIL isolated server startup")
		quit(1)
		return
	server.set_process(false)
	var created: Dictionary = server.create_character("account", {"name":"回执测试","starter":"bow_rose"})
	id = created.character
	server.peers[1] = {"account":"account","character":"","socket":WebSocketPeer.new()}
	check(server.join_world(1, id).ok, "join")
	var parcel := {"parcel_id":"east_nw"}
	place(Land.sign_position(parcel.parcel_id))
	var purchase := command("buy", "buy_land", parcel)
	check(purchase.ok and server.actors[id].state.coins == 400, "initial debit")
	var generation: int = server.checkpoint.generation
	check(command("buy", "buy_land", parcel) == purchase and server.checkpoint.generation == generation, "retry returns original receipt without a second commit")
	check(not command("buy", "buy_land", {"parcel_id":"east_ne"}).ok, "ID cannot authorize changed arguments")
	check(not command("buy", "spa_collect").ok, "ID cannot authorize a different operation")
	check(not command("buy", "talk", {"target":"missing_npc"}).ok, "a replay cannot enter the conversation handler for an unvalidated NPC")
	var begin := command("start", "build_begin", parcel)
	check(begin.ok and command("start", "build_begin", parcel) == begin, "live lease can be recovered")
	var publish := {"parcel_id":"east_nw", "lease":begin.lease, "expected_revision":0, "elements":[]}
	var first := command("publish", "build_finish", publish)
	check(first.ok, "publication succeeds")
	check(not command("start", "build_begin", parcel).ok, "a closed lease is never returned")
	var next := command("next", "build_begin", parcel)
	check(next.ok, "fresh lease")
	var reordered := {"elements":[], "expected_revision":0, "lease":begin.lease, "parcel_id":"east_nw"}
	check(command("publish", "build_finish", reordered) == first, "JSON member order does not affect retries")
	check(server.building.owned_site(id) == "east_nw" and not server.pawns[id].can_move, "old completion cannot release the next lease")
	if not server.building.owned_site(id).is_empty():
		server.building.leases.east_nw.expires = 0
		check(not command("late", "build_ping", parcel.merged({"lease":next.lease})).ok, "expired lease cannot be revived before the next sweep")
		server.building.release(id)
	var deferred := command("deferred", "build_begin", parcel)
	var draft := {"parcel_id":"east_nw", "lease":deferred.lease, "expected_revision":1, "elements":[]}
	for invalid in [{"painted":{}}, {"default_open":"false"}, {"reverse":[]}, {"faces":{"positive":{"painted":[]}}}]:
		var row := {"id":"wallA","type":"wall","a":[80,-10],"b":[86,-10]}.merged(invalid)
		var malformed := draft.merged({"elements":[row]}, true)
		var rejected := command("queued", "build_finish", malformed)
		check(not rejected.get("ok",true) and server.building.owned_site(id) == "east_nw", "malformed wall flag preserves the lease and permits a corrected retry")
	generation = server.checkpoint.generation
	server.finish_building_request(1, {"id":"queued"}, draft)
	server.finish_building_request(1, {"id":"queued"}, draft.duplicate(true))
	while server.building_updating:
		await process_frame
	check(server.checkpoint.generation == generation + 1 and server.state().land_parcels.plots.east_nw.revision == 2, "duplicate queued publication saves and publishes once")
	check(server.building.owned_site(id).is_empty() and server.pawns[id].can_move, "queued publication releases the matching lease")
	for key in ["../Walls", "floor_20_-3", "s2_joint_160_-20", "__pending_build_4"]:
		check(not server.building.valid_row({"id":key, "type":"object", "kind":"sofa"}), "reject reserved or path-like module ID " + key)
	var plot: Dictionary = DB.plots()[0]
	place(Vector3(plot.x,.2,plot.z+1.6))
	var actor = server.actors[id]
	server.state().plots[plot.id].crop = "carrot"
	actor.add("watering_can", 1)
	actor.state.watering_water.watering_can = 6
	var water := command("water", "water", {"target":plot.id, "item":"silver_ore"})
	check(water.ok, "start valid watering with an irrelevant client item")
	if water.ok:
		server.tick_actor(id, 10.)
		check(actor.state.skill_experience.planting == 1 and actor.water_left() == 5, "client item cannot multiply planting XP")
	place(Sites.entrance("city"))
	server.spa_site("city").tips = 12
	var old_path: String = server.save_path
	server.save_path = old_path.path_join("unwritable")
	check(not command("tips", "spa_collect").ok and server.spa_site("city").tips == 12 and actor.state.coins == 400, "failed save rolls back tips")
	server.save_path = old_path
	var tips := command("tips", "spa_collect")
	check(tips.ok and actor.state.coins == 412 and server.spa_site("city").tips == 0, "failed transaction can retry")
	server.spa_site("city").tips = 7
	check(command("tips", "spa_collect") == tips and server.spa_site("city").tips == 7, "new tips remain available after a retry")
	var expired := command("expire-garden", "spa_begin")
	if expired.ok:
		server.spa.leases.city.expires = 0
		check(not command("late-garden", "spa_ping", {"lease":expired.lease}).ok, "expired garden lease cannot be revived before the sweep")
		server.spa.update(.2)
	var garden := command("garden", "spa_begin")
	check(garden.ok and command("garden", "spa_begin") == garden, "live garden lease can be recovered")
	if garden.ok:
		check(command("leave-garden", "spa_cancel", {"lease":garden.lease}).ok and not command("garden", "spa_begin").ok, "closed garden lease is never returned")
	server.leave_world(1)
	var revision: int = server.records[id].revision
	var disk := FileAccess.get_file_as_string(server.save_path)
	check(not disk.contains(begin.lease) and not disk.contains(next.lease) and not disk.contains(garden.get("lease","missing")) and not disk.contains(deferred.lease), "no lease secrets on disk")
	server.load_world()
	check(server.join_world(1, id).ok, "reload character")
	actor = server.actors[id]
	check(actor.revision == revision and actor.state.revision == revision, "revision survives reconnect")
	check(command("buy", "buy_land", parcel).ok and actor.state.coins == 412, "restart preserves successful receipts")
	check(not command("buy", "cancel").ok, "restart preserves request identity")
	check(command("tips", "spa_collect").ok and server.spa_site("city").tips == 7, "restart preserves spa receipts")
	server.listener.stop()
	server.queue_free()
	await process_frame
	print("SERVER_COMMAND_RECEIPTS_RESULT ", "PASS" if failures == 0 else "FAIL", " checks=", checks, " failures=", failures)
	quit(0 if failures == 0 else 1)
