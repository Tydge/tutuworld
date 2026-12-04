extends SceneTree
## Walk a normal character off each existing shore and onto the public bath's deck.
const Routes = preload("res://scripts/services/map_routes.gd")
const Sites = preload("res://scripts/spa/sites.gd")
const Land=preload("res://scripts/building/parcels.gd")
const DB=preload("res://scripts/services/game_data.gd")
const Valley=preload("res://scripts/valley/valley_layout.gd")
const Ice=preload("res://scripts/icefield/icefield_layout.gd")
const Jade=preload("res://scripts/jade/layout.gd")
const Aegean=preload("res://scripts/aegean/layout.gd")
const SpaPaths=preload("res://scripts/spa/paths.gd")
const Session = preload("res://scripts/services/session.gd")
const FrameTrace=preload("res://tests/fixtures/spa_frame_trace.gd")
const BathCheck=preload("res://tests/fixtures/spa_bathing_evidence.gd")
const ArrivalWatch=preload("res://tests/fixtures/spa_arrival_watch.gd")
const ArrivalTrace=preload("res://tests/fixtures/spa_journey_trace.gd")
const Evidence = preload("res://tests/test_support.gd")
var session: Node
var island: Node3D
var failures: Array[String] = []
var frames: Array[float] = []
var prior_tick := 0
var slow_frames:Array[Dictionary]=[]
var trace:FrameTrace
var frame_reports := {}
var guest_windows:Array[Dictionary]=[]
var recent_deltas:Array[float]=[]
var previous_guests:Dictionary={}
var wait_start_ms := -1
var tour_start_ms := 0
var remaining_guest_frames:=0
var guest_time:=0
var entry_40m:Dictionary={}
var entry_frames:=0
var last_distance:=INF
var ice_snowman_clearance:=INF
var ice_street_encounters:Dictionary={}
var native_key_dir := ""
var key_request := 0
var key_messages: Array[Dictionary] = []
var native_window_w_down := 0
var native_window_w_up := 0
var native_other_key_count := 0


