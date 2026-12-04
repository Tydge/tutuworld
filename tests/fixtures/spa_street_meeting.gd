extends RefCounted
## Recreate two head-on meetings from a real player's run, using a resident already on its journey.
const Streets=preload("res://scripts/spa/resident_routes.gd")
const Sites=preload("res://scripts/spa/sites.gd")
const BathCheck=preload("res://tests/fixtures/spa_bathing_evidence.gd")
signal positioned(guest:CharacterBody3D)
const RANGES={"valley":Vector2(-92.,-90.),"icefield":Vector2(-52.,-50.)}

func ground(world:Node3D,point:Vector3) -> Vector3:
	var ray:=PhysicsRayQueryParameters3D.create(point+Vector3.UP*6.,point+Vector3.DOWN*8.,8)
	var hit:=world.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position+Vector3.UP*.04 if not hit.is_empty() else Vector3.INF

func touches_scenery(world:Node3D,actor:CharacterBody3D,start:Vector3,finish:Vector3) -> bool:
	var query:=PhysicsShapeQueryParameters3D.new();query.collision_mask=5;query.margin=.01
	var space:=world.get_world_3d().direct_space_state
	for part:Node in actor.get_children():
		if not part is CollisionShape3D or part.disabled:continue
		query.shape=part.shape;query.transform=Transform3D(Basis.IDENTITY,start)*part.transform
		query.motion=finish-start
		if not query.motion.is_zero_approx() and space.cast_motion(query)[0]<.998:return true
		query.transform.origin+=query.motion;query.motion=Vector3.ZERO
		if not space.intersect_shape(query,1).is_empty():return true
	return false

func player_contact(world:Node3D,player:CharacterBody3D,goal:Vector3) -> Dictionary:
	var contacts:=[]
	for i in player.get_slide_collision_count():
		var hit:KinematicCollision3D=player.get_slide_collision(i)
		var wall:Node3D=hit.get_collider() as Node3D
		if wall:contacts.append({"node":str(wall.get_path()),"at":str(wall.position),"normal":str(hit.get_normal()),"contact_point":str(hit.get_position())})
	var nearby:=[]
	for neighbor:CharacterBody3D in world.npcs:
		if BathCheck.horizontal(neighbor.position,player.position)<4.:
			nearby.append({"id":str(neighbor.name),"position":str(neighbor.position),"action":neighbor.action,"velocity":str(neighbor.velocity),"on_spa_trip":neighbor.has_meta("spa_visit"),"visible":neighbor.visible})
	var direction:=Vector3(goal.x-player.position.x,0.,goal.z-player.position.z).normalized()
	var ahead:=[]
	for distance:float in [0.,.12,.45,1.]:
		var foot:=player.position+direction*distance
		var ray:=PhysicsRayQueryParameters3D.create(foot+Vector3.UP*.8,foot+Vector3.DOWN*.8,8)
		var hit:=world.get_world_3d().direct_space_state.intersect_ray(ray)
		ahead.append({"forward_m":distance,"world_can_walk":world.can_walk(foot),"floor_y":hit.position.y if hit else null,"normal":str(hit.normal) if hit else ""})
	var swept:=[]
	var space:=world.get_world_3d().direct_space_state
	for part:Node in player.get_children():
		if not part is CollisionShape3D or part.disabled:continue
		var probe:=PhysicsShapeQueryParameters3D.new()
		probe.shape=part.shape;probe.transform=part.global_transform;probe.transform.origin+=direction*.14
		probe.collision_mask=player.collision_mask & ~8;probe.exclude=[player.get_rid()]
		for hit:Dictionary in space.intersect_shape(probe,12):
			var other:Node3D=hit.collider as Node3D
			if other:swept.append([str(part.name),str(other.get_path()),str(other.global_position)])
	return {"position":str(player.position),"goal":str(goal),"desired_direction":str(direction),"intent":str(player.walking_intent),"velocity":str(player.velocity),"move_up":Input.is_action_pressed("move_up"),"can_move":player.can_move,"is_player_seated":player.seated,"action":player.action,"world_paused":world.paused,"text_entry":world.is_text_entry_active(),"on_floor":player.is_on_floor(),"contacts":contacts,"all_nearby_original_actors":nearby,"ground_ahead":ahead,"physical_bodies_14cm_ahead":swept}

func steer_to(qa:SceneTree,player:CharacterBody3D,goal:Vector3,move:Callable,first_tick:int,limit:int) -> bool:
	for tick in limit:
		var direction:=goal-player.position;direction.y=0.
		if direction.length()<.45:
			move.call(Vector3.ZERO,first_tick+tick);return true
		move.call(direction.normalized(),first_tick+tick)
		await qa.physics_frame
	move.call(Vector3.ZERO,first_tick+limit)
	return false

