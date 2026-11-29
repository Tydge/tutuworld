extends "res://tests/two_player_world.gd"

const DB = preload("res://scripts/services/game_data.gd")
const Session = preload("res://scripts/services/session.gd")
const Online = preload("res://scripts/city/online_world.gd")
const FIRST_APPLE := "jade_apple_0"
const SECOND_APPLE := "jade_apple_1"
const FIRST_ORANGE := "jade_orange_0"
const SECOND_ORANGE := "jade_orange_1"
const OLD_TREE := "city_orange_0"
const OLD_STATE := {"available":false, "respawn_at":1900., "generation":3}
var results: Dictionary = {}
var town: Node3D
var session: Node
var observer: Node

func same_resource(row: Dictionary, expected: Dictionary) -> bool:
	# Save files and remote snapshots encode integer generations as JSON numbers.
	return row.get("available") == expected.available and int(row.get("generation", -1)) == int(expected.generation) and absf(float(row.get("respawn_at", -1.)) - float(expected.respawn_at)) < .015

func detached_canopies() -> int:
	var count := 0
	for object_id in Node.get_orphan_node_ids():
		var node := instance_from_id(object_id) as Node
		if is_instance_valid(node) and node.name in ["WoodAndLeaves", "LeafShadows"]:
			count += 1
	return count

func run() -> void:
	var before_load := detached_canopies()
	var old_world := {"time":1200., "resources":{OLD_TREE:OLD_STATE}}
	var save := {"schema":1, "epoch":Time.get_unix_time_from_system()-1200., "world":old_world}
	if not await start_server("orchard-network", save):
		quit(1)
		return
	check(detached_canopies() == before_load, "Loading Jade leaves no orphaned fruit-tree geometry")
	session = Session.new()
	session.name = "Session"
	root.add_child(session)
	var solo: Dictionary = session.restore_state(old_world).state
	var fruit_ids: Array[String] = []
	var positions: Dictionary = {}
	for kind: String in ["apple", "orange"]:
		var trees: Array = DB.resources("jade").filter(func(row): return row.item == kind)
		if not check(trees.size() == 10, "Ten separate Jade trees with " + kind):
			await finish_test("JADE_ORCHARD_MULTIPLAYER")
			return
		for number in 10:
			var id := "jade_%s_%d" % [kind, number]
			var source: Dictionary = DB.resource(id)
			fruit_ids.append(id)
			if not check(source.get("item", "") == kind and server.maps.jade.targets.has(id), "A stable usable gathering site " + id):
				await finish_test("JADE_ORCHARD_MULTIPLAYER")
				return
			positions[Vector2(source.x, source.z)] = true
			check(solo.resources.get(id, {}).get("available", false) and server.state().resources.get(id, {}).get("available", false),
				"Both pre-orchard saves initialize " + id)
	check(positions.size() == 20, "Every tree has its own location")
	check(same_resource(solo.resources[OLD_TREE], OLD_STATE) and same_resource(server.state().resources[OLD_TREE], OLD_STATE),
		"Migration keeps the existing orange tree's cooldown and generation")
	for index in 2:
		if not await new_connection(index): quit(1); return
		place(index, Vector3(13., .2, 41.5))
		var trip: Dictionary = await clients[index].request("travel", {"destination":"jade"})
		if not check(trip.get("ok", false), "Take the boat to Jade"): quit(1); return
	await harvest_fruit(fruit_ids)
	if failures == 0:
		await cook_and_dine()
	if is_instance_valid(observer): observer.free()
	if is_instance_valid(town):
		while not town.navigation.ready_for_paths or not town.navigation.sampling_ready: await physics_frame
		town.free()
	session.free()
	await finish_test("JADE_ORCHARD_MULTIPLAYER")

func plant_position(index: int, id: String) -> void:
	var position: Vector3 = server.maps.jade.targets[id].position
	place(index, position + Vector3(-1.5 if index == 0 else 1.5, .05, 0.))

func submit(index: int, id: String) -> void:
	results[index] = await clients[index].request("gather", {"target":id})

func collect_pair(first: String, second: String) -> bool:
	results.clear()
	plant_position(0, first)
	plant_position(1, second)
	submit(0, first)
	submit(1, second)
	var deadline := Time.get_ticks_msec() + 6000
	while results.size() < 2 and Time.get_ticks_msec() < deadline: await process_frame
	return check(results.size() == 2, "Both simultaneous gather requests receive replies")

