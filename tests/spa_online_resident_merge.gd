extends "res://tests/spa_multiplayer_acceptance.gd"
## Replay two real residents' last approach to a shared street from opposite shoulders.
## The starting sample is two seconds before the original standstill in the public game.
## Both connected players are already standing still when the two neighbors arrive.
const Neighbors = preload("res://tests/fixtures/spa_two_residents.gd")
const Street = preload("res://tests/fixtures/spa_street_meeting.gd")
const Observer = preload("res://tests/fixtures/spa_street_view.gd")
const Routes = preload("res://scripts/services/map_routes.gd")
const Passing = preload("res://scripts/spa/resident_passing.gd")
const STREET_TARGET := Vector3(-40.,2.007462,-9.5)
const REPLAY := {
	"SnowPanda": {
		"position":Vector3(-48.17809,2.576211,-7.8), "velocity":Vector3(2.466202,-.164366,0.),
		"points":[Vector3(-47.34713,2.520827,-7.8),Vector3(-45.80077,2.417053,-7.8),Vector3(-44.35418,2.319046,-7.8),Vector3(-44.35418,2.310821,-9.5)]},
	"SnowBunny1": {
		"position":Vector3(-47.89729,2.555648,-11.31), "velocity":Vector3(2.591171,-.182519,0.),
		"points":[Vector3(-47.78124,2.547474,-11.31),Vector3(-46.23489,2.436788,-11.31),Vector3(-44.68853,2.324975,-11.31),Vector3(-44.35157,2.301269,-11.31),Vector3(-44.35157,2.310643,-9.5)]}
}
var network_rows: Array[Dictionary]=[{},{}]
var graphic:=false
var remote_side:=false

func server_frame_context(trips:Dictionary,world:Node3D) -> Dictionary:
	var resident_state:Dictionary={}
	for key:String in trips:
		var trip:Dictionary=trips[key]
		var passing:Dictionary=trip.get("passing",{})
		resident_state[key]={"position":str(trip.actor.position),"phase":trip.phase,"route_cursor":trip.cursor,"shoulder_cursor":passing.get("cursor",-1),"world_tick":Engine.get_physics_frames()}
	return {"two_originals":resident_state,"visitors_on_island":world.session.spa.clock("icefield").guests.size(),"next_snapshot_cursor":server.snapshot_cursor,"snapshot_timer":server.snapshot_timer,"save_timer":server.save_timer,"next_island_motion_slot":server.motion_slot}

func both_received_departure(peers:Dictionary) -> bool:
	if peers.size()!=REPLAY.size():return false
	for row:Dictionary in peers.values():
		if row.maximum_x< -34.65:return false
	return true

func watch_wire(message:Dictionary,index:int) -> void:
	if message.get("type","")!="motion" or message.get("spa_map","")!="icefield":return
	var visits:Dictionary={}
	for row:Dictionary in message.get("spa_guests",[]):visits[row.resident_id]=row.position
	for actor:Dictionary in message.actors:
		var id:String=actor.id
		if not REPLAY.has(id) or not visits.has(id):continue
		var v:Array=actor.position
		var point:=Vector3(v[0],v[1],v[2])
		var guest:Array=visits[id]
		var error:=point.distance_to(Vector3(guest[0],guest[1],guest[2]))
		var row:Dictionary=network_rows[index].get(id,{"packets":0,"first":str(point),"maximum_x":-INF,"identity_position_error_m":0.})
		row.packets+=1
		row.last=str(point)
		row.maximum_x=maxf(row.maximum_x,point.x)
		row.identity_position_error_m=maxf(row.identity_position_error_m,error)
		network_rows[index][id]=row

