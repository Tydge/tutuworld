extends "res://tests/two_player_world.gd"
## Two real players keep both legal collecting spots occupied for an original resident's entire trip.
const Sites = preload("res://scripts/spa/sites.gd")
const Roles = preload("res://tests/fixtures/spa_service_roles.gd")
const Evidence = preload("res://tests/test_support.gd")
const CASHIERS := [Vector3(-19.2, .230625, 57.3), Vector3(-16.8, .230625, 57.3)]
var wire: Array[Dictionary] = [{}, {}]

func notice_motion(packet: Dictionary, client: int) -> void:
	if packet.get("type") != "motion" or packet.get("spa_map") != "city":
		return
	for guest: Dictionary in packet.get("spa_guests", []):
		var id: String = guest.resident_id
		if not wire[client].has(id):
			wire[client][id] = []
		var phases: Array = wire[client][id]
		if not guest.phase in phases:
			phases.append(guest.phase)

func place_cashiers() -> bool:
	for i in 2:
		if not await new_connection(i):
			return false
		clients[i].message_received.connect(notice_motion.bind(i))
		place(i, CASHIERS[i])
		server.pawns[ids[i]].reset_network_motion()
	server.state().spa_sites.city.tips = 5
	var first: Dictionary = await clients[0].request("spa_collect")
	check(first.get("ok", false) and first.get("amount", 0) == 5, "左边的玩家从原有钱箱位置收到了五贝")
	var second: Dictionary = await clients[1].request("spa_collect")
	check(not second.get("ok", true) and "还没有小费" in second.get("message", ""), "右边的玩家站在同一钱箱另一侧并确认它已收空")
	return true

func update_trip(trip: Dictionary, row: Dictionary, tick: int) -> void:
	var position: Vector3 = row.actor.position
	if not row.phase in trip.phases:
		trip.phases.append(row.phase)
	if position.distance_to(trip.last_station) > .16:
		trip.last_station = position
		trip.last_movement_tick = tick
	if Sites.within("city", position):
		trip.inside = true
	if row.phase == "approach" and position.distance_to(Sites.entrance("city")) < 8.:
		var wait_s := float(tick - trip.last_movement_tick) / Engine.physics_ticks_per_second
		trip.max_gate_wait_seconds = maxf(trip.max_gate_wait_seconds, wait_s)

func returned(id: String, trip: Dictionary, original: CharacterBody3D) -> bool:
	if not trip.inside or not "use" in trip.phases or not "return" in trip.phases or original.has_meta("spa_visit"):
		return false
	for i in 2:
		var phases: Array = wire[i].get(id, [])
		if not "approach" in phases or not "use" in phases or not "return" in phases or not received[i].has(id):
			return false
	trip.return_offset_m = original.position.distance_to(trip.origin)
	return trip.return_offset_m < .85

func run() -> void:
	if not await start_server("spa-two-tip-collectors"):
		await finish_test("SPA_TIP_BOX_PASSAGE_RESULT")
		return
	var city: Node3D = server.maps.city
	var clock: RefCounted = server.spa.clock("city")
	server.world.state.time = server.world.DAY_SECONDS * 14.25 / 24.
	server.epoch = Time.get_unix_time_from_system() - server.world.state.time
	clock.rng.seed = 719
	clock.next_guest = 14.
	if not await place_cashiers():
		await finish_test("SPA_TIP_BOX_PASSAGE_RESULT")
		return
	var original := {}
	var protected: Dictionary = Roles.split(city).protected
	for actor: CharacterBody3D in city.npcs:
		original[str(actor.name)] = actor
	var trips := {}
	var complete := ""
	var missing_id := ""
	var start_visits: int = server.state().spa_sites.city.visits
	var parked_motion := 0.
	var largest_freeze := 0.
	var ticks := 0
	var confirmed_lock := false
	for tick in 23500:
		await physics_frame
		ticks = tick
		for i in 2:
			var at: Vector3 = server.pawns[ids[i]].position
			parked_motion = maxf(parked_motion, Vector2(CASHIERS[i].x, CASHIERS[i].z).distance_to(Vector2(at.x, at.z)))
		var present := {}
		for row: Dictionary in clock.guests:
			var id: String = row.key
			present[id] = true
			if not original.has(id) or original[id] != row.actor or protected.has(id):
				missing_id = id
				break
			if not trips.has(id):
				trips[id] = {
					"phases": [], "origin": row.origin, "last_station": row.actor.position,
					"last_movement_tick": tick, "registered_at": tick, "max_gate_wait_seconds": 0., "inside": false
				}
			update_trip(trips[id], row, tick)
			largest_freeze = maxf(largest_freeze, trips[id].max_gate_wait_seconds)
		if not missing_id.is_empty():
			break
		for id: String in trips:
			if not present.has(id) and returned(id, trips[id], original[id]):
				complete = id
				break
		if not complete.is_empty():
			break
		if largest_freeze > 70. and not trips.values().any(func(trip: Dictionary): return trip.inside):
			confirmed_lock = true
			break
	var report := {
		"complete_id": complete, "elapsed_simulated_s": float(ticks) / Engine.physics_ticks_per_second,
		"confirmed_approach_deadlock": confirmed_lock, "max_gate_stationary_s": largest_freeze,
		"cashiers_stationary_max_m": parked_motion, "visits_before": start_visits,
		"visits_after": int(server.state().spa_sites.city.visits), "remaining_tips": int(server.state().spa_sites.city.tips),
		"observed": trips, "phases_received_by_each_client": wire
	}
	print("SPA_TIP_BOX_PASSAGE ", JSON.stringify(report))
	check(missing_id.is_empty() and parked_motion < .25, "两位收款人始终留在原地，前来的均为原有普通居民")
	check(not complete.is_empty() and not confirmed_lock, "两人占用钱箱两侧时，同一居民在两端均完成进园、使用和步行回原处")
	check(report.visits_after > start_visits, "入口有人收款时仍能正常完成访客结算")
	var file := FileAccess.open(Evidence.output_dir().path_join("tip-box-passage.json"), FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(report, "  "))
	await finish_test("SPA_TIP_BOX_PASSAGE_RESULT")
