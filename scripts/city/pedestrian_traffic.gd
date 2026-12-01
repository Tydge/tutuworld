extends Node
## Keep local residents aware of approaching players, including at thresholds.
var city: Node3D
var next_sample:=0.0
var open_passage: Callable

func _physics_process(delta:float) -> void:
	next_sample-=delta
	if next_sample<=0.:
		next_sample=.4
		refresh_neighbours()

func refresh_neighbours() -> void:
	# In 0.4s even two oncoming residents travel less than 1.4m between samples.
	var players: Array=city.online_players() if city.has_method("online_players") else [city.bunny]
	var cells: Dictionary={}
	for actor in city.npcs:
		if open_passage.is_valid():
			var solid: bool=not open_passage.call(actor.position)
			if actor.get_collision_layer_value(2)!=solid:actor.set_collision_layer_value(2,solid)
		var cell:=Vector2i(floori(actor.position.x/6.),floori(actor.position.z/6.))
		if not cells.has(cell):cells[cell]=[]
		cells[cell].append(actor)
	for actor in city.npcs:
		var driver: Node=actor.get_node_or_null("NeighbourWalk")
		if not driver:continue
		var cell:=Vector2i(floori(actor.position.x/6.),floori(actor.position.z/6.))
		driver.local_neighbours.clear()
		driver.nearby_players.clear()
		for player: CharacterBody3D in players:
			if is_instance_valid(player) and player.position.distance_squared_to(actor.position)<81.:driver.nearby_players.append(player)
		for x in range(-1,2):
			for z in range(-1,2):
				var key:=cell+Vector2i(x,z)
				if cells.has(key):driver.local_neighbours.append_array(cells[key])
		driver.use_local_neighbours=true