func run() -> void:
	graphic=OS.get_cmdline_user_args().has("--merge-view")
	remote_side=OS.get_cmdline_user_args().has("--other-side")
	if graphic:root.size=Vector2i(1280,800)
	if not await start_server("spa-two-residents-merge"):
		await finish_test("SPA_ONLINE_RESIDENT_MERGE_RESULT")
		return
	server.world.state.time=server.world.DAY_SECONDS*14.25/24.
	server.epoch=Time.get_unix_time_from_system()-server.world.state.time
	var dock:=Routes.dock("city")
	for i in 2:
		var species: String=(["panda","bunny"] if remote_side else ["bunny","panda"])[i]
		var joined:=await join_spa_player(i,species) if graphic else await new_connection(i)
		if not joined:
			await finish_test("SPA_ONLINE_RESIDENT_MERGE_RESULT")
			return
		place(i,Vector3(dock.x,.08,dock.y))
		var result:Dictionary=await clients[i].request("travel",{"destination":"icefield"})
		if not check(result.get("ok",false),"两位联网玩家从原渡船入冰原 "+str(i)):
			await finish_test("SPA_ONLINE_RESIDENT_MERGE_RESULT")
			return
	var world:Node3D=server.maps.icefield
	while not world.navigation.ready_for_paths:await physics_frame
	if graphic:
		for peer in server.peers:server.send_snapshot(peer)
		change_scene_to_file(Routes.scene("icefield"));await scene_changed
		while current_scene.preparing or not is_instance_valid(current_scene.online_view) or not current_scene.online_view.replicas.has(ids[1]):await process_frame
		Engine.max_fps=60
	await watch_street(world)
	await finish_test("SPA_ONLINE_RESIDENT_MERGE_RESULT")

