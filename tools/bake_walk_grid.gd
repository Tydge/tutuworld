extends SceneTree
## Survey the shipped island with its permanent fixtures and an empty building layout.
const Driver=preload("res://scripts/city/npc_driver.gd")
func _initialize() -> void:
	bake.call_deferred()

func bake() -> void:
	var map_id := "icefield"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--map="):map_id=arg.trim_prefix("--map=")
	var surveys: Dictionary=preload("res://scripts/city/wander_navigation.gd").SURVEYS
	if not surveys.has(map_id):
		push_error("No separate walk survey for "+map_id)
		quit(1)
		return
	var session:=preload("res://scripts/services/session.gd").new()
	session.name="Session"
	session.test_mode=true
	root.add_child(session)
	session.create_character("街道勘测员","bunny","scarf_red")
	session.state().map_id=map_id
	var scene:PackedScene=load(preload("res://scripts/services/map_routes.gd").scene(map_id))
	var island:=scene.instantiate()
	island.set_meta("survey_static_ground",true)
	root.add_child(island)
	var nav:Node=island.navigation
	while not nav.ready_for_paths:
		await physics_frame
	var bounds:Rect2i=nav.map_bounds
	var heights:=PackedFloat32Array()
	var components:=PackedInt32Array()
	heights.resize(bounds.get_area())
	heights.fill(-INF)
	components.resize(bounds.get_area())
	components.fill(-1)
	for cell:Vector2i in nav.component_of:
		var offset:=cell-bounds.position
		var index:=offset.y*bounds.size.x+offset.x
		heights[index]=nav.floor_heights[cell]
		components[index]=nav.component_of[cell]
	var valid:bool=not nav.component_of.is_empty()
	for actor in island.npcs:
		for driver in actor.get_children():
			if driver is Driver:
				var cell:Vector2i=nav.closest_free(actor.position)
				valid=valid and nav.component_of.has(cell)
				if not driver.route.is_empty():valid=valid and not nav.path_between(actor.position,driver.route[0]).is_empty()
	if map_id=="icefield":valid=valid and nav.component_of.size()>bounds.get_area()/4
	if not valid:
		push_error("The "+map_id+" survey does not connect the residents to the town.")
		quit(1)
		return
	var result:=Resource.new()
	result.set_meta("navigation_heights",heights)
	result.set_meta("navigation_components",components)
	result.set_meta("navigation_bounds",bounds)
	var status:=ResourceSaver.save(result,surveys[map_id],ResourceSaver.FLAG_COMPRESS)
	print("WALK_SURVEY map=",map_id," cells=",bounds.get_area()," walkable=",nav.component_of.size()," result=",status)
	island.queue_free()
	await process_frame
	session.queue_free()
	# The real island starts ambience. Allow the audio thread to release its streams.
	var drained_at:=Time.get_ticks_msec()+200
	while Time.get_ticks_msec()<drained_at:await process_frame
	quit(status)
