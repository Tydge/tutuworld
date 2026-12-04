extends "res://tests/spa_resident_journey.gd"
## Replay a simultaneous merge observed on the actual icefield shop street.
const Meeting = preload("res://tests/fixtures/spa_street_meeting.gd")
const Passing = preload("res://scripts/spa/resident_passing.gd")
const IDS := ["SnowPanda","SnowBunny1"]
const CROSSINGS := [
	# Both of these positions and both final lane targets came from the two original residents.
	{"panda":Vector3(-44.35418,2.315865,-8.457502),"bunny":Vector3(-44.35157,2.307523,-10.10253),"path_z":-9.5,"next":Vector2(-40.,-9.5),"player":Vector3(-46.9862,2.469605,-9.5)},
	# The later bend where the same player actually stopped a second time. Place the companion
	# on the other shoulder at the observed safe head clearance, and hold that player still.
	{"panda":Vector3(-36.64323,1.756945,-11.07077),"bunny":Vector3(-36.64062,1.75,-9.42477),"path_z":-10.507,"next":Vector2(-36.5,-10.55),"player":Vector3(-31.7686,1.433171,-9.499367)}
]

func result_name() -> String:return "SPA_RESIDENT_MERGES_RESULT"

func watch_island(map_id:String) -> void:
	if map_id!="icefield":return
	session.state().map_id=map_id
	session.set_testing_time(14,15)
	change_scene_to_file(Maps.scene(map_id))
	await scene_changed
	var city=current_scene
	while city.preparing or not city.navigation.ready_for_paths:await physics_frame
	var rows:=[]
	for index in CROSSINGS.size():
		rows.append(await crossing(city,CROSSINGS[index],index))
	results[map_id]={"crossings":rows}

