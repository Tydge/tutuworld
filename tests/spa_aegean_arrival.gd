extends SceneTree
## Reconstruct the five original 30-second observations on the signed island.
const Session = preload("res://scripts/services/session.gd")
const MapRoutes = preload("res://scripts/services/map_routes.gd")
const Streets = preload("res://scripts/spa/resident_routes.gd")
const Sites = preload("res://scripts/spa/sites.gd")
const Watch = preload("res://tests/fixtures/spa_arrival_watch.gd")
const Evidence = preload("res://tests/test_support.gd")
const INPUT := "res://tests/fixtures/spa_aegean_approach.json"
var errors:Array[String]=[]

func _initialize() -> void:
	run.call_deferred()

func vec(a:Array) -> Vector3:
	return Vector3(a[0],a[1],a[2])

func require(ok:bool,message:String) -> bool:
	print("PASS " if ok else "FAIL ",message)
	if not ok:errors.append(message)
	return ok

# The original run logs positions, not the RNG seed. Project each independent
# sample onto its actual uphill street to reconstruct departure time and speed.
func projection(path:PackedVector3Array,point:Vector3,minimum:float) -> Dictionary:
	var length:=0.
	var nearest:=INF
	var progress:=0.
	for i in range(1,path.size()):
		var a:=path[i-1]
		var edge:=path[i]-a
		var segment:=edge.length()
		if segment<.001:continue
		var t:=clampf((point-a).dot(edge)/(segment*segment),0.,1.)
		var arc:=length+t*segment
		var distance:=point.distance_to(a+edge*t)
		if arc>=minimum and distance<nearest:
			nearest=distance
			progress=arc
		length+=segment
	return {"arc_m":progress,"distance_to_real_street_m":nearest}

func plan(world:Node3D,source:Dictionary) -> Dictionary:
	var path:=Streets.street(world,vec(source.origin))
	if path.is_empty():return {}
	var samples:Array[Dictionary]=[]
	var last:=0.
	for xyz:Array in source.positions:
		var sample:=projection(path,vec(xyz),last)
		samples.append(sample)
		last=sample.arc_m
	var speed:float=(samples[-1].arc_m-samples[0].arc_m)/120.
	if speed<=0.:return {}
	return {"samples":samples,"measured_street_speed_mps":speed,"depart_at":30.-float(samples[0].arc_m)/speed}

func depart(world:Node3D,clock_:RefCounted,id:String,origin:Vector3,speed:float) -> Dictionary:
	var actor:CharacterBody3D=world.targets[id].node
	actor.position=origin
	var priorities:Dictionary=clock_.trips.duplicate()
	var eligible:=0
	for neighbour:CharacterBody3D in world.npcs:
		if clock_.can_depart(world,neighbour):eligible+=1
		clock_.trips[str(neighbour.name)]=0 if neighbour==actor else 100
	# Select the normal production draw closest to the observed speed. There
	# are no speed, waypoint, collision or position overrides after dispatch.
	var rng:=RandomNumberGenerator.new()
	var best:=INF
	for seed_ in 256:
		rng.seed=seed_
		for i in eligible:rng.randf()
		var drawn:float=rng.randf_range(2.25,2.75)*actor.rig_profile.walk_speed_scale
		if absf(drawn-speed)<best:
			best=absf(drawn-speed)
			clock_.rng.seed=seed_
	var launched:bool=clock_.launch(world,world.map_id)
	clock_.trips=priorities
	if not launched or clock_.guests[-1].actor!=actor:return {}
	clock_.trips[id]=int(priorities.get(id,0))+1
	return clock_.guests[-1]