func finish_job(index: int) -> void:
	var job: Dictionary = server.actors[ids[index]].job
	# Scene loading can allow a short job to finish before its reply is read.
	# Resulting stock, cooldowns and released locks are checked by each caller.
	if not job.is_empty(): server.tick_actor(ids[index], float(job.duration) - float(job.elapsed) + .02)

func harvest_fruit(fruit_ids: Array[String]) -> void:
	if not await collect_pair(FIRST_APPLE, FIRST_APPLE): return
	if not check(int(results[0].ok) + int(results[1].ok) == 1, "Only one of two pickers wins the same apple tree"): return
	var winner := 0 if results[0].ok else 1
	var other := 1 - winner
	var apple_row := await observed_action(other, winner, "harvest_tree", "apple")
	check(not apple_row.is_empty(), "A second client sees apple picking on the tree")
	finish_job(winner)
	check(server.actors[ids[winner]].count("apple") > 0 and server.actors[ids[other]].count("apple") == 0,
		"Only the picker receives apples")
	var resources: Dictionary = server.state().resources
	var depleted: Dictionary = resources[FIRST_APPLE].duplicate()
	for tree: String in fruit_ids:
		check(resources[tree].available == (tree != FIRST_APPLE), "Only the selected tree changes: " + tree)
	if not await collect_pair(SECOND_APPLE, FIRST_ORANGE): return
	if not check(results[0].ok and results[1].ok, "Two different fruit trees can be picked at the same time"): return
	check(server.locks.has("jade:" + SECOND_APPLE) and server.locks.has("jade:" + FIRST_ORANGE), "Each tree owns its own lock")
	check(not (await observed_action(0, 1, "harvest_tree", "orange")).is_empty(), "Apple picker can see the orange picker's motion")
	finish_job(0)
	finish_job(1)
	check(not resources[FIRST_ORANGE].available and not resources[SECOND_APPLE].available and resources[SECOND_ORANGE].available, "Independent apple and orange trees deplete independently")
	plant_position(1, SECOND_ORANGE)
	var start: Dictionary = await clients[1].request("gather", {"target":SECOND_ORANGE})
	if not check(start.get("ok", false), "Start a fresh tree before disconnect"): return
	var oranges: int = server.actors[ids[1]].count("orange")
	await disconnect_player(1)
	if not await new_connection(1): return
	var restored: Dictionary = snapshots[1].get("state", {}).get("resources", {})
	check(same_resource(restored.get(FIRST_APPLE, {}), depleted) and restored.get(SECOND_ORANGE, {}).get("available", false),
		"Reconnection preserves the earlier cooldown and cancels unfinished picking")
	check(not server.locks.has("jade:" + SECOND_ORANGE) and server.actors[ids[1]].count("orange") == oranges, "Disconnect leaves no stale lock or unearned fruit")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(server.save_path))
	check(same_resource(saved.world.resources[FIRST_APPLE], depleted) and not saved.characters[ids[0]].has("resources"), "World storage owns the fruit cooldown")
	var early: String = FIRST_APPLE if resources[FIRST_APPLE].respawn_at < resources[SECOND_APPLE].respawn_at else SECOND_APPLE
	var later: String = SECOND_APPLE if early == FIRST_APPLE else FIRST_APPLE
	server.world.tick(float(resources[early].respawn_at) - float(server.state().time) + .01)
	check(resources[early].available and not resources[later].available and int(resources[early].generation) == 1,
		"The first tree's regrowth does not reset the second tree")

func disconnect_player(index: int) -> void:
	clients[index].close()
	var deadline := Time.get_ticks_msec() + 4000
	while server.actors.has(ids[index]) and Time.get_ticks_msec() < deadline: await process_frame
	check(not server.actors.has(ids[index]), "Server finishes disconnect cleanup")
	clients[index].queue_free()

func observed_action(viewer: int, actor: int, action: String, item: String) -> Dictionary:
	var deadline := Time.get_ticks_msec() + 2500
	while Time.get_ticks_msec() < deadline:
		var row: Dictionary = received[viewer].get(ids[actor], {})
		if row.get("action", "") == action and row.get("job", {}).get("item", "") == item:
			return row
		await process_frame
	return {}