func watch_street(world:Node3D) -> void:
	var downtown:=Street.new()
	var originals:=Neighbors.new()
	var sim=world.session.spa.clock("icefield")
	sim.reset();sim.bind(world);sim.next_guest=100000.
	var watchers:Array[CharacterBody3D]=[server.pawns[ids[0]],server.pawns[ids[1]]]
	var stations:Array[Vector3]=[Vector3(-46.9862,2.469605,-9.5),Vector3(-48.4,2.52,-4.5)]
	if remote_side:stations.reverse()
	for i in 2:
		var point:=downtown.ground(world,stations[i])
		if not check(point.is_finite() and originals.pose_empty(world,watchers[i],point),"固定站位同时有真实地面与身体净空 "+str(i)):return
		place(i,point);watchers[i].reset_network_motion()
	if graphic:
		for peer in server.peers:server.send_snapshot(peer)
		current_scene.online_view.prediction.reset(current_scene.bunny,server.actor_packet(ids[0]))
	for tick in 20:await physics_frame
	var settled: Array[Vector3]=[watchers[0].position,watchers[1].position]
	var trips:Dictionary={}
	var starts:Dictionary={}
	for id:String in REPLAY:
		var trip:=originals.dispatch(sim,world,id)
		if not check(not trip.is_empty() and trip.actor==world.targets[id].node,"从原有日程选中同一位普通街坊 "+id):return
		var cursor: int=trip.street.find(STREET_TARGET)
		if cursor<0:
			for step in trip.street.size():
				if trip.street[step].distance_to(STREET_TARGET)<.025:
					cursor=step;break
		if not check(cursor>=0,"本人生成的原街路书包含实测合流路口 "+id):return
		trip.cursor=cursor
		var frame:Dictionary=REPLAY[id]
		var body:CharacterBody3D=trip.actor
		body.position=frame.position;body.velocity=frame.velocity;body.walking=true
		trip.speed=body.velocity.length()
		trip.pos=Vector2(body.position.x-trip.center.x,body.position.z-trip.center.z)
		var shoulder:=PackedVector3Array([body.position])
		shoulder.append_array(PackedVector3Array(frame.points))
		trip.passing={"points":shoulder,"cursor":1,"resume":cursor}
		trips[id]=trip;starts[id]=str(body.position)
	var initial_pair:=Passing.flat(trips.SnowPanda.actor.position-trips.SnowBunny1.actor.position).length()
	check(initial_pair>3.4,"两位街坊起初分处两侧、未互相接触")
	var latest:Dictionary={};var still:Dictionary={};var longest:Dictionary={};var rejoined:Dictionary={}
	var tightest:=initial_pair;var fixed_drift:=[0.,0.];var closest_watchers:=[INF,INF]
	var body_contacts:=0;var scenery_hits:=0;var invalid_ground:=0;var progress:Array=[]
	for i in 2:clients[i].message_received.connect(watch_wire.bind(i))
	var camera:=Observer.new()
	if graphic:camera.frame_context=server_frame_context.bind(trips,world)
	for id:String in trips:latest[id]=trips[id].actor.position;still[id]=0;longest[id]=0
	for tick in 2400:
		await physics_frame
		if graphic and tick==34:
			camera.begin(current_scene,watchers[0],trips.SnowPanda.actor,ids[1],server.actor_packet(ids[0]),"SnowBunny1")
		var rec:Dictionary={"tick":tick,"residents":{}}
		for id:String in trips:
			var trip:Dictionary=trips[id]
			var actor:CharacterBody3D=trip.actor
			var p:=actor.position
			var before:Vector3=latest[id]
			still[id]=int(still[id])+1 if before.distance_squared_to(p)<.000001 else 0
			longest[id]=maxi(int(longest[id]),int(still[id]))
			if not before.is_equal_approx(p) and downtown.touches_scenery(world,actor,before,p):scenery_hits+=1
			var surface:=downtown.ground(world,p)
			if not surface.is_finite() or absf(p.y-(surface.y-.04))>.32:invalid_ground+=1
			for i in 2:
				closest_watchers[i]=minf(closest_watchers[i],Passing.flat(p-watchers[i].position).length())
			if not rejoined.has(id) and trip.phase=="approach" and trip.get("passing",{}).is_empty() and p.x>=-34.5:
				var line:Vector3=Geometry3D.get_closest_point_to_segment(p,trip.street[maxi(0,int(trip.cursor)-1)],trip.street[mini(int(trip.cursor),trip.street.size()-1)])
				if Passing.flat(p-line).length()<.22:rejoined[id]={"tick":tick,"position":str(p),"same_original":actor==world.targets[id].node,"original_street_offset_m":Passing.flat(p-line).length()}
			latest[id]=p
			if tick%60==0:rec.residents[id]={"position":str(p),"phase":trip.phase,"street_cursor":trip.cursor,"passing":not trip.get("passing",{}).is_empty(),"stopped_ticks":still[id]}
		tightest=minf(tightest,Passing.flat(trips.SnowPanda.actor.position-trips.SnowBunny1.actor.position).length())
		for i in 2:
			fixed_drift[i]=maxf(fixed_drift[i],Passing.flat(watchers[i].position-settled[i]).length())
			for k in watchers[i].get_slide_collision_count():
				if watchers[i].get_slide_collision(k).get_collider() is CharacterBody3D:body_contacts+=1
		if tick%60==0:progress.append(rec)
		if rejoined.size()==2 and network_rows.all(both_received_departure):break
	var minimum_pair_clearance:=Passing.clearance(trips.SnowBunny1.actor,trips.SnowPanda.actor)-.06
	check(rejoined.size()==2 and rejoined.values().all(func(row:Dictionary):return row.same_original),"两街坊分别接回原路并走到交点下游近十米")
	check(fixed_drift.max()<.045 and body_contacts==0,"两个真人位置一直不动且未被街坊碰撞")
	check(tightest>=minimum_pair_clearance-.025 and closest_watchers.min()>1.45,"合流全程两位居民和旁观者各有头部净空")
	check(scenery_hits==0 and invalid_ground==0,"两条肩部路径经过的真实身体、头部和脚底均有净空")
	for i in 2:
		clients[i].message_received.disconnect(watch_wire.bind(i))
		var wire:Dictionary=network_rows[i]
		check(wire.size()==2 and wire.values().all(func(row:Dictionary):return row.packets>=10 and row.identity_position_error_m<.015),"真实运动包内两位原居民和汤客位置一致 "+str(i))
		check(both_received_departure(wire),"该客户端收到了双方合流后沿原街走远的位置 "+str(i))
	var result:={
		"replay_of":"build 27 public natural journey, tick 120 on opposite shoulders, before the blocked merge",
		"admitted_origins":originals.origins,
		"initial_separation_m":initial_pair,
		"start_on_shoulders":starts,
		"parked_players_after_settling":[str(settled[0]),str(settled[1])],
		"parked_player_drift_m":fixed_drift,
		"body_contacts_with_players":body_contacts,
		"closest_player_m":closest_watchers,
		"minimum_actual_pair_gap_m":tightest,
		"minimum_pair_clearance_m":minimum_pair_clearance,
		"longest_resident_stops_ticks":longest,
		"downstream_on_original_route":rejoined,
		"static_sweep_hits":scenery_hits,
		"unsupported_frames":invalid_ground,
		"received_motion_packets_per_client":network_rows,
		"trail":progress
	}
	if graphic and camera.game:
		result.rendered=camera.finish(self)
		result.view_from_species=watchers[0].rig_profile.species_id
	var file:=FileAccess.open(Evidence.output_dir().path_join("residents-merge.json"),FileAccess.WRITE)
	if file:file.store_string(JSON.stringify(result,"  "))
	result.erase("trail");print("SPA_PAIRED_MERGE ",JSON.stringify(result))
