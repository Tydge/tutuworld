extends RefCounted
## Recreate the measured crossing of two original residents at the ice town's shop street.
const Streets=preload("res://scripts/spa/resident_routes.gd")
const Meeting=preload("res://tests/fixtures/spa_street_meeting.gd")
const Passing=preload("res://scripts/spa/resident_passing.gd")
const FIRST:="SnowPanda"
const SECOND:="SnowBunny1"
const SEED:=719
var origins:={}
var starts:={}
var closest:={}
var previous:={}
var largest_steps:={}
var step_observations:={}
var previous_motion_tick:={}
var previous_motion_wall:={}
var scene_contacts:={}
var street_lengths:={}
var junction_arc:={}
var clear_ground:={}
var resumed:={}
var sample_frame:=0
var bystander_drift:=0.
var bystander_settle:=0.
var beside_start:=Vector3.INF
var traces:Array[Dictionary]=[]
var bystander_evidence:={}
var bystander_frames:=0
var bystander_log:Array[Dictionary]=[]
var bystander_nearest:={}
var observed_contact_frames:=0
var northern_branch:=false
var northern_retry_phase:=.48
var branch_decisions:Array[Dictionary]=[]

func priority(clock_,world:Node3D,id:String) -> void:
	for actor:CharacterBody3D in world.npcs:
		clock_.trips[str(actor.name)]=0 if str(actor.name)==id else 10
	clock_.rng.seed=SEED

func dispatch(clock_,world:Node3D,id:String) -> Dictionary:
	priority(clock_,world,id)
	var original:CharacterBody3D=world.targets[id].node
	var start:=original.position
	if not clock_.launch(world,"icefield"):return {}
	for trip:Dictionary in clock_.guests:
		if trip.actor==original and str(trip.key)==id and trip.phase=="approach" and trip.origin.distance_to(start)<.001:
			origins[id]=str(start)
			return trip
	return {}

## Production chooses speed just after the randomized order of every eligible neighbor.
## Preview that exact draw to schedule the second actual departure. Players and residents
## use their regular movement, collisions and original street from departure onward.
func departure_speed(clock_,world:Node3D,id:String) -> float:
	var rng:=RandomNumberGenerator.new();rng.seed=SEED
	for actor:CharacterBody3D in world.npcs:
		if clock_.can_depart(world,actor):rng.randf()
	return rng.randf_range(2.25,2.75)*world.targets[id].node.rig_profile.walk_speed_scale

func seconds_to_junction(path:PackedVector3Array,index:int,position:Vector3,speed:float) -> float:
	var crossing:=Streets.icefield_shop_street()[0]
	var distance:=0.
	for k in range(index,path.size()):
		distance+=position.distance_to(path[k])
		if path[k].distance_to(crossing)<.025:return distance/speed
		position=path[k]
	return INF

func plan_departures(qa:SceneTree,world:Node3D,clock_) -> Dictionary:
	clock_.next_guest=100000.
	var primary:=dispatch(clock_,world,FIRST)
	if not qa.check(not primary.is_empty(),"团雪从既有全天日程的原位置按营业规则出发"):return {}
	var observed:CharacterBody3D=world.targets[SECOND].node
	var route:=PackedVector3Array()
	var last:=Vector3.INF
	for tick in 6500:
		if tick%5==0 and clock_.can_depart(world,observed):
			if not last.is_finite() or observed.position.distance_to(last)>.35:
				route=Streets.street(world,observed.position);last=observed.position
			var t1:=seconds_to_junction(primary.street,primary.cursor,primary.actor.position,primary.speed)
			var t2:=seconds_to_junction(route,1,observed.position,departure_speed(clock_,world,SECOND))
			# The panda reaches x=-52 one metre past the junction. The player needs
			# about one second to walk from the saved start to the second resident.
			var delay:=1./float(primary.speed)+1.26
			if is_finite(t1) and is_finite(t2) and t1+delay<=t2:
				var secondary:=dispatch(clock_,world,SECOND)
				if not qa.check(not secondary.is_empty(),"霜铃自行离开原岗位，身份、起点和场景实体均一致"):return {}
				print("SPA_TWO_REAL_DEPARTURES ",JSON.stringify({"origins":origins,"lead_seconds_to_corner":t1,"second_seconds_to_corner":t2,"target_delay":delay,"tick":tick}))
				return {FIRST:primary,SECOND:secondary}
		await qa.physics_frame
	qa.check(false,"两位原街坊能够先后从本来所在的位置赴汤")
	return {}