func crossing(city:Node3D, site:Dictionary, index:int) -> Dictionary:
	var sim=session.local_baths.clock("icefield")
	sim.reset()
	sim.bind(city)
	sim.rng.seed=719
	sim.next_guest=10000.
	for npc:CharacterBody3D in city.npcs:
		sim.trips[str(npc.name)]=0 if npc.name==IDS[0] else 1 if npc.name==IDS[1] else 5
	if not check(sim.launch(city,"icefield") and sim.launch(city,"icefield"),"两名冰原原居民从原岗位各自获得一次出游"):return {}
	var meeting:=Meeting.new()
	var player:CharacterBody3D=city.bunny
	player.position=site.player
	player.velocity=Vector3.ZERO
	player.walking_intent=Vector2.ZERO
	player.reset_network_motion()
	var original:={}
	var past:={}
	var base_distance:={}
	var lengths:={}
	for g:Dictionary in sim.guests:
		if not check(g.key in IDS and city.targets[g.key].node==g.actor,"使用原有居民节点及其本人的街道"):return {}
		var at:Vector3=site.panda if g.key==IDS[0] else site.bunny
		var ground:=meeting.ground(city,at)
		if not check(ground.is_finite(),"并线站位在真实地面"):return {}
		at.y=ground.y-.014
		var actor:CharacterBody3D=g.actor
		actor.position=at
		actor.velocity=Vector3.ZERO
		actor.walking=false
		var d:=PackedFloat32Array([0.])
		for i in range(1,g.street.size()):d.append(d[-1]+Passing.flat(g.street[i]-g.street[i-1]).length())
		g.cursor=-1
		for i in g.track.size():
			if Passing.flat(g.track[i]).distance_to(site.next)<.06:g.cursor=i;break
		if not check(g.cursor>0,"准确定位到既有商街的这一段"):return {}
		var end:=meeting.ground(city,Vector3(at.x,at.y,site.path_z))
		end.y-=.014
		g.passing={"points":PackedVector3Array([at,end]),"cursor":1,"resume":g.cursor}
		past[g.key]=at
		lengths[g.key]=d
		base_distance[g.key]=meeting.line_reading(at,g.street,d,g.cursor).x
		original[g.key]=g
	var completed:={}
	var minimum_gap:=INF
	var closest_player:=INF
	var static_hits:=0
	var unsupported:=0
	var largest_step:=0.
	var player_drift:=0.
	var mutual_at_start:=true
	for tick in 1800:
		for id:String in IDS:
			var g:Dictionary=original[id]
			var actor:CharacterBody3D=g.actor
			var peer:CharacterBody3D=original[IDS[1] if id==IDS[0] else IDS[0]].actor
			var gap:=Passing.flat(actor.position-peer.position).length()
			minimum_gap=minf(minimum_gap,gap)
			closest_player=minf(closest_player,Passing.flat(actor.position-player.position).length())
			if tick==0:
				var target:Vector3=g.passing.points[1]
				mutual_at_start=mutual_at_start and not Passing.can_advance(actor,actor.position,actor.position.move_toward(target,.043),[peer])
			if meeting.touches_scenery(city,actor,past[id],actor.position):static_hits+=1
			var floor_position:=meeting.ground(city,actor.position)
			if not floor_position.is_finite() or absf(floor_position.y-actor.position.y)>.32:unsupported+=1
			largest_step=maxf(largest_step,actor.position.distance_to(past[id]))
			past[id]=actor.position
			var read:=meeting.line_reading(actor.position,g.street,lengths[id],g.cursor)
			if g.phase=="approach" and g.get("passing",{}).is_empty() and read.x-base_distance[id]>10. and read.y<.22 and not completed.has(id):
				completed[id]={"tick":tick,"route_progress_m":read.x-base_distance[id],"route_offset_m":read.y}
		player_drift=maxf(player_drift,Passing.flat(player.position-site.player).length())
		if completed.size()==2:break
		await physics_frame
	var final_positions:={}
	for id:String in IDS:
		var g:Dictionary=original[id]
		var peer:CharacterBody3D=original[IDS[1] if id==IDS[0] else IDS[0]].actor
		final_positions[id]={"position":str(g.actor.position),"phase":g.phase,"cursor":g.cursor}
		if not completed.has(id):
			var pass_:Dictionary=g.get("passing",{})
			var path:PackedVector3Array=g.track if pass_.is_empty() else pass_.points
			var cursor:int=g.cursor if pass_.is_empty() else pass_.cursor
			var target:Vector3=path[mini(cursor,path.size()-1)]
			var probe:Vector3=g.actor.position.move_toward(target,.042)
			var blocked=player if not Passing.can_advance(g.actor,g.actor.position,probe,[player]) else peer if not Passing.can_advance(g.actor,g.actor.position,probe,[peer]) else null
			print("MERGE_STALLED ",JSON.stringify({"id":id,"phase":g.phase,"position":str(g.actor.position),"raw_target":str(g.track[mini(g.cursor,g.track.size()-1)]),"step_target":str(target),"other":str(peer.position),"waiting":g.get("merge_wait",0.),"block":str(blocked.name) if blocked else "","plan":str(pass_),"elapsed":sim.elapsed}))
	check(mutual_at_start,"两人的原路径确实会同时挤入对方头部净空")
	check(completed.size()==2,"玩家持续静止时两名原居民都并回本人原街并继续十米")
	check(player_drift<.04 and closest_player>1.35,"候车玩家始终留在原地并保有全身空间")
	check(minimum_gap>=Passing.clearance(original[IDS[0]].actor,original[IDS[1]].actor)-.075,"两位居民全程头身保有净空")
	check(static_hits==0 and unsupported==0 and largest_step<.13,"每一步均着地且真实头身不穿场景")
	return {"index":index,"completed":completed,"final":final_positions,"mutual_block_at_start":mutual_at_start,"player_drift_m":player_drift,"min_resident_distance_m":minimum_gap,"nearest_player_center_m":closest_player,"static_sweep_hits":static_hits,"unsupported_steps":unsupported,"largest_step_m":largest_step}
