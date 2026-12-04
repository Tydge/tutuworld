extends "res://tests/spa_resident_journey.gd"
## Three locals share the surveyed ice-town street and narrow resort doorway.
## A distant player watching them must not induce detours or mutual waiting.

func result_name() -> String:
	return "SPA_STREET_GROUP_RESULT"

func watch_island(map_id:String)->void:
	if map_id!="icefield":return
	session.state().map_id=map_id
	session.set_testing_time(14,15)
	change_scene_to_file(Maps.scene(map_id))
	await scene_changed
	var city:Node3D=current_scene
	while city.preparing or not city.navigation.ready_for_paths:await physics_frame
	var sim:RefCounted=session.local_baths.clock(map_id)
	sim.reset()
	sim.bind(city)
	sim.next_guest=10000.
	sim.rng.seed=719
	var onlooker:=Vector3(-75.,3.,15.)
	var floor_query:=PhysicsRayQueryParameters3D.create(onlooker+Vector3.UP*8.,onlooker+Vector3.DOWN*8.,8)
	var surface:Dictionary=city.get_world_3d().direct_space_state.intersect_ray(floor_query)
	if not check(not surface.is_empty(),"观察者站在商街外的真实地面"):return
	city.bunny.position=surface.position+Vector3.UP*.04
	for tick in 24:await physics_frame
	onlooker=city.bunny.position
	var expected:={}
	for id:String in ["SnowPanda","SnowBunny1","SnowCat"]:
		for npc:CharacterBody3D in city.npcs:
			sim.trips[str(npc.name)]=0 if npc.name==id else 10
		if not check(sim.launch(city,map_id),"普通居民接受一次真实出游 "+id):return
		expected[id]=city.targets[id].node
	var group:Array=sim.guests.duplicate()
	group.sort_custom(func(a:Dictionary,b:Dictionary):return a.speed>b.speed)
	var previous:={}
	var crossings:={}
	var peak_stop:={}
	var current_stop:={}
	var detours:=0
	var smallest_gap:=INF
	var start_of_street:=Vector2(-53.,-9.5)
	var next_turn:=Vector2(-40.,-9.5)
	# Start a spaced queue on the shared segment of each actor's own full route.
	# The separate crossing test covers their natural departures from home.
	for i in group.size():
		var trip:Dictionary=group[i]
		var index:=-1
		for n in range(1,trip.street.size()):
			var a:Vector3=trip.street[n-1]
			var b:Vector3=trip.street[n]
			if Vector2(a.x,a.z).distance_to(start_of_street)<.04 and Vector2(b.x,b.z).distance_to(next_turn)<.04:
				index=n
				break
		if not check(index>0,"在本人既有路书找到同一段商街 "+str(trip.key)):return
		trip.cursor=index
		trip.actor.position=trip.street[index-1].lerp(trip.street[index],(.51-.23*i))
		previous[trip.key]=trip.actor.position
		peak_stop[trip.key]=0
		current_stop[trip.key]=0
	for tick in 2600:
		await physics_frame
		for trip:Dictionary in group:
			var id:String=trip.key
			if crossings.has(id):continue
			if trip.phase!="approach":
				crossings[id]=tick
				continue
			var actor:CharacterBody3D=trip.actor
			if not trip.get("passing",{}).is_empty():detours+=1
			current_stop[id]=int(current_stop[id])+1 if actor.position.distance_squared_to(previous[id])<.000001 else 0
			peak_stop[id]=maxi(int(peak_stop[id]),int(current_stop[id]))
			previous[id]=actor.position
			for other:Dictionary in group:
				if other.key!=id and other.phase=="approach":
					smallest_gap=minf(smallest_gap,actor.position.distance_to(other.actor.position))
		if crossings.size()==3:break
	var unmoved:=Vector2(city.bunny.position.x-onlooker.x,city.bunny.position.z-onlooker.z).length()
	check(crossings.size()==3,"三名居民沿普通商街和窄门依次入园")
	check(detours==0,"玩家远观时同向汤客沿原路前行")
	check(smallest_gap>1.55,"头身在同向队列保持净空")
	check(unmoved<.08,"观察者始终留在自己的位置")
	for trip:Dictionary in group:
		check(trip.actor==expected[trip.key] and int(peak_stop[trip.key])<30,"同一名居民全程持续前进 "+str(trip.key))
	results[map_id]={"entrance_ticks":crossings,"peak_stopped_physics_ticks":peak_stop,"passing_physics_ticks":detours,"minimum_distance_metres":smallest_gap,"observer_drift_m":unmoved}