## Restore the two ordinary, already admitted bodies just before the measured
## northern approach. The panda is on the surveyed eastbound street; the rabbit
## is traveling south to the -10 m grid row, then round the half-metre corner.
func recorded_northern_approach(qa:SceneTree,world:Node3D,clock_) -> Dictionary:
	var junction:=Streets.icefield_shop_street()[0]
	var trips:={}
	for id:String in [FIRST,SECOND]:
		var trip:=dispatch(clock_,world,id)
		if not qa.check(not trip.is_empty(),"回放前仍从当日日程取到原居民 "+id):return {}
		var junction_index: int=-1
		for i in trip.street.size():
			if trip.street[i].distance_to(junction)<.025:junction_index=i;break
		if not qa.check(junction_index>=0,"本人原有路书包含双肩会车街 "+id):return {}
		var actor:CharacterBody3D=trip.actor
		if id==FIRST:
			actor.position=Vector3(-52.00954,2.8323,-9.5)
			actor.velocity=Vector3(2.465744,-.169358,0.)
			trip.cursor=junction_index+1
			trip.next_passing_check=clock_.elapsed+.146
		else:
			actor.position=Vector3(-53.,2.864637,-7.558098)
			actor.velocity=Vector3(0.,.01236,-2.311928)
			var route:=PackedVector3Array([actor.position,Vector3(-53.,2.878498,-10.)])
			route.append_array(trip.street.slice(junction_index))
			trip.street=route;trip.track=route;trip.cursor=1
			# Public-clock retries can start anywhere in a 0.55 s interval.
			# 0.48 s recreates the natural 266-step journey to within one tick.
			for argument:String in OS.get_cmdline_user_args():
				if argument.begins_with("--north-retry="):northern_retry_phase=clampf(argument.trim_prefix("--north-retry=").to_float(),0.,Passing.RETRY)
			trip.next_passing_check=clock_.elapsed+northern_retry_phase
		actor.walking=true;trip.speed=actor.velocity.length()
		trip.pos=Vector2(actor.position.x-trip.center.x,actor.position.z-trip.center.z)
		trips[id]=trip
	return trips

func note_northern_options(world:Node3D,player:CharacterBody3D,trips:Dictionary) -> void:
	var sample:Dictionary={"tick":sample_frame,"player":str(player.position),"intent":str(player.walking_intent),"residents":{}}
	var bodies:Array=[player,trips[FIRST].actor,trips[SECOND].actor]
	for id:String in trips:
		var t:Dictionary=trips[id]
		var passage:Dictionary=t.get("passing",{})
		var track:PackedVector3Array=t.track if passage.is_empty() else passage.points
		var index:int=t.cursor if passage.is_empty() else passage.cursor
		var target:Vector3=track[mini(index,track.size()-1)]
		var position:Vector3=t.actor.position
		var blocked_by:Array=[]
		for body:CharacterBody3D in bodies:
			if not Passing.can_advance(t.actor,position,position.move_toward(target,.039),[body]):blocked_by.append(str(body.name))
		var normal:=Passing.plan(world,t,[player],bodies)
		var alone:=Passing.plan(world,t,[player],[player])
		sample.residents[id]={"position":str(position),"next":str(target),"street_cursor":t.cursor,"shoulder_cursor":passage.get("cursor",-1),"blocked_by":blocked_by,"real_plan":str(normal.get("points",[])),"plan_without_other_neighbor":str(alone.get("points",[]))}
	branch_decisions.append(sample)

