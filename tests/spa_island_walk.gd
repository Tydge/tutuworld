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
const Evidence = preload("res://tests/test_support.gd")
var session: Node
var island: Node3D
var failures: Array[String] = []
var frames: Array[float] = []
var prior_tick := 0
var slow_frames:Array[Dictionary]=[]
var frame_reports := {}
var guest_windows:Array[Dictionary]=[]
var recent_deltas:Array[float]=[]
var previous_guests:=0
var remaining_guest_frames:=0
var guest_time:=0
var entry_40m:Dictionary={}
var entry_frames:=0
var last_distance:=INF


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
	Engine.max_fps=60
	for map_id: String in Routes.IDS:
		if not OS.get_cmdline_user_args().has("--map-only") or OS.get_cmdline_user_args().has("--map="+map_id):await tour(map_id)
	if is_instance_valid(current_scene):
		current_scene.queue_free()
		await process_frame
	if is_instance_valid(session):session.queue_free()
	await process_frame
	await process_frame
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
	var route:=public_route(map_id,start,shore)
	if not check(route.size()>1,map_id+" original landmark connects to the public gate"):return
	guest_windows=[];recent_deltas=[];guest_time=0;remaining_guest_frames=0;previous_guests=island.spa.guests.size()
	entry_40m={};entry_frames=0;last_distance=island.bunny.position.distance_to(center)
	if not OS.get_cmdline_user_args().has("--route-only"):RenderingServer.frame_post_draw.connect(guest_frame)
	island.bunny.run_enabled=true
	for waypoint:Vector3 in route:
		if not check(await walk_to(waypoint,480),map_id+" existing public route reaches "+str(waypoint)):
			if RenderingServer.frame_post_draw.is_connected(guest_frame):RenderingServer.frame_post_draw.disconnect(guest_frame)
			return
	var through:=gate-outward*7.
	var reachable:=await walk_to(through,900)
	if RenderingServer.frame_post_draw.is_connected(guest_frame):RenderingServer.frame_post_draw.disconnect(guest_frame)
	if not check(reachable,map_id+" can walk from original shore through the gate on to dry spa pavement"):return
	var standing := Sites.within(map_id,island.bunny.position) and absf(island.bunny.position.y-center.y)<.25
	check(standing,map_id+" remains on platform after running onto it")
	if not OS.get_cmdline_user_args().has("--route-only"):await benchmark(map_id,outward)
	if not check(await walk_to(shore,900),map_id+" can return to the original approach on foot"):return
	route.reverse()
	for waypoint:Vector3 in route:
		if not check(await walk_to(waypoint,480),map_id+" return path reaches "+str(waypoint)):return
	check(await walk_to(start,500),map_id+" returns on foot to the starting public landmark")

func benchmark(map_id:String,outward:Vector3) -> void:
	var before_position: Vector3=island.bunny.position
	island.distance_=13.
	island.pitch=.36
	island.yaw=atan2(outward.x,outward.z)+.21
	var detailed:=OS.get_cmdline_user_args().has("--long-pan")
	if detailed:RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	for i in 36:await RenderingServer.frame_post_draw
	var file:=Evidence.output_dir().path_join(map_id+".png")
	check(root.get_texture().get_image().save_png(file)==OK,map_id+" saved in-world entrance screenshot")
	prior_tick=0
	frames.clear()
	slow_frames.clear()
	RenderingServer.frame_post_draw.connect(measure_frame)
	for i in (600 if detailed else 150):
		island.yaw+=.002
		await RenderingServer.frame_post_draw
	RenderingServer.frame_post_draw.disconnect(measure_frame)
	frames.sort()
	var sum:=0.
	for ms: float in frames:sum+=ms
	var row:={"samples":frames.size(),"fps":1000.*frames.size()/sum,"p95_ms":frames[ceili(frames.size()*.95)-1],"max_ms":frames[-1],"over_50ms":frames.filter(func(ms):return ms>50.).size(),"scale_3d":root.scaling_3d_scale,"location":str(before_position),"entry_40m":entry_40m,"guest_arrivals_on_approach":guest_windows}
	if detailed:
		row["p99_ms"]=frames[ceili(frames.size()*.99)-1]
		row["slow_frames"]=slow_frames.duplicate(true)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),false)
	frame_reports[map_id]=row
	print("SPA_WALK_PERFORMANCE ",map_id," ",JSON.stringify(row))
	check(row.p95_ms<=25. and row.max_ms<=50.,map_id+" playable camera pan P95 ≤25 ms and all frames ≤50 ms")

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
	if map_id=="icefield":points.append(Vector3(-50.,Ice.walk_height(-50.,-12.),-12.))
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

func guest_frame() -> void:
	var now:=Time.get_ticks_usec();var count:int=island.spa.guests.size()
	var distance_:float=island.bunny.position.distance_to(Sites.center(island.map_id))
	if guest_time>0:
		var ms:=(now-guest_time)/1000.
		if distance_<=40. and last_distance>40. and entry_40m.is_empty():
			entry_40m={"previous_ms":recent_deltas.duplicate(),"current_and_next_ms":[]};entry_frames=3
		if entry_frames>0:entry_40m.current_and_next_ms.append(ms);entry_frames-=1
		if count>previous_guests:
			guest_windows.append({"visible":count,"previous_ms":recent_deltas.duplicate(),"current_and_next_ms":[]});remaining_guest_frames=3
		if remaining_guest_frames>0:guest_windows[-1].current_and_next_ms.append(ms);remaining_guest_frames-=1
		recent_deltas.append(ms)
		if recent_deltas.size()>2:recent_deltas.pop_front()
	previous_guests=count;guest_time=now;last_distance=distance_

func walk_to(goal: Vector3, limit: int) -> bool:
	Input.action_press("move_up")
	for i in limit:
		var here: Vector3=island.bunny.position
		var offset:=Vector2(goal.x-here.x,goal.z-here.z)
		if offset.length()<.48:
			Input.action_release("move_up")
			return true
		island.yaw=atan2(-offset.x,-offset.y)
		await physics_frame
	Input.action_release("move_up")
	print("SPA_WALK_BLOCKED ",island.bunny.position," goal=",goal)
	for i in island.bunny.get_slide_collision_count():print("  blocker=",island.bunny.get_slide_collision(i).get_collider())
	return false

func measure_frame() -> void:
	var tick:=Time.get_ticks_usec()
	if prior_tick:
		var elapsed:float=(tick-prior_tick)/1000.
		frames.append(elapsed)
		if elapsed>35. and OS.get_cmdline_user_args().has("--long-pan"):
			var viewport:=root.get_viewport_rid()
			slow_frames.append({"sample":frames.size(),"unix_seconds":Time.get_unix_time_from_system(),"wall_ms":elapsed,"engine_process_ms":Performance.get_monitor(Performance.TIME_PROCESS)*1000.,"engine_physics_ms":Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.,"render_cpu_ms":RenderingServer.viewport_get_measured_render_time_cpu(viewport),"render_gpu_ms":RenderingServer.viewport_get_measured_render_time_gpu(viewport),"guests":island.spa.guests.size(),"pending_spa_models":island.spa.pending_models.size()})
	prior_tick=tick

func check(ok: bool, message: String) -> bool:
	print("PASS " if ok else "FAIL ",message)
	if not ok:failures.append(message)
	return ok