func try_steering(qa:SceneTree,world:Node3D,player:CharacterBody3D,goal:Vector3,move:Callable) -> Dictionary:
	var at:=player.position
	var direction:=goal-at;direction.y=0.;direction=direction.normalized()
	var side:=Vector3(-direction.z,0.,direction.x)
	for sign_:float in [-1.,1.]:
		var corner:=ground(world,at+side*1.8*sign_)
		if not corner.is_finite():continue
		if not await steer_to(qa,player,corner,move,1203,110):continue
		var beyond:=ground(world,goal+side*1.8*sign_)
		if not beyond.is_finite():continue
		var cleared:=await steer_to(qa,player,beyond,move,1503,200)
		var returned:=await steer_to(qa,player,goal,move,1803,140)
		if cleared and returned:return {"reached_original_goal":true,"start":str(at),"side_waypoint":str(corner),"outgoing_waypoint":str(beyond),"final":str(player.position)}
	return {"reached_original_goal":false,"start":str(at),"final":str(player.position)}

## Measure along the actual resident's unchanged world-space itinerary, even when the town street turns.
func line_reading(position:Vector3,route:PackedVector3Array,distances:PackedFloat32Array,cursor:int) -> Vector2:
	var finish:=clampi(cursor,1,route.size()-1)
	var a:=Vector2(route[finish-1].x,route[finish-1].z)
	var b:=Vector2(route[finish].x,route[finish].z)
	var at:=Vector2(position.x,position.z)
	var closest:=Geometry2D.get_closest_point_to_segment(at,a,b) if a.distance_squared_to(b)>.000001 else a
	return Vector2(distances[finish-1]+a.distance_to(closest),at.distance_to(closest))