func prepare_measurement(trips:Dictionary) -> void:
	var junction:=Streets.icefield_shop_street()[0]
	for id:String in trips:
		var route:PackedVector3Array=trips[id].street
		var lengths:=PackedFloat32Array([0.])
		for k in range(1,route.size()):
			lengths.append(lengths[-1]+Vector2(route[k].x-route[k-1].x,route[k].z-route[k-1].z).length())
			if route[k].distance_to(junction)<.025 and not junction_arc.has(id):junction_arc[id]=lengths[k]
		street_lengths[id]=lengths

func first_scenery_contact(world:Node3D,actor:CharacterBody3D,from:Vector3,to:Vector3) -> Array:
	var names:=[]
	var space:=world.get_world_3d().direct_space_state
	for child:Node in actor.get_children():
		if not child is CollisionShape3D or child.disabled:continue
		var query:=PhysicsShapeQueryParameters3D.new()
		query.shape=child.shape;query.collision_mask=5;query.margin=.012
		query.transform=Transform3D(Basis.IDENTITY,from)*child.transform;query.motion=to-from
		var hit:=space.cast_motion(query)
		var fraction:=clampf(hit[0]+.02,0.,1.) if not hit.is_empty() else 1.
		query.transform.origin+=query.motion*fraction;query.motion=Vector3.ZERO
		for result:Dictionary in space.intersect_shape(query,12):
			var object:Node3D=result.collider as Node3D
			if object:names.append([str(child.name),str(object.get_path()),str(object.global_position)])
	return names

func positions_from(world:Node3D,point:Vector3) -> Dictionary:
	var distances:={}
	for id:String in [FIRST,SECOND]:
		var actor:CharacterBody3D=world.targets[id].node
		distances[id]={"at":str(actor.position),"xz_metres":Vector2(actor.position.x-point.x,actor.position.z-point.z).length()}
	return distances

func pose_empty(world:Node3D,body:CharacterBody3D,point:Vector3) -> bool:
	var space:=world.get_world_3d().direct_space_state
	for child:Node in body.get_children():
		if not child is CollisionShape3D or child.disabled:continue
		var query:=PhysicsShapeQueryParameters3D.new()
		query.shape=child.shape;query.transform=Transform3D(Basis.IDENTITY,point)*child.transform
		query.collision_mask=body.collision_mask & ~8;query.exclude=[body.get_rid()];query.margin=.04
		if not space.intersect_shape(query,1).is_empty():return false
	return true

func settle_beside(qa:SceneTree,world:Node3D,walker:CharacterBody3D,beside:CharacterBody3D,probe:RefCounted) -> bool:
	var station:=Vector3(-47.,2.5,-4.5) if OS.get_cmdline_user_args().has("--north-corner") else Vector3(-53.,2.88,-7.05)
	var point:Vector3=probe.ground(world,station)
	var ready:=false
	for tick in 310:
		if point.is_finite() and pose_empty(world,beside,point):
			ready=true;break
		await qa.physics_frame
	if not qa.check(ready,"两位街坊还未启程时，旁观者在原街边有双动力碰撞体均能容纳的空位"):return false
	beside.position=point;beside.velocity=Vector3.ZERO;beside.reset_network_motion()
	for frame in 20:await qa.physics_frame
	beside_start=beside.position
	bystander_evidence={"saved_setup":str(point),"feet_after_settling":str(beside_start),"original_distances_before_departures":positions_from(world,beside_start),"walker_start":str(walker.position),"engine_body_and_head_clear":pose_empty(world,beside,beside_start),"at_input_start":{}}
	return qa.check(bystander_evidence.engine_body_and_head_clear,"旁观者先正常贴地，待原住民到来前真实头部与身体均无重叠")