func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if not OS.get_cmdline_user_args().has("--test") or (DisplayServer.get_name()=="headless" and not OS.get_cmdline_user_args().has("--route-only")):
		push_error("Run spa_island_walk through tools/dev.py test with a graphics device.")
		quit(2)
		return
	root.size=Vector2i(1280,800)
	session=Session.new()
	session.name="Session"
	root.add_child(session)
	session.create_character("温泉探路","bunny","scarf_red")
	session.settings.background_throttle=false
	session.settings.render_quality="balanced"
	session.settings.sound=false
	session.set_testing_time(16,10)
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--native-key-dir="):native_key_dir=arg.trim_prefix("--native-key-dir=")
		if arg.begins_with("--tour-clock="):
			var clock_text:=arg.trim_prefix("--tour-clock=").split(":")
			if clock_text.size()==2:session.set_testing_time(int(clock_text[0]),int(clock_text[1]))
	Engine.max_fps=60
	if not native_key_dir.is_empty():
		root.window_input.connect(func(event:InputEvent):
			if not event is InputEventKey or key_request==0:return
			if event.keycode!=KEY_W and event.physical_keycode!=KEY_W:
				native_other_key_count+=1
			elif event.pressed:native_window_w_down+=1
			else:native_window_w_up+=1)
	if OS.get_cmdline_user_args().has("--verify-key-delivery"):
		await verify_key_delivery()
		return
	for map_id: String in Routes.IDS:
		if not OS.get_cmdline_user_args().has("--map-only") or OS.get_cmdline_user_args().has("--map="+map_id):await tour(map_id)
	for voice_class:String in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
		for voice:Node in root.find_children("*",voice_class,true,false):voice.stop()
	if is_instance_valid(current_scene):
		current_scene.queue_free()
		await process_frame
	if is_instance_valid(session):session.queue_free()
	await process_frame
	await process_frame
	# The audio mixer runs on wall time even in an accelerated physics-only pass.
	var drain_until:=Time.get_ticks_msec()+210
	while Time.get_ticks_msec()<drain_until:await process_frame
	var report := {"gpu":RenderingServer.get_video_adapter_name(), "viewport":str(root.size),"views":frame_reports,"failures":failures}
	var file:=FileAccess.open(Evidence.output_dir().path_join("promenades.json"),FileAccess.WRITE)
	if file:file.store_string(JSON.stringify(report,"  "))
	print("SPA_ISLAND_WALK_RESULT ","PASS" if failures.is_empty() else "FAIL"," ",JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

func tour(map_id: String) -> void:
	var center: Vector3=Sites.center(map_id)
	var gate: Vector3=Sites.entrance(map_id)
	var shore: Vector3=Sites.approach(map_id)
	var outward: Vector3=Sites.shore_direction(map_id)
	var start:=landmark(map_id)+Vector3.UP*.10
	session.state().map_id=map_id
	session.state().player_position=[start.x,start.y,start.z]
	change_scene_to_file(Routes.scene(map_id))
	await scene_changed
	island=current_scene
	var deadline:=Time.get_ticks_msec()+90000
	while Time.get_ticks_msec()<deadline and (island.preparing or not is_instance_valid(island.camera) or not island.navigation.ready_for_paths):
		await physics_frame
	if not check(is_instance_valid(island.get("spa")),map_id+" map loads its actual public bath"):
		return
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--resident-seed="):session.local_baths.clock(map_id).rng.seed=int(arg.trim_prefix("--resident-seed="))
	check(Sites.bounds(map_id).size==Vector2(40,40),map_id+" editable area is 40 by 40 metres")
	check_clearing(map_id)
	var surface:=island.get_world_3d().direct_space_state
	var supported:=0
	for x in [-19.,-10.,0.,10.,19.]:
		for z in [-19.,-10.,0.,10.,19.]:
			var p:=center+Vector3(x,0,z)
			var probe:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*.045,p+Vector3.DOWN*.18,8)
			var hit:=surface.intersect_ray(probe)
			if not hit.is_empty() and absf(hit.position.y-center.y)<.025:supported+=1
	check(supported==25,"%s has a grounded, level deck at %d / 25 samples, including all four corners" % [map_id,supported])
	island.bunny.position=start
	island.bunny.velocity=Vector3.ZERO
	island.bunny.reset_physics_interpolation()
	for i in 20:await physics_frame
	var settled: Vector3=island.bunny.position
	if not check(settled.distance_to(start)<2. and island.bunny.is_on_floor(),"%s shore joins the original walkable land, spawned=%s settled=%s"%[map_id,start,settled]):
		return
	# Use ordinary movement, not a teleport onto the platform, and stay off the gate furniture.
	ice_snowman_clearance=INF
	ice_street_encounters.clear()
	var route:=public_route(map_id,start,shore)
	if not check(route.size()>1,map_id+" original landmark connects to the public gate"):return
	guest_windows=[];recent_deltas=[];guest_time=0;remaining_guest_frames=0;previous_guests=original_bodies_in_garden()
	tour_start_ms=Time.get_ticks_msec();wait_start_ms=-1
	entry_40m={};entry_frames=0;last_distance=island.bunny.position.distance_to(center)
	if not OS.get_cmdline_user_args().has("--route-only"):RenderingServer.frame_post_draw.connect(guest_frame)
	island.bunny.run_enabled=true
	for waypoint:Vector3 in route:
		if not check(await walk_to(waypoint,480),map_id+" existing public route reaches "+str(waypoint)):
			if RenderingServer.frame_post_draw.is_connected(guest_frame):RenderingServer.frame_post_draw.disconnect(guest_frame)
			return
	var through:=gate-outward*7.
	var reachable:=await walk_to(through,900)
	if reachable and OS.get_cmdline_user_args().has("--headless-resident-traffic"):
		for tick in 9000:
			if BathCheck.garden_visitors(island)>0:break
			await physics_frame
		check(BathCheck.garden_visitors(island)>0,map_id+" 原居民实际到场后再做街道会车检查")
		for tick in 635:await physics_frame
	var arrival_report:Dictionary={}
	if reachable and not OS.get_cmdline_user_args().has("--route-only"):
		arrival_report=await observe_arrival(map_id)
		check(arrival_report.observed,map_id+" 采到真实地图居民走进40米庭院当帧")
	if RenderingServer.frame_post_draw.is_connected(guest_frame):RenderingServer.frame_post_draw.disconnect(guest_frame)
	if not check(reachable,map_id+" can walk from original shore through the gate on to dry spa pavement"):return
	var standing := Sites.within(map_id,island.bunny.position) and absf(island.bunny.position.y-center.y)<.25
	check(standing,map_id+" remains on platform after running onto it")
	if OS.get_cmdline_user_args().has("--first-seat"):
		frame_reports[map_id]=await preload("res://tests/fixtures/spa_first_seat.gd").new().watch(self,island,outward)
	elif not OS.get_cmdline_user_args().has("--route-only"):await benchmark(map_id,outward)
	if frame_reports.has(map_id):frame_reports[map_id].resident_arrival=arrival_report
	if not check(await walk_to(shore,900),map_id+" can return to the original approach on foot"):return
	route.reverse()
	for waypoint:Vector3 in route:
		if not check(await walk_to(waypoint,480),map_id+" return path reaches "+str(waypoint)):return
	check(await walk_to(start,500),map_id+" returns on foot to the starting public landmark")
	if map_id=="icefield":
		var radius:=.68+float(island.bunny.rig_profile.head_radii.x)
		check(ice_snowman_clearance>radius+.20,"冰原商街实走与原雪人中心最近 %.3f 米，给头部及雪人实体留足通道"%ice_snowman_clearance)
		print("SPA_STREET_ENCOUNTERS ",JSON.stringify(ice_street_encounters))
		if frame_reports.has(map_id):
			frame_reports[map_id].snowman_center_min_distance_m=ice_snowman_clearance
			frame_reports[map_id].street_encounters=ice_street_encounters.duplicate(true)


