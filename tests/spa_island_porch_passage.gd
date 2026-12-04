extends "res://tests/two_player_world.gd"
## Two ordinary clients stay at the tip jar while a real resident finishes an outing on each island.
const Sites = preload("res://scripts/spa/sites.gd")
const Maps = preload("res://scripts/services/map_routes.gd")
const Visitors = preload("res://scripts/spa/visitors.gd")
const STEP := 1.0 / 30.0
const STOP_LIMIT := 35.0
var reports := {}

func run() -> void:
	if not await start_server("spa-island-porch-tours"):
		await finish_test("SPA_ISLAND_PORCH_PASSAGE_RESULT")
		return
	server.world.state.time = 14.25 * 150.0
	server.epoch = Time.get_unix_time_from_system() - server.world.state.time
	for index in 2:
		if not await new_connection(index):
			await finish_test("SPA_ISLAND_PORCH_PASSAGE_RESULT")
			return
	for island: String in Maps.IDS:
		await inspect_island(island)
	print("SPA_ISLAND_PORCH_EVIDENCE ", JSON.stringify(reports))
	await finish_test("SPA_ISLAND_PORCH_PASSAGE_RESULT")

func park_collectors(island: String, city: Node3D) -> Array[Vector3]:
	var entrance: Vector3 = Sites.entrance(island)
	var shore: Vector3 = Sites.shore_direction(island)
	var side: Vector3 = shore.cross(Vector3.UP)
	var positions: Array[Vector3] = []
	for index in 2:
		var pawn: CharacterBody3D = server.pawns[ids[index]]
		if pawn.get_parent() != city:
			pawn.reparent(city, false)
		pawn.world = city
		server.actors[ids[index]].state.map_id = island
		var foot: Vector3 = entrance + shore * .70 + side * (-1.2 if index == 0 else 1.2)
		foot.y += .040625
		place(index, foot)
		pawn.reset_network_motion()
		positions.append(foot)
	return positions

func inspect_island(island: String) -> void:
	var city: Node3D = server.maps[island]
	while not city.navigation.ready_for_paths:
		await physics_frame
	var sim: RefCounted = server.spa.clock(island)
	sim.reset()
	sim.bind(city)
	sim.rng.seed = 719 + Maps.IDS.find(island)
	sim.next_guest = 1000.0
	var entrance: Vector3 = Sites.entrance(island)
	var parked := park_collectors(island, city)
	for tick in 5:
		await physics_frame
	var site: Dictionary = server.spa_site(island)
	site.tips = 5
	var collected: Dictionary = await clients[0].request("spa_collect")
	var empty: Dictionary = await clients[1].request("spa_collect")
	if not check(collected.get("ok", false) and collected.get("amount", 0) == 5, island + " 箱边第一人实际领取"):
		return
	if not check(not empty.get("ok", false) and "箱里还没有小费" in empty.get("message", ""), island + " 箱边第二人看到空箱"):
		return
	var visits_before := int(site.visits)
	var residents := {}
	for npc: CharacterBody3D in city.npcs:
		residents[str(npc.name)] = npc
	var phases: Array[String] = []
	var who := ""
	var home := Vector3.ZERO
	var prior := Vector3.ZERO
	var crossing := Vector3.ZERO
	var nearest := INF
	var longest_step := 0.0
	var approach_travel := 0.0
	var return_travel := 0.0
	var routines: Array = []
	var returned := false
	var longest_stop := 0.0
	var current_stop := 0.0
	var used := false
	var settled := false
	var arrived := false
	var elapsed := 0.0
	sim.next_guest = 0.0
	for tick in 16200:
		# Preserve the authority's actual step and body positions while advancing an entire day's five hikes efficiently.
		if tick % 80 == 0:
			await physics_frame
		if not who.is_empty():
			sim.next_guest = 1000.0
		var did_settle: bool = sim.step(island, site, server.spa.active_uses(island), STEP)
		elapsed += STEP
		if sim.guests.is_empty():
			if not who.is_empty():
				var neighbor: CharacterBody3D = residents[who]
				returned = neighbor.position.distance_to(home) < .60 and not neighbor.has_meta("spa_visit")
				returned = returned and routines.all(func(driver: Node): return driver.is_physics_processing())
				break
			continue
		var guest: Dictionary = sim.guests[0]
		var actor: CharacterBody3D = guest.actor
		if who.is_empty():
			who = guest.key
			home = guest.origin
			prior = home
			routines = guest.routines.duplicate()
			if not check(residents.get(who) == actor and Visitors.is_ordinary(city.targets[who]), island + " 名册与来客为同一位普通居民"):
				return
		if guest.key != who:
			break
		var phase: String = guest.phase
		if phases.is_empty() or phase != phases.back():
			phases.append(phase)
		var step := actor.position.distance_to(prior)
		if phase == "return":
			return_travel += step
		elif phase == "approach":
			approach_travel += step
		longest_step = maxf(longest_step, step)
		if phase == "use" and not str(guest.id).is_empty() and not str(actor.get_meta("spa_action", "")).is_empty():
			used = true
		settled = settled or did_settle or int(site.visits) > visits_before
		if not arrived and Sites.within(island, actor.position):
			arrived = true
			crossing = actor.position
		if phase in ["approach", "exit", "return"] and actor.position.distance_to(entrance) < 8.0:
			current_stop = current_stop + STEP if step < .0001 else 0.0
			longest_stop = maxf(longest_stop, current_stop)
			for id in ids:
				var pawn: CharacterBody3D = server.pawns[id]
				var offset := pawn.position - actor.position
				if absf(offset.y) < 1.95:
					nearest = minf(nearest, Vector2(offset.x, offset.z).length())
		else:
			current_stop = 0.0
		prior = actor.position
		if current_stop > STOP_LIMIT:
			print("SPA_PORCH_BLOCKED ", island, " ", who, " ", phase, " ", actor.position, " next=", guest.track[guest.cursor])
			break
	var drift := 0.0
	for index in 2:
		var offset: Vector3 = server.pawns[ids[index]].position - parked[index]
		drift = maxf(drift, Vector2(offset.x, offset.z).length())
	var report := {
		"resident": who, "home": [home.x, home.y, home.z], "last": [prior.x, prior.y, prior.z],
		"first_crossing": [crossing.x, crossing.y, crossing.z], "phases": phases,
		"seconds": snappedf(elapsed, .01), "stationary_seconds_near_gate": snappedf(longest_stop, .01),
		"nearest_player_center_m": snappedf(nearest, .001), "greatest_step_m": snappedf(longest_step, .001),
		"approach_m": snappedf(approach_travel, .01), "return_m": snappedf(return_travel, .01),
		"players_moved_m": snappedf(drift, .001), "used": used, "settled": settled, "returned": returned,
		"reauthorized_routines": routines.size(), "visits_before": visits_before,
		"visits_after": int(site.visits), "tips_after": int(site.tips)
	}
	reports[island] = report
	print("SPA_PORCH_ISLAND ", island, " ", JSON.stringify(report))
	var whole_trip := arrived and used and settled and returned and int(site.visits) == visits_before + 1
	check(whole_trip and return_travel > 5 and approach_travel > 5, island + " 同一街坊进门、享用设施、结算并返街归位")
	check(drift < .12 and longest_step < .50 and longest_stop < STOP_LIMIT, island + " 双人静止收款，来客持续行走无跳位")
	sim.reset()