func observe_beside(world:Node3D,beside:CharacterBody3D) -> void:
	bystander_frames+=1
	var offset:=beside.position-beside_start
	var moved:=Vector2(offset.x,offset.z).length()
	var growing:=moved>bystander_drift+.008
	bystander_drift=maxf(bystander_drift,moved);bystander_settle=maxf(bystander_settle,absf(offset.y))
	var last_contacts:=[]
	for i in beside.get_slide_collision_count():
		var hit:KinematicCollision3D=beside.get_slide_collision(i)
		var other:=hit.get_collider() as CharacterBody3D
		if other:last_contacts.append({"path":str(other.get_path()),"other_position":str(other.global_position),"normal":str(hit.get_normal())})
	if not last_contacts.is_empty():observed_contact_frames+=1
	var distances:=positions_from(world,beside.position)
	for id:String in distances:bystander_nearest[id]=minf(float(bystander_nearest.get(id,INF)),float(distances[id].xz_metres))
	if growing or (not last_contacts.is_empty() and observed_contact_frames<=14) or bystander_frames%90==1:
		bystander_log.append({"tick_from_before_departures":bystander_frames,"at":str(beside.position),"horizontal_drift_m":moved,"originals":distances,"dynamic_collision":last_contacts})

func watch(world:Node3D,player:CharacterBody3D,trips:Dictionary,probe:RefCounted) -> void:
	sample_frame+=1
	if northern_branch and sample_frame in [1,30,60,65,80,120,160,185,200,220,250]:
		note_northern_options(world,player,trips)
	var row:={"tick":sample_frame,"player":str(player.position)}
	for id:String in [FIRST,SECOND]:
		var trip:Dictionary=trips[id]
		var actor:CharacterBody3D=trip.actor
		var here:=actor.position
		if not starts.has(id):starts[id]=str(here)
		if previous.has(id) and not resumed.has(id) and trip.phase=="approach":
			var before:Vector3=previous[id]
			var metres:=before.distance_to(here)
			if metres>.0001:
				var now:=Time.get_ticks_usec()
				if metres>float(largest_steps.get(id,0.)):
					var physics_intervals:=sample_frame-int(previous_motion_tick.get(id,sample_frame-1))
					var wall_ms:=(now-int(previous_motion_wall.get(id,now)))/1000.
					step_observations[id]={"tick":sample_frame,"physics_ticks_since_last_motion":physics_intervals,"wall_ms_since_last_motion":wall_ms,"metres":metres,"before":str(before),"after":str(here),"authoritative_velocity":str(actor.velocity),"engine_process_frame":Engine.get_process_frames(),"engine_physics_tick":Engine.get_physics_frames()}
				largest_steps[id]=maxf(float(largest_steps.get(id,0.)),metres)
				previous_motion_tick[id]=sample_frame;previous_motion_wall[id]=now
			if not scene_contacts.has(id) and before.distance_squared_to(here)>.000001 and probe.touches_scenery(world,actor,before,here):
				scene_contacts[id]={"tick":sample_frame,"from":str(before),"to":str(here),"hits":first_scenery_contact(world,actor,before,here)}
		previous[id]=here
		var ground:Vector3=probe.ground(world,here)
		if not resumed.has(id) and (not ground.is_finite() or absf((ground.y-.04)-here.y)>.32):clear_ground[id]=false
		var gap:=Vector2(player.position.x-here.x,player.position.z-here.z).length()
		closest[id]=minf(float(closest.get(id,INF)),gap)
		if not resumed.has(id) and junction_arc.has(id) and trip.phase=="approach" and trip.get("passing",{}).is_empty():
			var route_sample:Vector2=probe.line_reading(here,trip.street,street_lengths[id],trip.cursor)
			var downstream:=route_sample.x-float(junction_arc[id])
			if downstream>10.5 and route_sample.y<.22:
				resumed[id]={"tick":sample_frame,"at":str(here),"ordinary_id":str(actor.name),"same_original":world.targets[id].node==actor,"arc_beyond_intersection_m":downstream,"offset_to_next_original_segment_m":route_sample.y}
		row[id]=str(here)
	if sample_frame%30==1:traces.append(row)