func benchmark(map_id:String,outward:Vector3) -> void:
	var before_position: Vector3=island.bunny.position
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--pan-clock="):
			var parts:=arg.trim_prefix("--pan-clock=").split(":")
			var target:=float(parts[0])+float(parts[1])/60.
			var deadline:=Time.get_ticks_msec()+230000
			while fposmod(float(session.state().time)/150.,24.)<target and Time.get_ticks_msec()<deadline:
				await physics_frame
	if not native_key_dir.is_empty():
		root.mode=Window.MODE_WINDOWED
		for frame in 15:await process_frame
		root.size=Vector2i(1280,800)
		root.grab_focus()
		for frame in 4:await process_frame
	island.distance_=13.
	island.pitch=.36
	island.yaw=atan2(outward.x,outward.z)+.21
	var detailed:=OS.get_cmdline_user_args().has("--long-pan")
	var game_hour_at_start:=fposmod(float(session.state().time)/150.,24.)
	if detailed:RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	for i in 36:await RenderingServer.frame_post_draw
	var file:=Evidence.output_dir().path_join(map_id+".png")
	check(root.get_texture().get_image().save_png(file)==OK,map_id+" saved in-world entrance screenshot")
	prior_tick=0
	frames.clear()
	slow_frames.clear()
	if detailed:
		trace=FrameTrace.new();trace.begin(island)
	RenderingServer.frame_post_draw.connect(measure_frame)
	for i in (600 if detailed else 150):
		island.yaw+=.002
		await RenderingServer.frame_post_draw
	RenderingServer.frame_post_draw.disconnect(measure_frame)
	frames.sort()
	var sum:=0.
	for ms: float in frames:sum+=ms
	var row:={"samples":frames.size(),"fps":1000.*frames.size()/sum,"p95_ms":frames[ceili(frames.size()*.95)-1],"max_ms":frames[-1],"over_50ms":frames.filter(func(ms):return ms>50.).size(),"scale_3d":root.scaling_3d_scale,"location":str(before_position),"entry_40m":entry_40m,"guest_arrivals_on_approach":guest_windows}
	row.game_hour_at_pan_start=game_hour_at_start
	row.visible_residents=island.npcs.filter(func(a:CharacterBody3D):return a.is_visible_in_tree()).size()
	if detailed:
		row["p99_ms"]=frames[ceili(frames.size()*.99)-1]
		row["slow_frames"]=slow_frames.duplicate(true)
		if OS.get_cmdline_user_args().has("--trace-street-bodies"):
			row.stationary_displayed_positions=trace.body_summary()
			row.window={"display":OS.get_environment("TUTU_QA_DISPLAY"),"mode":root.mode,"focus_at_end_of_pan":root.has_focus(),
				"viewport_size":str(root.size),"os_window_pixels":str(DisplayServer.window_get_size())}
		trace.finish();row["slow_frame_context"]=trace.windows.duplicate(true);trace=null
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),false)
	if OS.get_cmdline_user_args().has("--trace-street-bodies"):
		row.real_input_walk=await garden_input_sample(map_id,before_position)
	frame_reports[map_id]=row
	print("SPA_WALK_PERFORMANCE ",map_id," ",JSON.stringify(row))
	check(row.p95_ms<=25. and row.max_ms<=50.,map_id+" playable camera pan P95 ≤25 ms and all frames ≤50 ms")

