extends SceneTree
## Compare the same loaded shore after repeated trips using the player's real ferry lifecycle.
const Session=preload("res://scripts/services/session.gd")
const Routes=preload("res://scripts/services/map_routes.gd")
const Ferry=preload("res://scripts/valley/boat_travel.gd")
const Evidence=preload("res://tests/test_support.gd")
var session:Node
var checkpoints:Array[Dictionary]=[]
var empty_views:Array[Dictionary]=[]
var ferry_times:Array[Dictionary]=[]
var disposal_times:Array[float]=[]
var failed:=false

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if not OS.get_cmdline_user_args().has("--test") or DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.size=Vector2i(960,600)
	session=Session.new()
	session.name="Session"
	root.add_child(session)
	session.create_character("群岛往返验收","bunny","scarf_red")
	session.settings.background_throttle=false
	session.settings.sound=false
	session.settings.reduce_motion=true
	session.state().coins=1000
	session.state().player_position=Routes.arrival("city")
	session.set_testing_time(15,20)
	change_scene_to_file(Routes.scene("city"))
	await scene_changed
	await settle_map()
	var inspect_disposal:=OS.get_cmdline_user_args().has("--compare-empty")
	var circuits:=6 if inspect_disposal else 3
	for circuit in circuits:
		for destination:String in ["icefield","valley","jade","aegean"]:
			if not await cross(destination) or not await cross("city"):
				failed=true
				break
		if failed:break
		session.set_testing_time(15,20)
		current_scene.yaw=.4
		current_scene.pitch=.35
		current_scene.distance_=12.
		for frame in 45:await RenderingServer.frame_post_draw
		var sample:=measure(circuit)
		checkpoints.append(sample)
		print("SPA_RETURN_MEMORY ",JSON.stringify(sample))
		if inspect_disposal:
			await unload_island()
			var empty:=measure(circuit)
			empty_views.append(empty)
			print("SPA_EMPTY_RETURN_MEMORY ",JSON.stringify(empty))
			if circuit+1<circuits:
				session.state().player_position=Routes.arrival("city")
				change_scene_to_file(Routes.scene("city"))
				await scene_changed
				await settle_map()
	if checkpoints.size()!=circuits or ferry_times.size()!=circuits*8:failed=true
	for sample:Dictionary in checkpoints:
		if sample.unparented_nodes!=0:
			print("FAIL unattached nodes after returning by ferry ",JSON.stringify(sample))
			failed=true
	if inspect_disposal and empty_views.size()>=3:
		var sustained:=true
		for i in range(empty_views.size()-2,empty_views.size()):
			if int(empty_views[i].texture_bytes)<=int(empty_views[i-1].texture_bytes):sustained=false
		if sustained:
			print("FAIL textures kept growing after unloading the last three circuits")
			failed=true
	await unload_island()
	if is_instance_valid(session):session.queue_free()
	for i in 32:await RenderingServer.frame_post_draw
	var result:={"rendering_method":RenderingServer.get_current_rendering_method(),"gpu":RenderingServer.get_video_adapter_name(),"maps_per_circuit":["city","icefield","city","valley","city","jade","city","aegean","city"],"city_after_each_circuit":checkpoints,"after_unloading_each_circuit":empty_views,"after_disposal":measure(-1),"ferries":ferry_times,"disposal_ms":disposal_times}
	var file:=FileAccess.open(Evidence.output_dir().path_join("crossmap-residency.json"),FileAccess.WRITE)
	if file:file.store_string(JSON.stringify(result,"  "))
	print("SPA_RETURN_MEMORY_RESULT ","FAIL" if failed else "PASS"," ",JSON.stringify(result))
	quit(1 if failed else 0)

func unload_island() -> void:
	if not is_instance_valid(current_scene):return
	var city:=current_scene
	city.paused=true
	city.preparing=true
	city.bunny.can_move=false
	city.bunny.velocity=Vector3.ZERO
	session.active=false
	city.navigation.stop_for_departure()
	city.process_mode=Node.PROCESS_MODE_DISABLED
	await process_frame
	var before:=Time.get_ticks_usec()
	await preload("res://scripts/city/scene_departure.gd").dispose(city,true)
	disposal_times.append((Time.get_ticks_usec()-before)/1000.)
	for i in 32:await RenderingServer.frame_post_draw

func settle_map() -> void:
	while is_instance_valid(current_scene) and (current_scene.preparing or not is_instance_valid(current_scene.bunny) or not current_scene.navigation.ready_for_paths):await process_frame
	for i in 12:await physics_frame

func cross(destination:String) -> bool:
	var city:=current_scene
	var origin:String=city.map_id
	var departure:Vector3=city.targets["boat"].position
	city.bunny.position=departure+Vector3.UP*.05
	city.bunny.velocity=Vector3.ZERO
	city.bunny.reset_physics_interpolation()
	session.set_player_position(city.bunny.position)
	var previous_world:WeakRef=weakref(city)
	var previous_bunny:WeakRef=weakref(city.bunny)
	var previous_neighbor:WeakRef=weakref(city.npcs[0]) if not city.npcs.is_empty() else null
	var wallet_before:int=session.state().coins
	var departure_tick:=Time.get_ticks_usec()
	await Ferry.go(city,destination)
	if not is_instance_valid(current_scene) or current_scene.map_id!=destination:
		print("FAIL paid ferry did not reach ",destination," from ",origin," at ",departure)
		return false
	var elapsed_ms:=(Time.get_ticks_usec()-departure_tick)/1000.
	await settle_map()
	var wallet_after:int=session.state().coins
	var fare:=10 if origin=="city" else 0
	var old_cleared:bool=previous_world.get_ref()==null and previous_bunny.get_ref()==null and (previous_neighbor==null or previous_neighbor.get_ref()==null)
	var arrival:={"from":origin,"to":destination,"ms":elapsed_ms,"fare_paid":wallet_before-wallet_after,"wallet_after":wallet_after,"old_map_player_and_original_resident_released":old_cleared}
	ferry_times.append(arrival)
	print("SPA_FERRY_TRANSITION ",origin," -> ",destination," ",JSON.stringify(arrival))
	if not old_cleared or wallet_before-wallet_after!=fare:
		print("FAIL old island, avatar or resident remains, or sailing charged a wrong fare ",JSON.stringify(arrival))
		return false
	return true

func measure(circuit:int) -> Dictionary:
	var sample:={
		"circuit":circuit+1,
		"texture_bytes":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED),
		"render_buffer_bytes":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED),
		"video_bytes":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
		"drawn_objects":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		"resources":int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"nodes":get_node_count(),
		"unparented_nodes":int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	}
	if RenderingServer.has_method("texture_debug_usage"):
		var textures:Array=RenderingServer.call("texture_debug_usage")
		sample["reported_textures"]=textures.size()
	return sample
