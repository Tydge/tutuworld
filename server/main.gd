extends SceneTree
func _initialize() -> void:
	Engine.max_fps=60
	Engine.physics_ticks_per_second=60
	var server=load("res://server/world_server.gd").new()
	server.motion_slots=6
	root.add_child.call_deferred(server)