func garden_input_sample(map_id:String,origin:Vector3) -> Dictionary:
	var heading:Vector3=Sites.center(map_id)-origin
	heading.y=0.
	heading=heading.normalized()
	var probe:=FrameTrace.new()
	root.get_texture().get_image().save_png(Evidence.output_dir().path_join(map_id+"-keyboard-before.png"))
	probe.begin(island)
	var counter:={"tick":0,"last":Time.get_ticks_usec(),"frames":[]}
	var record:=func():
		var now:=Time.get_ticks_usec()
		counter.tick+=1
		probe.frame(counter.last,now,counter.tick)
		counter.frames.append((now-int(counter.last))/1000.)
		counter.last=now
	RenderingServer.frame_post_draw.connect(record)
	probe.command_direction=heading
	island.yaw=atan2(-heading.x,-heading.z)
	var outward_ok:=await walk_to(origin+heading*8.,380,true)
	probe.command_direction=-heading
	island.yaw=atan2(heading.x,heading.z)
	var back_ok:=await walk_to(origin,380,true)
	RenderingServer.frame_post_draw.disconnect(record)
	probe.finish()
	var result:=probe.body_summary()
	counter.frames.sort()
	result.display_intervals=counter.frames.size()
	result.farthest_stretch_m=8.
	result.outward_and_back=outward_ok and back_ok
	result.position_after_return=str(island.bunny.position)
	result.slow_frames=probe.windows
	result.input_backend="macOS keyboard event verified against this frontmost game PID and window" if not native_key_dir.is_empty() else "Godot physical W InputEventKey"
	result.key_messages=key_messages.duplicate(true)
	result.native_window_event_counts={"w_down":native_window_w_down,"w_up":native_window_w_up,"other_keys_without_recording_codes":native_other_key_count}
	if not counter.frames.is_empty():
		result.max_ms=counter.frames[-1]
		result.p95_ms=counter.frames[ceili(counter.frames.size()*.95)-1]
	check(result.outward_and_back and result.rendered_intervals_with_input>25,map_id+" 原生前进按键从门边实走八米再折返")
	if not native_key_dir.is_empty():
		check(result.physical_w_frames>25 and result.focused_intervals>=result.display_intervals*.9,map_id+" 普通 macOS 游戏窗口拥有焦点，连续读到投递给本进程的原生 W 键")
	root.get_texture().get_image().save_png(Evidence.output_dir().path_join(map_id+"-keyboard-return.png"))
	return result

func verify_key_delivery() -> void:
	root.mode=Window.MODE_WINDOWED
	for i in 15:await process_frame
	root.size=Vector2i(640,400)
	root.grab_focus()
	for i in 25:await process_frame
	var down:=await test_walk_key(true)
	var while_down:=0
	for i in 15:
		await physics_frame
		if Input.is_physical_key_pressed(KEY_W):while_down+=1
	var up:=await test_walk_key(false)
	for i in 6:await physics_frame
	var result:={"accepted_down":down,"accepted_up":up,"physical_w_frames":while_down,"window_key_down_events":native_window_w_down,"window_key_up_events":native_window_w_up,"other_window_keys":native_other_key_count,"keys":key_messages}
	print("SPA_NATIVE_KEY_DELIVERY ",JSON.stringify(result))
	var ok:=down and up and while_down>10 and not Input.is_physical_key_pressed(KEY_W)
	quit(0 if check(ok,"普通游戏窗口持续收到系统W并收到松开") else 1)