func cook_and_dine() -> void:
	# The winner of the first concurrent pick may be either player. Gather
	# any remaining apples before taking the ingredients back to the kitchen.
	var necessary_apples := 0
	for recipe_id: String in ["apple_cream", "apple_crisp"]:
		necessary_apples += int(DB.recipe(recipe_id).get("ingredients", {}).get("apple", 0))
	for number in range(2, 10):
		if server.actors[ids[0]].count("apple") >= necessary_apples: break
		var tree := "jade_apple_%d" % number
		plant_position(0, tree)
		var picking: Dictionary = await clients[0].request("gather", {"target":tree})
		if not check(picking.get("ok", false), "Pick enough fresh apples for both dishes"): return
		finish_job(0)
	for index in 2:
		place(index, Vector3(0., 2.12, 203.))
		var trip: Dictionary = await clients[index].request("travel", {"destination":"city"})
		if not check(trip.get("ok", false), "Return from Jade carrying the harvest"): return
	town = load("res://scenes/city.tscn").instantiate()
	session.create_character("食堂旁观客", "panda", "bow_rose")
	root.add_child(town)
	while town.preparing or town.camera == null: await process_frame
	session.active = false
	town.bunny.set_physics_process(false)
	observer = Online.new()
	observer.city = town
	observer.session = session
	var cook = server.actors[ids[0]]
	cook.state.skills.cooking = 8
	cook.state.skill_experience.cooking = 1800
	var host: Node3D = server.maps.city
	place(1, Vector3(34., .2, -18.))
	for recipe_id: String in ["apple_cream", "apple_crisp"]:
		var recipe := DB.recipe(recipe_id)
		if not check(recipe.get("output", "") == "food_" + recipe_id and recipe.get("ingredients", {}).get("apple", 0) > 0, "Cookbook entry uses apples: " + recipe_id): return
		var dish: String = recipe.output
		for material: String in recipe.ingredients:
			if material != "apple": cook.add(material, int(recipe.ingredients[material]))
		var apples: int = cook.count("apple")
		place(0, host.targets.kitchen.position)
		var made: Dictionary = await clients[0].request("craft", {"target":"kitchen", "recipe":recipe_id})
		if not check(made.get("ok", false), "Cook at the actual kitchen: " + recipe_id + " " + str(made.get("message", ""))): return
		finish_job(0)
		check(cook.count(dish) == 1 and apples - cook.count("apple") == int(recipe.ingredients.apple), "One dish consumes the recipe's actual harvested apples")
		cook.state.stamina = 30.
		place(0, host.targets.dining.position)
		var serving: Dictionary = await clients[0].request("eat", {"target":"dining", "item":dish})
		if not check(serving.get("ok", false), "Sit at the table to eat " + dish): return
		if recipe_id == "apple_crisp":
			await disconnect_player(1)
			if not await new_connection(1): return
		var packet := await observed_action(1, 0, "eat", dish)
		if not check(packet.get("pose", {}).get("kind", "") == "eat", "An observer or returning observer sees the ongoing meal"): return
		server.actors[ids[0]].job.elapsed = 2.88
		var deadline := Time.get_ticks_msec() + 2500
		while float(received[1].get(ids[0], {}).get("job", {}).get("elapsed", 0.)) < 2.88 and Time.get_ticks_msec() < deadline:
			await process_frame
		packet = received[1][ids[0]]
		if not observer.replicas.has(ids[0]): observer.make_replica(packet)
		observer.motion[ids[0]] = packet
		observer._process(0.)
		var rendered: Dictionary = observer.replicas[ids[0]]
		check(is_instance_valid(rendered.meal) and rendered.meal.get_meta("item", "") == dish and rendered.meal.get_meta("portion", -1) == 2 and rendered.props.prop.visible,
			"The actual network packet renders the dish, eaten portions and hand prop: " + dish)
		finish_job(0)
		check(cook.count(dish) == 0 and not server.locks.has("city:dining"), "The meal settles once and releases its table")
		deadline = Time.get_ticks_msec() + 2500
		while received[1].get(ids[0], {}).get("action", "") == "eat" and Time.get_ticks_msec() < deadline:
			await process_frame
		observer.motion[ids[0]] = received[1][ids[0]]
		observer._process(0.)
		check(rendered.meal == null and not rendered.props.prop.visible, "Observer clears the plate and utensil at completion")
