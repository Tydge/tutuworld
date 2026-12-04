extends SceneTree
## Follow the original town actor, from its normal street through the bath and home again.
const Maps=preload("res://scripts/services/map_routes.gd")
const Sites=preload("res://scripts/spa/sites.gd")
const Session=preload("res://scripts/services/session.gd")
const Evidence=preload("res://tests/test_support.gd")
const BathCheck=preload("res://tests/fixtures/spa_bathing_evidence.gd")
const ServiceRoles=preload("res://tests/fixtures/spa_service_roles.gd")
const JourneyTrace=preload("res://tests/fixtures/spa_journey_trace.gd")
var session:Node
var failures:Array[String]=[]
var results:Dictionary={}
var photos:bool

func _initialize() -> void:
	run.call_deferred()

func result_name() -> String:return "SPA_RESIDENT_JOURNEY_RESULT"

func run() -> void:
	if not OS.get_cmdline_user_args().has("--test"):quit(2);return
	photos=DisplayServer.get_name()!="headless"
	session=Session.new();session.name="Session";root.add_child(session)
	session.create_character("岛民采访员","bunny","scarf_red")
	session.settings.background_throttle=false;session.settings.sound=false
	var maps:=PackedStringArray()
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--map="):maps.append(arg.trim_prefix("--map="))
	for id:String in Maps.IDS:
		if maps.is_empty() or id in maps:await watch_island(id)
	for type_name:String in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
		for voice:Node in root.find_children("*",type_name,true,false):voice.stop()
	if is_instance_valid(current_scene):current_scene.queue_free();await process_frame
	session.queue_free();await process_frame;await process_frame
	var drain_until:=Time.get_ticks_msec()+210
	while Time.get_ticks_msec()<drain_until:await process_frame
	var file:=FileAccess.open(Evidence.output_dir().path_join("resident-journeys.json"),FileAccess.WRITE)
	if file:file.store_string(JSON.stringify({"maps":results,"failures":failures},"  "))
	print(result_name()," ","PASS" if failures.is_empty() else "FAIL"," ",JSON.stringify({"maps":results,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func watch_island(map_id:String) -> void:
	session.state().map_id=map_id
	session.set_testing_time(14,15)
	var gate:=Sites.outside(map_id)
	session.state().player_position=[gate.x,gate.y,gate.z]
	var clock_:RefCounted=session.local_baths.clock(map_id)
	var routine_replay:Dictionary={}
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--journey-seed="):clock_.rng.seed=arg.trim_prefix("--journey-seed=").to_int()
		if arg.begins_with("--journey-state="):clock_.rng.state=arg.trim_prefix("--journey-state=").to_int()
		if arg.begins_with("--journey-driver-states="):
			var loaded:Variant=JSON.parse_string(arg.trim_prefix("--journey-driver-states="))
			if not check(loaded is Dictionary,"居民日常随机状态可以回放"):return
			routine_replay=loaded
	var replay:={"seed_before_binding":str(clock_.rng.seed),"rng_state_before_binding":str(clock_.rng.state),"world_seconds_before_binding":session.state().time,"saved_player_position":str(gate)}
	change_scene_to_file(Maps.scene(map_id));await scene_changed
	var world:=current_scene
	while world.preparing or not world.navigation.ready_for_paths:await physics_frame
	var roster:Dictionary={};var prior:Dictionary={}
	for actor:CharacterBody3D in world.npcs:
		var id:=str(actor.name);roster[id]=actor;prior[id]=actor.global_position
	if not check(roster.size()>2,map_id+" 逐一记录在街上已经存在的居民节点"):return
	if OS.get_cmdline_user_args().has("--measure-streets"):
		street_cost(world);return
	if OS.get_cmdline_user_args().has("--departure-lottery"):
		await first_departures(world,roster);return
	var roles:=ServiceRoles.split(world)
	if not check(roles.residents.size()>=2,map_id+" 本图有至少两名不同的普通原居民"):return
	var observations:Dictionary={};var seen:Dictionary={};var completed:Array=[];var photos_taken:Dictionary={}
	var departures:Array=[];var stops:Array=[]
	replay.player_on_entry=JourneyTrace.input_state(world)
	replay.residents_on_entry={}
	for id:String in roles.residents:replay.residents_on_entry[id]=JourneyTrace.driver_state(roster[id],routine_replay)
	var simulated_seconds:=0.
	while simulated_seconds<440.:
		await physics_frame
		simulated_seconds+=1./Engine.physics_ticks_per_second
		var active:Dictionary={}
		for guest:Dictionary in session.spa_live(map_id).get("guests",[]):
			var id:=str(guest.get("resident_id",""));var key:=str(guest.get("key",""))
			if not roster.has(id):
				check(false,"%s 汤客 %s（%s）缺少岛上真实居民ID"%[map_id,guest.get("name",""),key]);return
			if roles.protected.has(id):
				check(false,"%s 功能居民 %s (%s) 擅离岗位参加温泉"%[map_id,id,roles.protected[id]]);return
			if active.has(id):check(false,map_id+" 同一名居民在客簿出现两次 "+id);return
			active[id]=true;seen[id]=true
			var actor:CharacterBody3D=roster[id]
			if not is_instance_valid(actor) or actor not in world.npcs:
				check(false,map_id+" 居民原节点在行程中消失 "+id);return
			if world.spa.guests.has(key) and world.spa.guests[key].get("actor")!=actor:
				check(false,map_id+" 图上汤客被另外生成的替身取代 "+id);return
			var phase:=str(guest.get("phase",""));var here:=actor.global_position
			if not observations.has(id):
				var origin:=position_from(guest.get("origin",[]))
				if not check(origin.is_finite(),map_id+" 客簿带有真实出发地点 "+id):return
				observations[id]={"key":key,"origin":origin,"first_phase":phase,"origin_distance_from_prior_m":BathCheck.horizontal(origin,prior[id]),"first_step_m":BathCheck.horizontal(prior[id],here),"largest_phase_boundary_step_m":0.,"max_street_step_m":0.,"walk_in_m":0.,"walk_back_m":0.,"was_inside":false,"used":false,"phases":[],"last_phase":"","last":here,"name":guest.get("name",""),"species":actor.rig_profile.species_id}
				departures.append({"id":id,"origin":str(origin),"actor_position":str(here),"simulated_seconds":simulated_seconds,"world_seconds":session.state().time,"resident_clock":clock_.elapsed,"rng_state_after_departure":str(clock_.rng.state)})
			var trace:Dictionary=observations[id]
			if phase==trace.last_phase and phase!="use" and here.distance_squared_to(trace.last)<1.e-8:
				trace.stationary_ticks=int(trace.get("stationary_ticks",0))+1
				trace.longest_stationary_ticks=maxi(int(trace.get("longest_stationary_ticks",0)),trace.stationary_ticks)
				if trace.stationary_ticks==10*Engine.physics_ticks_per_second and stops.size()<12:
					stops.append({"stationary_resident":id,"state":JourneyTrace.snapshot(world,clock_,simulated_seconds)})
			else:trace.stationary_ticks=0
			if not phase in trace.phases:trace.phases.append(phase)
			if phase!=trace.last_phase and trace.last_phase!="":
				trace.largest_phase_boundary_step_m=maxf(trace.largest_phase_boundary_step_m,BathCheck.horizontal(trace.last,here))
			if phase==trace.last_phase and phase in ["approach","return"]:
				var step:=BathCheck.horizontal(trace.last,here)
				trace.max_street_step_m=maxf(trace.max_street_step_m,step)
				if phase=="approach":trace.walk_in_m+=step
				else:trace.walk_back_m+=step
			if Sites.within(map_id,here):trace.was_inside=true
			if phase=="use" and actor.action.begins_with("spa_"):trace.used=true
			if photos and id==seen.keys()[0] and phase in ["approach","use","return"] and not photos_taken.has(phase):
				if actor.is_visible_in_tree() and (phase=="use" or (phase=="approach" and trace.walk_in_m>9.) or (phase=="return" and trace.walk_back_m>9.)):
					await photo(world,actor,map_id+"-"+phase);photos_taken[phase]=true
			trace.last=here;trace.last_phase=phase
		for id:String in observations.keys():
			if active.has(id):continue
			var trace:Dictionary=observations[id];var actor:CharacterBody3D=roster[id]
			var returned:=BathCheck.horizontal(actor.global_position,trace.origin)
			trace.final_step_m=BathCheck.horizontal(trace.last,actor.global_position)
			var continuous:bool=maxf(trace.first_step_m,maxf(trace.final_step_m,trace.largest_phase_boundary_step_m))<.85 and trace.max_street_step_m<.85
			var full_journey:bool=trace.first_phase=="approach" and trace.origin_distance_from_prior_m<1.2 and trace.walk_in_m>5. and trace.was_inside and trace.used and trace.walk_back_m>5. and trace.last_phase=="return" and returned<4. and not Sites.within(map_id,actor.global_position) and continuous
			var summary:Dictionary=trace.duplicate();summary.erase("last");summary.erase("origin");summary.id=id;summary.distance_from_departure_after_return_m=returned;summary.complete=full_journey
			completed.append(summary);observations.erase(id)
		for id:String in roster:prior[id]=roster[id].global_position
		if seen.size()>=2 and completed.any(func(t:Dictionary):return t.complete):break
		if int(simulated_seconds*60.)%60==0:
			var extra:Array[Node]=world.spa.find_children("*","CharacterBody3D",true,false)
			for actor:CharacterBody3D in extra:
				if not roster.values().has(actor):check(false,map_id+" 温泉另生成了地图名册外的动物 "+str(actor.name));return
	results[map_id]={"roster_size":roster.size(),"ordinary_roster":roles.residents,"protected_services":roles.protected,"observed_distinct_residents":seen.keys(),"completed_trips":completed,"simulated_seconds":simulated_seconds,"photos":photos_taken.keys(),"replay":replay,"natural_departures":departures,"stationary_10s_witnesses":stops}
	if not completed.any(func(t:Dictionary):return t.complete):
		results[map_id].unfinished=JourneyTrace.snapshot(world,clock_,simulated_seconds)
		results[map_id].unfinished_observations=observations
		print("SPA_RESIDENT_UNFINISHED ",map_id," ",JSON.stringify(results[map_id].unfinished))
	check(seen.size()>=2,map_id+" 自然排期实际选中至少两个不同的现有居民")
	check(completed.any(func(t:Dictionary):return t.complete),map_id+" 追踪同一居民从真实原点走到场内使用设施并沿路回原点，途中无跳位")

func street_cost(world:Node3D) -> void:
	var streets:Script=load("res://scripts/spa/resident_routes.gd");var measurements:Array=[]
	var resource_path:="res://scenes/aegean_spring_walk.res"
	var guests_before:int=session.spa_live(world.map_id).guests.size()
	for index in 3:
		for actor:CharacterBody3D in world.npcs:
			var cached:=ResourceLoader.has_cached(resource_path)
			var start:=Time.get_ticks_usec()
			var route:PackedVector3Array=streets.call("street",world,actor.global_position)
			var ms:=(Time.get_ticks_usec()-start)/1000.
			measurements.append({"sweep":index+1,"resident":str(actor.name),"ms":ms,"waypoints":route.size(),"field_already_cached":cached,"field_cached_after":ResourceLoader.has_cached(resource_path)})
	results[world.map_id]={"active_visitors_before_first_query":guests_before,"route_cost_at_28_actual_resident_positions":measurements}
	check(measurements.all(func(m:Dictionary):return m.waypoints>1),"所测原居民的真实街道查询均完整返回")

func first_departures(world:Node3D,roster:Dictionary) -> void:
	# Reopen the same operating island under independent seeded lotteries. Observe the authority's
	# first actual departure via its public state, with no injected replacement people or position.
	var samples:Array[String]=[];var identities:Dictionary={};var eligible:Dictionary={}
	var roles:=ServiceRoles.split(world)
	var first_forbidden:Dictionary={}
	for trial in 24:
		session.unbind_spa_residents(world);session.bind_spa_residents(world)
		var clock_:RefCounted=session.local_baths.clock(world.map_id)
		clock_.rng.seed=9127+trial*613
		for actor:CharacterBody3D in world.npcs:
			if clock_.can_depart(world,actor):eligible[str(actor.name)]=true
		var selected:=""
		for i in 330:
			await physics_frame
			var touring:Array=session.spa_live(world.map_id).get("guests",[])
			if touring.is_empty():continue
			selected=str(touring[0].get("resident_id",""));break
		if not check(roster.has(selected),"%s 不同随机种子%s首发者均来自本岛名册"%[world.map_id,trial]):return
		samples.append(selected);identities[selected]=true
		if roles.protected.has(selected):first_forbidden[selected]=roles.protected[selected]
	var admitted_services:Dictionary={}
	for id:String in roles.protected:
		if eligible.has(id):admitted_services[id]=roles.protected[id]
	var minimum:=mini(8,maxi(2,ceili(roles.residents.size()*.55)))
	results[world.map_id]={"eligible":eligible.keys(),"ordinary_roster":roles.residents,"protected_services":roles.protected,"admitted_services":admitted_services,"departed_services":first_forbidden,"first_24_departures":samples,"distinct":identities.size(),"minimum":minimum}
	check(admitted_services.is_empty() and first_forbidden.is_empty(),"%s 实际岗位名册中无人被纳入抽签或在24次开场离岗：%s / %s"%[world.map_id,str(admitted_services),str(first_forbidden)])
	check(identities.size()>=minimum,"%s 同一地图24次独立开场至少能选中%d位不同的原居民"%[world.map_id,minimum])

func position_from(value:Variant) -> Vector3:
	if value is Vector3:return value
	if value is Array and value.size()==3:return Vector3(float(value[0]),float(value[1]),float(value[2]))
	return Vector3.INF

func photo(world:Node3D,actor:CharacterBody3D,file_name:String) -> void:
	var lens:=Camera3D.new();world.add_child(lens);lens.current=true;lens.fov=45.
	var head:Vector3=actor.head.global_position
	var front:Vector3=actor.visual.global_basis.z.normalized()
	var focus:=head-Vector3.UP*.22;var best:=Vector3.ZERO;var highest:=-INF
	# Select an actual clear line of sight around this moving citizen. Counters, branches,
	# and other citizens by the same doorway should not hide the subject in the evidence.
	for turn:float in [.18,-.52,.80,-1.3,1.55,2.7]:
		var offset:=front.rotated(Vector3.UP,turn)*4.1+Vector3.UP*1.65
		var eye:=focus+offset
		var ray:=PhysicsRayQueryParameters3D.create(head,eye,1|2|4|8,[actor.get_rid()])
		var hit:=world.get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():eye=head.lerp(hit.position,.78)
		var separation:=5.
		for other:CharacterBody3D in world.npcs+[world.bunny]:
			if other==actor or not other.is_visible_in_tree():continue
			var closest:=Geometry3D.get_closest_point_to_segment(other.head.global_position,head,eye)
			separation=minf(separation,closest.distance_to(other.head.global_position))
		var rank:=minf(2.,separation)*2.+minf(4.,eye.distance_to(head))-.42*absf(turn)
		if rank>highest:highest=rank;best=eye
	lens.position=best;lens.look_at(focus)
	for i in 4:await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(Evidence.output_dir().path_join(file_name+".png"))
	lens.queue_free();world.camera.current=true

func check(ok:bool,label_:String) -> bool:
	print("PASS " if ok else "FAIL ",label_)
	if not ok:failures.append(label_)
	return ok