func test_walk_key(down:bool) -> bool:
	key_request+=1
	if native_key_dir.is_empty():
		var event:=InputEventKey.new()
		event.keycode=KEY_W;event.physical_keycode=KEY_W;event.pressed=down
		Input.parse_input_event(event)
	else:
		var path:=native_key_dir.path_join("request.json")
		var file:=FileAccess.open(path+".tmp",FileAccess.WRITE)
		if not file:return false
		file.store_string(JSON.stringify({"seq":key_request,"down":down,"pid":OS.get_process_id()}))
		file.close()
		if DirAccess.rename_absolute(path+".tmp",path)!=OK:return false
	var until:=Time.get_ticks_msec()+4000
	while Input.is_action_pressed("move_up")!=down and Time.get_ticks_msec()<until:await physics_frame
	var accepted:=Input.is_action_pressed("move_up")==down
	if not native_key_dir.is_empty():
		var ack:=FileAccess.open(native_key_dir.path_join("ack.json.tmp"),FileAccess.WRITE)
		if ack:
			ack.store_string(JSON.stringify({"seq":key_request,"accepted":accepted}))
			ack.close()
			DirAccess.rename_absolute(native_key_dir.path_join("ack.json.tmp"),native_key_dir.path_join("ack.json"))
	key_messages.append({"sequence":key_request,"pressed":down,"accepted":accepted,"physical_w":Input.is_physical_key_pressed(KEY_W),"focused":root.has_focus()})
	return accepted

func landmark(map_id:String) -> Vector3:
	match map_id:
		"city":return Vector3(-8.,.1,33.) # The old south beach benches.
		"valley":return Vector3(-15.,Valley.walk_height(-15.,Valley.BRIDGE_Z),Valley.BRIDGE_Z)
		"icefield":return Vector3(-79.,Ice.walk_height(-79.,-12.),-12.) # Tools shop street.
		"jade":return Jade.point(108.,-21.) # North end of the east bridge.
		"aegean":
			for house:Array in Aegean.HOUSES:
				if house[0]=="observatory":return Aegean.point(Aegean.center(house)+Vector2(0.,Aegean.SIZES[house[4]].y*.5+3.))
	return Vector3.INF

func public_route(map_id:String,start:Vector3,approach:Vector3) -> PackedVector3Array:
	var points:=PackedVector3Array()
	if map_id=="icefield":
		# Exercise the exact shopping street used by the residents and keep the former straight route
		# reproducible when the same fixture is mounted on a package that predates the detour.
		var street_path:="res://scripts/spa/resident_routes.gd"
		var street:Script=load(street_path) if ResourceLoader.exists(street_path) else null
		if street and street.has_method("icefield_shop_street"):
			points.append_array(street.call("icefield_shop_street"))
		else:points.append(Vector3(-50.,Ice.walk_height(-50.,-12.),-12.))
	elif map_id=="valley":
		var trail:=Vector3(-34.,0.,Valley.ascent_path_z(-34.))
		points=island.navigation.path_between(start,trail)
		if points.is_empty():return points
		for x in range(-38,-83,-4):points.append(Vector3(x,Valley.walk_height(x,Valley.ascent_path_z(x)),Valley.ascent_path_z(x)))
	else:
		points=island.navigation.path_between(start,approach)
		if points.is_empty():return points
	points.append(approach)
	# Preserve every bend, merge collinear A* steps so held input does not stutter.
	var corners:=PackedVector3Array()
	for point:Vector3 in points:
		if not corners.is_empty() and Vector2(point.x,point.z).distance_to(Vector2(corners[-1].x,corners[-1].z))<.05:continue
		if corners.size()>1:
			var a:=corners[-2];var b:=corners[-1]
			var old:=Vector2(b.x-a.x,b.z-a.z).normalized();var next:=Vector2(point.x-b.x,point.z-b.z).normalized()
			if old.dot(next)>.9999:corners.remove_at(corners.size()-1)
		corners.append(point)
	return corners

