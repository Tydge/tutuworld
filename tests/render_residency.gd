extends SceneTree
## Per-map and engine-only controls for the OpenGL renderer's retained texture count.
const Routes=preload("res://scripts/services/map_routes.gd")
var session:Node
var series:Dictionary={}
var disposal_ms:=0.
func _initialize()->void:run.call_deferred()
func run()->void:
	if not OS.get_cmdline_user_args().has("--test"):quit(2);return
	root.size=Vector2i(640,400)
	if OS.get_cmdline_user_args().has("--minimal"):
		for variant:String in ["empty_viewport","color_sky","procedural_sky","sky_viewport"]:
			for lap in 5:await minimal(variant,lap)
	else:
		session=load("res://scripts/services/session.gd").new();session.name="Session";root.add_child(session)
		session.create_character("地图贴图复验","bunny","scarf_red")
		session.settings.background_throttle=false;session.settings.sound=false
		var maps:Array=["city","valley","icefield","jade","aegean"]
		for arg:String in OS.get_cmdline_user_args():
			if arg.begins_with("--only-map="):maps=[arg.trim_prefix("--only-map=")]
		for key:String in maps:
			if not ResourceLoader.exists("res://scenes/"+key+".tscn"):continue
			for lap in 4:await island(key,lap)
		if is_instance_valid(session):session.queue_free()
	await drain()
	print("RENDER_RESIDENCY_RESULT ",JSON.stringify(series));quit()
func drain()->void:
	for frame in 16:await RenderingServer.frame_post_draw
func capture(key:String,lap:int,phase:String)->void:
	var row:={"lap":lap,"phase":phase,"textures":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED),"buffers":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED),"resources":int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),"nodes":get_node_count(),"disposal_ms":disposal_ms if phase=="unloaded" else 0.}
	if not series.has(key):series[key]=[]
	series[key].append(row)
	print("VRAM_PROBE ",key," ",JSON.stringify(row))
func island(key:String,lap:int)->void:
	session.state().map_id=key;session.state().player_position=Routes.arrival(key);session.set_testing_time(16,0)
	change_scene_to_file(Routes.scene(key));await scene_changed
	var city:=current_scene
	while city.preparing or not is_instance_valid(city.camera) or not city.navigation.ready_for_paths:await process_frame
	await drain();capture(key,lap,"drawn")
	city.preparing=true;city.paused=true;city.bunny.can_move=false;session.active=false
	city.navigation.stop_for_departure();city.process_mode=Node.PROCESS_MODE_DISABLED;await process_frame
	var before_disposal:=Time.get_ticks_usec()
	if ResourceLoader.exists("res://scripts/city/scene_departure.gd"):
		var departure:=load("res://scripts/city/scene_departure.gd")
		await departure.dispose(city,true)
	else:
		current_scene=null
		city.queue_free()
	disposal_ms=(Time.get_ticks_usec()-before_disposal)/1000.
	await drain();capture(key,lap,"unloaded")
func minimal(variant:String,lap:int)->void:
	var holder:=Node3D.new();root.add_child(holder)
	var stage:Node=holder
	if variant in ["empty_viewport","sky_viewport"]:
		var surface:=SubViewport.new();surface.size=Vector2i(128,128);surface.own_world_3d=true;surface.render_target_update_mode=SubViewport.UPDATE_ALWAYS;holder.add_child(surface);stage=surface
	if variant!="empty_viewport":
		var sun:=WorldEnvironment.new();sun.environment=Environment.new();stage.add_child(sun)
		if variant=="color_sky":sun.environment.background_mode=Environment.BG_COLOR
		else:
			sun.environment.background_mode=Environment.BG_SKY
			sun.environment.sky=Sky.new();sun.environment.sky.radiance_size=Sky.RADIANCE_SIZE_64
			sun.environment.sky.sky_material=ProceduralSkyMaterial.new()
	var camera:=Camera3D.new();stage.add_child(camera);camera.current=true
	await drain();capture(variant,lap,"drawn");holder.queue_free();await drain();capture(variant,lap,"unloaded")