func trial(world:Node3D,player:CharacterBody3D,bystander:CharacterBody3D,move:Callable,qa:SceneTree,parked:=false,expected_resident:="",beside_offset:=Vector3.INF,keep_beside_position:=false) -> Dictionary:
	var map_id:String=world.map_id
	var interval:Vector2=RANGES[map_id]
	var heading:=Vector3.LEFT if map_id=="valley" else Vector3.RIGHT
	var original:={}
	for actor:CharacterBody3D in world.npcs:original[str(actor.name)]=actor
	var visitor:CharacterBody3D
	var side_street:=OS.get_cmdline_user_args().has("--ice-side-street") and map_id=="icefield"
	if side_street:interval=Vector2(-57.,-44.)
	var expected_z:=26.85 if side_street else (Streets.icefield_shop_street()[0].z if map_id=="icefield" else Sites.approach(map_id).z)
	for tick in 11000:
		await qa.physics_frame
		for visit:Dictionary in world.session.spa_live(map_id).get("guests",[]):
			var id:=str(visit.get("resident_id",""))
			if visit.phase!="approach" or not original.has(id) or (side_street and id!="SnowCat") or (expected_resident!="" and id!=expected_resident):continue
			var candidate:CharacterBody3D=original[id]
			var moving_on_street:=absf(candidate.position.z-expected_z)<(2. if side_street else .40)
			var moving_toward_meeting:=candidate.velocity.length()>1. if side_street else candidate.velocity.dot(heading)>1.
			if candidate.position.x>=interval.x and candidate.position.x<=interval.y and moving_on_street and moving_toward_meeting:
				visitor=candidate;break
		if visitor:break
		if tick%1800==1799:
			var waiting:=[]
			for row:Dictionary in world.session.spa_live(map_id).get("guests",[]):
				waiting.append([row.resident_id,row.phase,row.position])
			print("SPA_STREET_WAIT ",map_id," tick=",tick," ",JSON.stringify(waiting))
	if not qa.check(is_instance_valid(visitor),map_id+" 原街坊沿自己既有行程抵达确实发生过碰撞的路段"):return {}
	var resident_start:=visitor.position
	var baths:RefCounted=world.session.get("local_baths")
	if not baths:baths=world.session.get("spa")
	var trip:Dictionary={}
	for record:Dictionary in baths.clock(map_id).guests:
		if record.actor==visitor:trip=record;break
	if not qa.check(not trip.is_empty() and trip.street.size()>=2,map_id+" 记录真实原居民出发时的街道路书"):return {}
	var original_street:PackedVector3Array=trip.street.duplicate()
	var distances:=PackedFloat32Array([0.])
	for i in range(1,original_street.size()):
		distances.append(distances[-1]+BathCheck.horizontal(original_street[i-1],original_street[i]))
	var base_arc:=line_reading(resident_start,original_street,distances,trip.cursor).x
	var rejoined_arc:=-1.
	var rejoined_offset:=-1.
	var start:=ground(world,resident_start+heading*5.)
	var destination:=ground(world,resident_start-heading*6.)
	if not qa.check(start.is_finite() and destination.is_finite(),map_id+" 对向路段两端都在真实地面"):return {}
	if bystander and not keep_beside_position:
		var offset:=beside_offset if beside_offset.is_finite() else heading*1.25+Vector3.FORWARD*1.15
		var side:=ground(world,resident_start+offset)
		if not qa.check(side.is_finite() and not touches_scenery(world,bystander,side,side),map_id+" 第二位联网玩家站在原路旁边且完整体型净空"):return {}
		bystander.position=side;bystander.velocity=Vector3.ZERO;bystander.reset_network_motion()
	player.position=start;player.velocity=Vector3.ZERO;player.reset_physics_interpolation()
	var start_gaps:Dictionary={}
	for original_id:String in original:
		var neighbor:CharacterBody3D=original[original_id]
		if neighbor.get_meta("presence",1.)>.999:start_gaps[original_id]=BathCheck.horizontal(start,neighbor.position)
	var initial_shapes:Array=[]
	for part in player.get_children():
		if not part is CollisionShape3D or part.disabled:continue
		var cast:=PhysicsShapeQueryParameters3D.new()
		cast.shape=part.shape;cast.transform=Transform3D(Basis.IDENTITY,start)*part.transform
		cast.exclude=[player.get_rid()];cast.collision_mask=player.collision_mask & ~8
		for overlap:Dictionary in world.get_world_3d().direct_space_state.intersect_shape(cast,10):
			initial_shapes.append([str(part.name),str(overlap.collider.get_path())])
	positioned.emit(visitor)
	var bystander_start:=bystander.position if bystander else Vector3.ZERO
	var direction:=-heading
	var previous:=visitor.position
	var greatest_progress:=0.;var max_pushback:=0.;var contact_frames:=0;var closest:=INF
	var last_motion_tick:=-1;var excess_step:=0.;var longest_step_seconds:=0.
	var max_body_step:=0.;var bystander_closest:=INF;var bystander_drift:=0.;var pass_tick:=-1
	var destination_tick:=-1;var seen_close:={};var cross_trace:Array[Dictionary]=[]
	var return_to_line:=-1;var greatest_off_surface:=0.;var scenery_hits:=0;var unsupported:=0;var standing_drift:=0.;var late_release:=false
	var blocked_frames:=0
	var longest_continuous_stop:=0
	var longest_stop_tick:=-1
	var blockage:Array[Dictionary]=[]
	var prior_player:=player.position
	var standing_ticks:=360 if parked else 0
	for tick in (1000 if parked else 720):
		if parked and tick==standing_ticks:
			# The narrow boardwalk may have no space for two broad animals. Let the
			# player continue up the original road after standing still for six seconds.
			late_release=return_to_line<0
			destination=ground(world,start+heading*15.)
			if not destination.is_finite():destination=start+heading*15.
		if parked and tick<standing_ticks:standing_drift=maxf(standing_drift,BathCheck.horizontal(start,player.position))
		var remaining:=Vector2(destination.x-player.position.x,destination.z-player.position.z)
		if tick>=standing_ticks and destination_tick<0 and remaining.length()<.55:destination_tick=tick
		move.call(Vector3(remaining.x,0,remaining.y).normalized() if tick>=standing_ticks and destination_tick<0 else Vector3.ZERO,tick)
		await qa.physics_frame
		if not parked and destination_tick<0 and tick>15 and BathCheck.horizontal(prior_player,player.position)<.004:
			blocked_frames+=1
			if blocked_frames>longest_continuous_stop:
				longest_continuous_stop=blocked_frames;longest_stop_tick=tick
			if blocked_frames in [15,60,120,240,420,600]:
				var state:=player_contact(world,player,destination)
				state.merge({"tick":tick,"stationary_frames":blocked_frames,"still_tracked_visitor":str(visitor.position)})
				blockage.append(state)
				print("SPA_STREET_BLOCKER ",map_id," ",JSON.stringify(state))
		else:blocked_frames=0
		prior_player=player.position
		var progress:=(player.position-start).dot(direction)
		greatest_progress=maxf(greatest_progress,progress);max_pushback=maxf(max_pushback,greatest_progress-progress)
		var gap:=BathCheck.horizontal(player.position,visitor.position)
		closest=minf(closest,gap)
		if bystander:
			bystander_closest=minf(bystander_closest,BathCheck.horizontal(bystander.position,visitor.position))
			bystander_drift=maxf(bystander_drift,BathCheck.horizontal(bystander_start,bystander.position))
		var surface:=ground(world,visitor.position)
		if surface.is_finite():greatest_off_surface=maxf(greatest_off_surface,absf(visitor.position.y-(surface.y-.04)))
		else:unsupported+=1
		if touches_scenery(world,visitor,previous,visitor.position):scenery_hits+=1
		var body_step:=visitor.position.distance_to(previous)
		if body_step>.001:
			var step_seconds:=float(tick-last_motion_tick)/Engine.physics_ticks_per_second
			if last_motion_tick>=0:
				# The offline actor publishes every physics tick. Dedicated servers
				# publish about ten times per second, including controlled backsteps.
				excess_step=maxf(excess_step,body_step-6.3*step_seconds-.12)
				if body_step>max_body_step:longest_step_seconds=step_seconds
			last_motion_tick=tick
		max_body_step=maxf(max_body_step,body_step);previous=visitor.position
		if return_to_line<0 and trip.phase=="approach" and trip.get("passing",{}).is_empty():
			var reading:=line_reading(visitor.position,original_street,distances,trip.cursor)
			if reading.x-base_arc>10. and reading.y<.22:
				return_to_line=tick;rejoined_arc=reading.x-base_arc;rejoined_offset=reading.y
		for n in player.get_slide_collision_count():
			if player.get_slide_collision(n).get_collider()==visitor:
				contact_frames+=1;break
		if gap<4.5:seen_close[visitor.name]=true
		if (player.position-visitor.position).dot(direction)>1.1 and pass_tick<0:pass_tick=tick
		if tick%15==0:cross_trace.append({"tick":tick,"player":str(player.position),"resident":str(visitor.position)})
		if parked:
			if return_to_line>=0 and tick>=standing_ticks:break
		elif destination_tick>=0 and return_to_line>=0:break
	move.call(Vector3.ZERO,1002)
	var resident_progress:=(visitor.position-resident_start).dot(heading)
	var measured:={"map":map_id,"travelling_resident_id":str(visitor.name),"resident_phase_at_entry":"approach","origin":str(resident_start),"player_start":str(start),"goal":str(destination),"max_pushback_m":max_pushback,"destination_tick":destination_tick,"pass_tick":pass_tick,"min_gap_m":closest,"resident_progress_m":resident_progress,"resident_max_step_m":max_body_step,"longest_step_interval_seconds":longest_step_seconds,"unexplained_step_after_speed_and_clock_margin_m":excess_step,"colliding_player_frames":contact_frames,"nearby_second_player":bystander!=null,"encounter_trace":cross_trace,"parked":parked,"parked_ticks":standing_ticks,"standing_drift_m":standing_drift,"waited_until_path_reopened":late_release,"rejoin_original_line_tick":return_to_line,"original_route_points":original_street.size(),"journey_arc_metres_after_meeting":rejoined_arc,"distance_to_original_route_when_rejoined_m":rejoined_offset,"selected_street_z":expected_z,"blocked_player_periods":blockage,"maximum_feet_to_ground_m":greatest_off_surface,"static_body_head_sweep_hits":scenery_hits,"missing_floor_frames":unsupported}
	measured.merge({"initial_distance_to_actual_neighbors_m":start_gaps,"real_initial_collision_shapes":initial_shapes,"longest_continuous_player_stop_ticks":longest_continuous_stop,"longest_stop_ended_at_tick":longest_stop_tick})
	if bystander:measured.merge({"second_player_start":str(bystander_start),"second_player_min_gap_m":bystander_closest,"second_player_drift_m":bystander_drift})
	if destination_tick<0 and not parked and not blockage.is_empty():
		measured.normal_steering_after_block=await try_steering(qa,world,player,destination,move)
	print("SPA_HEADON_MEETING ",JSON.stringify(measured))
	qa.check(not seen_close.is_empty(),map_id+" 角色原路接近同一个原居民")
	if parked:
		qa.check(standing_drift<.3,map_id+" 玩家在原坡道静止六秒保有自己站位")
	else:
		qa.check(pass_tick>=0,map_id+" 两人在原道路上正面相遇并顺利交错")
		qa.check(max_pushback<.60,map_id+" 玩家持续向前时未被居民推回超过0.6米")
		qa.check(destination_tick>=0 and destination_tick<250,map_id+" 十一米实路在四秒多内正常走完")
	qa.check(closest>.85 and excess_step<.02,map_id+" 居民的身体连续走过，未穿过玩家或瞬移避让")
	qa.check(scenery_hits==0 and unsupported==0 and greatest_off_surface<.32,map_id+" 绕行时真实头身不穿栏杆家具，脚下持续有步道")
	qa.check(return_to_line>=0 and world.targets.get(str(visitor.name),{}).get("node")==visitor,map_id+" 同一名原居民让行后重新走回原街中心线")
	if bystander:qa.check(bystander_drift<.3 and bystander_closest>.85,map_id+" 旁边真实第二位玩家保有站位且没有被居民穿过")
	return measured