func check_clearing(map_id:String) -> void:
	var c:=Sites.center(map_id);var bounds:=Sites.bounds(map_id)
	if map_id!="city":check(bounds.get_center().distance_to(Routes.dock(map_id))>95., map_id+" inland spa is over 95 m from its ferry")
	var forbidden:Array=[]
	for parcel:String in Land.ids_for(map_id):
		if bounds.intersects(Land.bounds(parcel)):forbidden.append(parcel)
	for source:Dictionary in DB.resources(map_id):
		if bounds.grow(1.).has_point(Vector2(source.x,source.z)):forbidden.append(source.id)
	if map_id=="icefield":
		# Prop/rod markers have no gameplay collider in the baked snow scene.
		for point:Vector2 in [Vector2(20,32),Vector2(82,-33),Vector2(45,66)]:
			if bounds.grow(2.).has_point(point):forbidden.append("ice_fishing_"+str(point))
	if map_id=="jade" and bounds.intersects(Jade.FIELD_BOUNDS):forbidden.append("public cropland")
	check(forbidden.is_empty(),map_id+" preserves public resources, fishing holes and private plots: "+str(forbidden))
	var solids:Array[Rect2]=[]
	for row:Dictionary in session.spa_site(map_id).elements:solids.append(SpaPaths.footprint(row).grow(1.2))
	var space:=island.get_world_3d().direct_space_state;var probes:=0;var wrong:=[]
	for x in range(-19,20,2):
		for z in range(-19,20,2):
			var local:=Vector2(x,z)
			if solids.any(func(area):return area.has_point(local)):continue
			var p:=c+Vector3(x,0,z);probes+=1
			var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*40.,p+Vector3.DOWN*.25,1|4|8))
			if hit.is_empty() or absf(hit.position.y-c.y)>.075 or not island.spa.is_ancestor_of(hit.collider):wrong.append([x,z,null if hit.is_empty() else str(hit.collider.name),null if hit.is_empty() else hit.position.y])
	# Headless Godot supplies a dummy multimesh backend. Individual instance
	# transforms must come from the real GPU-backed geometry.
	if DisplayServer.get_name()!="headless":
		var tree_hits:=canopy_in_plot(bounds.grow(-.35),c.y)
		check(tree_hits.is_empty(),map_id+" has no original tree meshes hanging over editable tiles: "+str(tree_hits.slice(0,6)))
	check(probes>=290 and wrong.is_empty(),"%s top-down rays on empty tiles %d; buried or obstructed: %s"%[map_id,probes,wrong.slice(0,6)])

func canopy_in_plot(area:Rect2, top:float) -> Array:
	var found:=[]
	var cache:Dictionary={}
	for draw:GeometryInstance3D in island.scenery.find_children("*","GeometryInstance3D",true,false):
		if draw.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:continue
		var node:Node=draw
		var tree:=false
		while node!=island.scenery and node!=null:
			var label:=str(node.name).to_lower()
			if node.has_meta("grove") or "forest" in label or "pine" in label or "canopy" in label or "olive" in label or "woodedridge" in label:
				tree=true;break
			node=node.get_parent()
		if not tree:continue
		if draw is MultiMeshInstance3D:
			var mm:MultiMesh=draw.multimesh
			if mm==null or mm.mesh==null:continue
			for i in mm.instance_count:
				var transform_:Transform3D=draw.global_transform*mm.get_instance_transform(i)
				var hit:=intruding_vertex(mm.mesh,transform_,area,top,cache)
				if not hit.is_empty():
					hit.root=transform_.origin;hit.draw=str(draw.get_path());found.append(hit)
		elif draw is MeshInstance3D and draw.mesh:
			var hit:=intruding_vertex(draw.mesh,draw.global_transform,area,top,cache)
			if not hit.is_empty():
				hit.root=draw.global_position;hit.draw=str(draw.get_path());found.append(hit)
	for hit:Dictionary in found:print("SPA_INTRUDING_TREE ",hit)
	return found

func intruding_vertex(mesh:Mesh, transform_:Transform3D, area:Rect2, top:float, cache:Dictionary) -> Dictionary:
	var box:=transform_*mesh.get_aabb()
	if box.end.y<top+.45 or not Rect2(Vector2(box.position.x,box.position.z),Vector2(box.size.x,box.size.z)).intersects(area):return {}
	if not cache.has(mesh):cache[mesh]=mesh.get_faces()
	var hit:Dictionary={};var deepest:=-1.;var inside:=0
	for vertex:Vector3 in cache[mesh]:
		var p:=transform_*vertex;var footprint:=Vector2(p.x,p.z)
		if p.y<=top+.45 or p.y>=top+40. or not area.has_point(footprint):continue
		inside+=1
		var depth:=minf(minf(p.x-area.position.x,area.end.x-p.x),minf(p.z-area.position.y,area.end.y-p.z))
		if depth>deepest:
			deepest=depth;hit={"deepest_vertex":p,"depth_past_35cm_margin_m":depth}
	if inside:hit.triangle_vertex_samples=inside
	return hit

func original_bodies_in_garden() -> Dictionary:
	var inside:Dictionary={}
	for id:String in island.spa.guests:
		var actor:CharacterBody3D=island.spa.guests[id].actor
		if not is_instance_valid(actor) or not actor.is_visible_in_tree():continue
		if island.targets.get(id,{}).get("node")!=actor or not Sites.within(island.map_id,actor.global_position):continue
		inside[id]=actor
	return inside

