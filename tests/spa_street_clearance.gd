extends SceneTree
## Sweep the actual three species' body and head solids over the paths added
## outside the town navigation grids, in both directions against static scenery.
const Session=preload("res://scripts/services/session.gd")
const Maps=preload("res://scripts/services/map_routes.gd")
const Sites=preload("res://scripts/spa/sites.gd")
const Routes=preload("res://scripts/spa/resident_routes.gd")
const Factory=preload("res://scripts/characters/animal_factory.gd")
var actors:Dictionary={}
var failures:Array[String]=[]
var report:Dictionary={}
var query:=PhysicsShapeQueryParameters3D.new()

func _initialize()->void:run.call_deferred()

func inspect_edge(space:PhysicsDirectSpaceState3D, a:Vector3,b:Vector3,species:String)->String:
	var actor:CharacterBody3D=actors[species]
	for child in actor.get_children():
		if not child is CollisionShape3D or child.disabled:continue
		query.shape=child.shape
		query.transform=Transform3D(Basis.IDENTITY,a)*child.transform
		query.motion=Vector3.ZERO
		var contact:=space.intersect_shape(query,1)
		if not contact.is_empty():return "%s at %s near %s"%[child.name,a,contact[0].collider.get_path()]
		query.motion=b-a
		var sweep:=space.cast_motion(query)
		if sweep.size()==2 and sweep[0]<.999:
			var point:=a.lerp(b,minf(1.,sweep[1]+.006))
			query.transform=Transform3D(Basis.IDENTITY,point)*child.transform;query.motion=Vector3.ZERO
			contact=space.intersect_shape(query,1)
			return "%s between %s and %s: %s"%[child.name,a,b,contact[0].collider.get_path() if not contact.is_empty() else "static geometry"]
	return ""

func first_custom(city:Node3D,route:PackedVector3Array)->int:
	var end:=Sites.approach(city.map_id)
	if city.map_id=="icefield":end=Routes.icefield_shop_street()[0]
	elif city.map_id=="valley":
		for i in route.size():
			if absf(route[i].x+38.)<.1 and absf(route[i].z-Routes.Valley.ascent_path_z(-38.))<.1:return maxi(0,i-1)
	elif city.map_id=="aegean":
		# The baked hill survey uses fractional cells. The civic grid uses
		# integer coordinates. Shop doorway samples precede its first street.
		var front:=Routes.frontage(city,route[0])
		for i in range(front.size()+1,route.size()-3):
			if not is_equal_approx(route[i].x,roundf(route[i].x)) or not is_equal_approx(route[i].z,roundf(route[i].z)):return maxi(0,i-1)
	for i in range(route.size()-1,0,-1):
		if Vector2(route[i].x-end.x,route[i].z-end.z).length()<.08:return i-1
	return maxi(0,route.size()-4)

func run()->void:
	if not OS.get_cmdline_user_args().has("--test"):quit(2);return
	var session:=Session.new();session.name="Session";root.add_child(session)
	session.create_character("街道净空","panda","");session.settings.sound=false;session.set_testing_time(14,0)
	for species:String in Factory.SCENES:actors[species]=Factory.create(species)
	query.collision_mask=5
	for map_id:String in Maps.IDS:
		session.state().map_id=map_id;change_scene_to_file(Maps.scene(map_id));await scene_changed
		var city:=current_scene
		while city.preparing or not is_instance_valid(city.navigation) or not city.navigation.ready_for_paths:await physics_frame
		var space:PhysicsDirectSpaceState3D=city.get_world_3d().direct_space_state
		var checked:Dictionary={};var closest:=INF;var walkers:=0;var contact_count:=0
		for resident:CharacterBody3D in city.npcs:
			if not preload("res://scripts/spa/visitors.gd").is_ordinary(city.targets[str(resident.name)]):continue
			var path:=Routes.street(city,resident.position)
			if path.is_empty():failures.append(map_id+"/"+str(resident.name)+" no route");continue
			walkers+=1
			var first:=first_custom(city,path)
			for i in range(1,path.size()):
				var a:=path[i-1];var b:=path[i]
				if a.distance_squared_to(b)<.000001:continue
				if map_id=="icefield":
					var p:=Geometry2D.get_closest_point_to_segment(Vector2(-44,-13),Vector2(a.x,a.z),Vector2(b.x,b.z))
					closest=minf(closest,p.distance_to(Vector2(-44,-13)))
				if i<=first:continue
				for direction in [false,true]:
					var start:Vector3=b if direction else a
					var end:Vector3=a if direction else b
					if checked.get(start,{}).has(end):continue
					if not checked.has(start):checked[start]={}
					checked[start][end]=true
					for species:String in actors:
						var issue:=inspect_edge(space,start,end,species)
						if issue.is_empty():continue
						contact_count+=1
						if contact_count<8:print("STREET_CONTACT ",map_id," ",species," ",issue)
			if map_id=="icefield" and closest<2.25:failures.append("Snowman's arms are too close to "+str(resident.name))
		var count_edges:=0
		for bucket:Dictionary in checked.values():count_edges+=bucket.size()
		report[map_id]={"residents":walkers,"directional_segments":count_edges,"species":actors.keys(),"blocked_sweeps":contact_count}
		if map_id=="icefield":report[map_id].closest_to_snowman_m=snappedf(closest,.001)
		if contact_count:failures.append("%s: %d obstructed body/head sweeps"%[map_id,contact_count])
		print("SPA_STREET_CLEARANCE ",map_id," ",JSON.stringify(report[map_id]))
		city.queue_free();await process_frame;await process_frame
	for actor:CharacterBody3D in actors.values():actor.free()
	session.queue_free();await process_frame;await process_frame
	print("SPA_STREET_CLEARANCE_RESULT ",JSON.stringify({"maps":report,"failures":failures}));quit(0 if failures.is_empty() else 1)