func run() -> void:
	if not OS.get_cmdline_user_args().has("--test"):quit(2);return
	var source:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(INPUT))
	var session:=Session.new()
	session.name="Session";root.add_child(session)
	session.create_character("山街观察员","bunny","scarf_red")
	session.settings.background_throttle=false
	session.settings.sound=false
	session.state().map_id="aegean"
	session.state().player_position=source.player_position
	session.set_testing_time(18,13)
	change_scene_to_file(MapRoutes.scene("aegean"));await scene_changed
	var world:Node3D=current_scene
	while world.preparing or not world.navigation.ready_for_paths:await physics_frame
	var clock_:RefCounted=session.local_baths.clock("aegean")
	clock_.next_guest=1000000.
	var plans:Dictionary={}
	var now:=0.
	for id:String in source.residents:
		plans[id]=plan(world,source.residents[id])
		if not require(not plans[id].is_empty(),id+" 有可从旧现场起点走出的原街线"):quit(1);return
		now=minf(now,floorf(plans[id].depart_at)-1.)
	var watch:=Watch.new(world)
	var trips:Dictionary={}
	var arrivals:Dictionary={}
	var comparison:Array=[]
	var cutoff:Dictionary={}
	var next_boundary:=0
	var estimated_from_scene_clock:=now
	var tick:=0
	while now<240.:
		for id:String in plans:
			if not trips.has(id) and now>=float(plans[id].depart_at):
				var trip:=depart(world,clock_,id,vec(source.residents[id].origin),plans[id].measured_street_speed_mps)
				if not require(not trip.is_empty(),id+" 按原营业规则从记录原位起步"):quit(1);return
				trips[id]=trip
				plans[id].configured_speed_mps=trip.speed
				plans[id].original_body=str(trip.actor.get_instance_id())
				plans[id].actual_departure_seconds=now
		if now>=0.:watch.sample(now)
		if next_boundary<source.observed_seconds.size() and now>=float(source.observed_seconds[next_boundary]):
			var measured:=watch.sample(now,true)
			var points:Dictionary={}
			for id:String in trips:
				var actual:Vector3=trips[id].actor.position
				var original:=vec(source.residents[id].positions[next_boundary])
				points[id]={"actual":actual,"old":original,"distance_m":actual.distance_to(original),"same_body":trips[id].actor==world.targets[id].node}
			comparison.append({"seconds":now,"real_original_positions":points})
			next_boundary+=1
			if next_boundary==source.observed_seconds.size():cutoff=watch.evaluate(measured)
		for id:String in trips:
			var trip:Dictionary=trips[id]
			var actor:CharacterBody3D=trip.actor
			if not arrivals.has(id) and Sites.within("aegean",actor.position) and actor.is_visible_in_tree():
				arrivals[id]={"seconds":now,"phase":trip.phase,"position":actor.position,"visit":Watch.token(trip,clock_.trips[id]),"same_body":actor==world.targets[id].node,"speed_mps":actor.velocity.length()}
		if arrivals.size()==plans.size() and not cutoff.is_empty():break
		await physics_frame
		tick+=1
		now=estimated_from_scene_clock+tick/float(Engine.physics_ticks_per_second)
	require(not cutoff.is_empty() and not cutoff.selected.is_empty(),"150秒按同一原身最后30秒的实际路径与速度确定一次有界观察")
	if not cutoff.is_empty() and not cutoff.selected.is_empty():
		var selected:Dictionary=arrivals.get(cutoff.selected.id,{})
		require(selected.get("same_body",false) and selected.get("visit","")==cutoff.selected.visit and selected.seconds>150. and selected.seconds<=150.+float(cutoff.extension_seconds),"150秒仍在原街的同一位原居民在获准时限内实际进入庭院")
	require(arrivals.size()==3,"原记录的三位居民均沿实景上山、使用同一原角色进入40米范围")
	var report:={"source":source,"plans":plans,"original_and_replayed":comparison,"cutoff":cutoff,"arrivals":arrivals,"failures":errors}
	var file:=FileAccess.open(Evidence.output_dir().path_join("aegean-arrivals.json"),FileAccess.WRITE)
	if file:file.store_string(JSON.stringify(report,"  "))
	print("SPA_AEGEAN_ARRIVAL_RESULT ","PASS" if errors.is_empty() else "FAIL"," ",JSON.stringify(report))
	for voice:Node in root.find_children("*","AudioStreamPlayer3D",true,false):voice.stop()
	current_scene.queue_free();await process_frame
	session.queue_free();await process_frame;await process_frame
	quit(0 if errors.is_empty() else 1)