func arrival_of(visit:String) -> Dictionary:
	for window:Dictionary in guest_windows:
		for actor:Dictionary in window.arrivals:
			if visit.is_empty() or actor.visit==visit:return actor
	return {}

func observe_arrival(map_id:String) -> Dictionary:
	wait_start_ms=Time.get_ticks_msec()
	var watch:=ArrivalWatch.new(island)
	var next_report:=30.
	var deadline:=150.
	var report:={"original_deadline_seconds":deadline,"cutoff":{},"tracked_visit":"","observed":false}
	while true:
		var seconds:=(Time.get_ticks_msec()-wait_start_ms)/1000.
		var arrived:=arrival_of(report.tracked_visit)
		var entered_in_time:bool=not arrived.is_empty() and float(arrived.wait_seconds)<=deadline
		if entered_in_time and remaining_guest_frames==0:
			report.observed=true
			report.arrival=arrived
			report.within_original_deadline=arrived.get("wait_seconds",0.)<=150.
			break
		watch.sample(seconds)
		if seconds>=next_report:
			next_report+=30.
			print("SPA_ISLAND_RESIDENT_APPROACH ",map_id," ",JSON.stringify(session.spa_live(map_id).get("guests",[])))
		if seconds>=deadline:
			if entered_in_time:
				# Capture the complete existing presentation window for this actual entry.
				while remaining_guest_frames>0:await RenderingServer.frame_post_draw
				continue
			if not report.cutoff.is_empty():break
			report.within_original_deadline=false
			report.cutoff=watch.evaluate(watch.sample(seconds,true))
			print("SPA_ISLAND_RESIDENT_CUTOFF ",map_id," ",JSON.stringify(report.cutoff))
			if report.cutoff.extension_seconds<=0.:break
			report.tracked_visit=report.cutoff.selected.visit
			deadline+=float(report.cutoff.extension_seconds)
		await physics_frame
	report.total_wait_seconds=(Time.get_ticks_msec()-wait_start_ms)/1000.
	if not report.observed:
		report.unfinished=ArrivalTrace.snapshot(island,watch.clock_,report.total_wait_seconds)
	print("SPA_ISLAND_RESIDENT_ARRIVAL ",map_id," ",JSON.stringify(report))
	return report

func guest_frame() -> void:
	var now:=Time.get_ticks_usec();var inside:=original_bodies_in_garden()
	var distance_:float=island.bunny.position.distance_to(Sites.center(island.map_id))
	if guest_time>0:
		var ms:=(now-guest_time)/1000.
		if distance_<=40. and last_distance>40. and entry_40m.is_empty():
			entry_40m={"previous_ms":recent_deltas.duplicate(),"current_and_next_ms":[]};entry_frames=3
		if entry_frames>0:entry_40m.current_and_next_ms.append(ms);entry_frames-=1
		var arrivals:Array=[]
		for id:String in inside:
			if previous_guests.get(id)==inside[id]:continue
			var actor:CharacterBody3D=inside[id]
			var visit_number:=int(session.local_baths.clock(island.map_id).trips.get(id,0))
			arrivals.append({"id":id,"name":island.targets[id].get("name",id),
				"visit":ArrivalWatch.token({"key":id,"actor":actor},visit_number),
				"position":actor.global_position,"from_route_start_seconds":(Time.get_ticks_msec()-tour_start_ms)/1000.,
				"wait_seconds":maxf(0.,(Time.get_ticks_msec()-wait_start_ms)/1000.) if wait_start_ms>=0 else 0.})
		if not arrivals.is_empty():
			guest_windows.append({"visible":inside.size(),"arrivals":arrivals,"previous_ms":recent_deltas.duplicate(),"current_and_next_ms":[]});remaining_guest_frames=3
		if remaining_guest_frames>0:guest_windows[-1].current_and_next_ms.append(ms);remaining_guest_frames-=1
		recent_deltas.append(ms)
		if recent_deltas.size()>2:recent_deltas.pop_front()
	previous_guests=inside;guest_time=now;last_distance=distance_