func run(qa:SceneTree,world:Node3D,player:CharacterBody3D,beside:CharacterBody3D,move:Callable,probe:RefCounted) -> Dictionary:
	var resort:RefCounted=world.session.get("local_baths")
	if not resort:resort=world.session.get("spa")
	var clock_=resort.clock("icefield")
	clock_.next_guest=100000.
	var track_beside:Callable
	if beside:
		if not await settle_beside(qa,world,player,beside,probe):return {}
		track_beside=observe_beside.bind(world,beside)
		qa.physics_frame.connect(track_beside)
	northern_branch=OS.get_cmdline_user_args().has("--north-corner")
	var trips:=recorded_northern_approach(qa,world,clock_) if northern_branch else await plan_departures(qa,world,clock_)
	if trips.size()!=2:
		if track_beside.is_valid():qa.physics_frame.disconnect(track_beside)
		return {}
	prepare_measurement(trips)
	if northern_branch and beside:
		qa.check(pose_empty(world,beside,beside.position),"还原两名街坊来路时，第二位玩家仍站在空闲实地")
	var sample:Callable=watch.bind(world,player,trips,probe)
	probe.positioned.connect(func(_actor:CharacterBody3D):
		if beside:bystander_evidence.at_input_start=positions_from(world,beside.position)
		qa.physics_frame.connect(sample),CONNECT_ONE_SHOT)
	var crossing:Dictionary=await probe.trial(world,player,beside,move,qa,false,FIRST,Vector3.INF,true)
	if qa.physics_frame.is_connected(sample):
		for tick in 1200:
			if resumed.size()==2:break
			await qa.physics_frame
		qa.physics_frame.disconnect(sample)
	qa.check(starts.size()==2 and origins.size()==2,"确实遇到正在路上的两具原居民身体")
	for id:String in [FIRST,SECOND]:
		qa.check(float(closest.get(id,INF))<4.6,"玩家实际与原街坊碰面 "+id)
		qa.check(resumed.get(id,{}).get("same_original",false),"相遇后原居民亲自走到前方十米并重新接回原街 "+id)
		qa.check(not scene_contacts.get(id,false) and clear_ground.get(id,true) and float(largest_steps.get(id,INF))<.28,"原居民的真实全身连续通行且不穿街边风景 "+id)
	if beside:
		qa.physics_frame.disconnect(track_beside)
		bystander_evidence.merge({"frames":bystander_frames,"closest_original_m":bystander_nearest,"frames_with_live_body_contact":observed_contact_frames,"samples":bystander_log})
		qa.check(bystander_drift<.22,"两位原居民出发前就站在一旁的第二名玩家全程保持水平站位")
	var row:={"active_player_species":player.rig_profile.species_id,"stationary_player_species":beside.rig_profile.species_id if beside else "","origins":origins,"at_input_start":starts,"closest_to_player_m":closest,"largest_real_steps_m":largest_steps,"largest_authority_steps_and_intervals":step_observations,"resumed":resumed,"second_player_from_before_departure":bystander_evidence,"stationary_second_player_horizontal_drift_m":bystander_drift,"stationary_second_player_vertical_ground_settle_m":bystander_settle,"scenery_contacts":scene_contacts,"clear_ground":clear_ground,"path_samples":traces,"meeting":crossing}
	if northern_branch:
		row["recorded_northern_shoulder_options"]=branch_decisions
		row["remaining_seconds_to_first_route_retry"]=northern_retry_phase
		qa.check(crossing.get("real_initial_collision_shapes",[true]).is_empty(),"北支进场时真实玩家头部和躯干均有净空")
		qa.check(crossing.get("longest_continuous_player_stop_ticks",120)<120,"北支持续前进时不会被停在路口的街坊身体挡住两秒")
	print("SPA_TWO_RESIDENT_CROSSING ",JSON.stringify(row))
	return row
