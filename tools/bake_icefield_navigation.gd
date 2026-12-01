extends SceneTree
## Survey the shipped island with its permanent fixtures and an empty building layout.
func _initialize() -> void:
	bake.call_deferred()

func bake() -> void:
	var session:=preload("res://scripts/services/session.gd").new()
	session.name="Session"
	session.test_mode=true
	root.add_child(session)
	session.create_character("雪镇勘测员","bunny","scarf_red")
	session.state().map_id="icefield"
	var island:=preload("res://scenes/icefield.tscn").instantiate()
	island.set_meta("survey_icefield",true)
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
	var valid:bool=nav.component_of.size()>bounds.get_area()/4
	for resident in island.RESIDENTS:
		var driver:Node=island.targets[resident.id].node.get_node("WinterWander")
		valid=valid and not nav.path_between(driver.bunny.position,driver.route[0]).is_empty()
	if not valid:
		push_error("The icefield survey does not connect the residents to the town.")
		quit(1)
		return
	var result:=Resource.new()
	result.set_meta("navigation_heights",heights)
	result.set_meta("navigation_components",components)
	result.set_meta("navigation_bounds",bounds)
	var status:=ResourceSaver.save(result,"res://scenes/winter/walk_grid.res",ResourceSaver.FLAG_COMPRESS)
	print("ICEFIELD_SURVEY cells=",bounds.get_area()," walkable=",nav.component_of.size()," result=",status)
	island.free()
	session.free()
	quit(status)