func walk_to(goal: Vector3, limit: int, actual_key:=false) -> bool:
	var recent:Array[Dictionary]=[]
	if actual_key:
		if not await test_walk_key(true):
			await test_walk_key(false)
			return false
	else:Input.action_press("move_up")
	for i in limit:
		var here: Vector3=island.bunny.position
		if island.map_id=="icefield":
			ice_snowman_clearance=minf(ice_snowman_clearance,Vector2(here.x,here.z).distance_to(Vector2(-44.,-13.)))
			if here.x< -33. and absf(here.z+11.)<6.:
				for other:CharacterBody3D in island.npcs:
					var distance:=BathCheck.horizontal(other.position,here)
					if distance>3.5 or not other.is_visible_in_tree():continue
					var id:=str(other.name)
					var encounter:Dictionary=ice_street_encounters.get(id,{"min_distance_m":INF,"opposite_directions":false,"spa_guest":false})
					encounter.min_distance_m=minf(encounter.min_distance_m,distance)
					encounter.spa_guest=encounter.spa_guest or other.has_meta("spa_visit")
					var my_velocity:=Vector2(island.bunny.velocity.x,island.bunny.velocity.z)
					var their_velocity:=Vector2(other.velocity.x,other.velocity.z)
					if my_velocity.length()>.5 and their_velocity.length()>.35 and my_velocity.normalized().dot(their_velocity.normalized())< -.55:encounter.opposite_directions=true
					ice_street_encounters[id]=encounter
		var offset:=Vector2(goal.x-here.x,goal.z-here.z)
		if offset.length()<.48:
			if actual_key:
				if not await test_walk_key(false):return false
			else:Input.action_release("move_up")
			return true
		island.yaw=atan2(-offset.x,-offset.y)
		if i%45==0 and i>=90:
			var actor:CharacterBody3D=island.bunny
			var nearby:Array=[]
			for other:CharacterBody3D in island.npcs:
				if BathCheck.horizontal(other.position,here)<3.5:nearby.append([str(other.name),str(other.position),other.action])
			var contacts:Array=[]
			for j in actor.get_slide_collision_count():
				var collider:Node3D=actor.get_slide_collision(j).get_collider() as Node3D
				if collider:contacts.append(str(collider.get_path()))
			recent.append({"tick":i,"position":str(here),"velocity":str(actor.velocity),"input_held":Input.is_action_pressed("move_up"),"intent":str(actor.walking_intent),"can_move":actor.can_move,"action":actor.action,"seated":actor.seated,"paused":island.paused,"text_focus":island.is_text_entry_active(),"ice_inertia":actor.ice_inertia,"next_land_allowed":island.can_walk(here+Vector3(offset.x,0,offset.y).normalized()*.1),"nearby_residents":nearby,"contacts":contacts})
			if recent.size()>7:recent.pop_front()
		await physics_frame
	print("SPA_WALK_STALLED ",JSON.stringify({"map":island.map_id,"goal":str(goal),"last_seconds":recent}))
	if actual_key:await test_walk_key(false)
	else:Input.action_release("move_up")
	print("SPA_WALK_BLOCKED ",island.bunny.position," goal=",goal)
	for i in island.bunny.get_slide_collision_count():
		var contact:KinematicCollision3D=island.bunny.get_slide_collision(i)
		var obstacle:=contact.get_collider() as Node3D
		if obstacle:print("  blocker=",obstacle.get_path()," at=",obstacle.global_position," normal=",contact.get_normal())
	return false

func measure_frame() -> void:
	var tick:=Time.get_ticks_usec()
	if prior_tick:
		var elapsed:float=(tick-prior_tick)/1000.
		frames.append(elapsed)
		if trace:trace.frame(prior_tick,tick,frames.size())
		if elapsed>35. and OS.get_cmdline_user_args().has("--long-pan"):
			var viewport:=root.get_viewport_rid()
			slow_frames.append({"sample":frames.size(),"unix_seconds":Time.get_unix_time_from_system(),"wall_ms":elapsed,"engine_process_ms":Performance.get_monitor(Performance.TIME_PROCESS)*1000.,"engine_physics_ms":Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.,"render_cpu_ms":RenderingServer.viewport_get_measured_render_time_cpu(viewport),"render_gpu_ms":RenderingServer.viewport_get_measured_render_time_gpu(viewport),"guests":island.spa.guests.size(),"pending_spa_models":island.spa.pending_models.size()})
	prior_tick=tick

func check(ok: bool, message: String) -> bool:
	print("PASS " if ok else "FAIL ",message)
	if not ok:failures.append(message)
	return ok
