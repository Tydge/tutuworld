extends RefCounted
## Walks use the island's surveyed streets. The last leg follows the same trail and
## graded entrance as a player. Keep the route so the resident can retrace it home.
const Sites = preload("res://scripts/spa/sites.gd")
const Valley = preload("res://scripts/valley/valley_layout.gd")
const Ice = preload("res://scripts/icefield/icefield_layout.gd")

static func street(city: Node3D, origin: Vector3) -> PackedVector3Array:
	var map_id: String = city.map_id
	var shore := Sites.approach(map_id)
	var junction := shore
	var ice_lane := PackedVector3Array()
	if map_id == "valley":
		junction = Vector3(-34., 0., Valley.ascent_path_z(-34.))
	elif map_id == "icefield":
		ice_lane = icefield_shop_street()
		junction = ice_lane[0]
	var front := frontage(city,origin)
	var street_start: Vector3 = front[-1] if not front.is_empty() else origin
	var route: PackedVector3Array = city.navigation.path_between(street_start, junction)
	if map_id == "aegean" and route.is_empty():
		route = hill_streets(city,street_start)
		if route.is_empty():route = stair_link(city,street_start)
	elif map_id == "jade":
		route = around_garden(city,origin,junction,route)
	if route.is_empty() or not connected(city, street_start, route[0]):
		return PackedVector3Array()
	if map_id == "valley":
		for x in range(-38,-83,-4):
			var z := Valley.ascent_path_z(x)
			route.append(Vector3(x,Valley.walk_height(x,z),z))
	elif map_id == "icefield":
		if not connected(city,route[-1],junction):return PackedVector3Array()
		route.append_array(ice_lane)
	if not connected(city, route[-1], shore, map_id == "icefield"):
		return PackedVector3Array()
	front.insert(0, origin)
	front.append_array(route)
	route = front
	if route[-1].distance_to(shore) > .02:
		route.append(shore)
	route.append(Sites.center(map_id) + Sites.shore_direction(map_id)*Sites.PORCH_END)
	route.append(Sites.entrance(map_id))
	route.append(Sites.garden_entry(map_id))
	return route

## Walk down the centre of the shop street, then bend towards the lake. The
## snowman's outstretched arms at (-44,-13) extend into the old straight line.
static func icefield_shop_street() -> PackedVector3Array:
	var lane := PackedVector3Array()
	for p: Vector2 in [Vector2(-53.,-9.5),Vector2(-40.,-9.5),Vector2(-36.5,-10.55)]:
		lane.append(Vector3(p.x,Ice.walk_height(p.x,p.y)+.025,p.y))
	lane.append(Sites.approach("icefield"))
	return lane

static func connected(city: Node3D, a: Vector3, b: Vector3, surveyed_trail := false) -> bool:
	if a.distance_squared_to(b) < .12:
		return true
	# The ice lake frontage ends with a surveyed, straight twenty-metre path.
	# An off-grid shop counter cannot jump through a wall to join the street.
	if not surveyed_trail and (Vector2(a.x-b.x,a.z-b.z).length_squared() > 12.25 or absf(a.y-b.y)>1.25):
		return false
	var eye := Vector3.UP*.67
	var ray := PhysicsRayQueryParameters3D.create(a+eye,b+eye,5)
	return city.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

const FIELD_PATH := "res://scenes/aegean_spring_walk.res"
const STEPS := [Vector2i(1,0),Vector2i(1,1),Vector2i(0,1),Vector2i(-1,1),Vector2i(-1,0),Vector2i(-1,-1),Vector2i(0,-1),Vector2i(1,-1)]
static var street_field: Resource

## A short transfer between two surveyed stair grids can still clip the curve
## of a stone parapet. Reuse local residents' actual collision resources.
static func stair_passage(city:Node3D,a:Vector3,b:Vector3)->bool:
	if not connected(city,a,b):return false
	if not city.has_meta("spa_stair_shapes"):
		var by_species:={}
		var parts:=[]
		for actor:CharacterBody3D in city.npcs:
			var species:String=actor.rig_profile.species_id
			if by_species.has(species):continue
			by_species[species]=true
			for child in actor.get_children():
				if child is CollisionShape3D and not child.disabled:parts.append([child.shape,child.transform])
		city.set_meta("spa_stair_shapes",parts)
	var query:=PhysicsShapeQueryParameters3D.new()
	query.collision_mask=5
	query.margin=.035
	var space:=city.get_world_3d().direct_space_state
	for part:Array in city.get_meta("spa_stair_shapes"):
		query.shape=part[0]
		query.transform=Transform3D(Basis.IDENTITY,a)*part[1]
		query.motion=Vector3.ZERO
		if not space.intersect_shape(query,1).is_empty():return false
		query.motion=b-a
		if space.cast_motion(query)[0]<.999:return false
	return true

static func hill_streets(city: Node3D, origin: Vector3) -> PackedVector3Array:
	var route := PackedVector3Array()
	if not street_field:
		street_field = load(FIELD_PATH)
	if not street_field:return route
	var floor_y: PackedFloat32Array = street_field.get_meta("heights")
	var directions: PackedByteArray = street_field.get_meta("directions")
	var cols: int = street_field.get_meta("columns")
	var start: Vector2 = street_field.get_meta("origin")
	var step: float = street_field.get_meta("step")
	var cell := Vector2i(((Vector2(origin.x,origin.z)-start)/step).round())
	var rows := directions.size()/cols
	var best := -1
	var nearest := INF
	for ring in range(5):
		for z in range(-ring,ring+1):
			for x in range(-ring,ring+1):
				if maxi(absi(x),absi(z))!=ring:continue
				var c := cell+Vector2i(x,z)
				if c.x<0 or c.x>=cols or c.y<0 or c.y>=rows:continue
				var index := c.y*cols+c.x
				if not directions[index]:continue
				var point := Vector3(start.x+c.x*step,floor_y[index]+.025,start.y+c.y*step)
				var d := origin.distance_squared_to(point)
				if d<nearest and stair_passage(city,origin,point):
					best=index; nearest=d
		if best>=0:break
	if best<0:return route
	for i in directions.size():
		var c := Vector2i(best%cols,best/cols)
		route.append(Vector3(start.x+c.x*step,floor_y[best]+.025,start.y+c.y*step))
		var direction := int(directions[best])
		if direction == 9:break
		var delta: Vector2i = STEPS[direction-1]
		best += delta.x+delta.y*cols
	return route

static func around_garden(city: Node3D, origin: Vector3, junction: Vector3, route: PackedVector3Array) -> PackedVector3Array:
	# Older navigation grids include the bare ground beneath the new courtyard.
	# Only reroute a street that crosses it. Restore the island grid in the same
	# synchronous call so routine navigation and concurrent visitors see it intact.
	var area := Sites.bounds(city.map_id).grow(1.15)
	for p in route:
		if not area.has_point(Vector2(p.x,p.z)):continue
		var grid: AStarGrid2D = city.navigation.grid
		var lower := Vector2i(area.position.ceil())
		var upper := Vector2i(area.end.floor())
		var temporary: Array[Vector2i] = []
		for z in range(lower.y,upper.y+1):
			for x in range(lower.x,upper.x+1):
				var c := Vector2i(x,z)
				if grid.is_in_boundsv(c) and not grid.is_point_solid(c):
					temporary.append(c);grid.set_point_solid(c)
		var bypass: PackedVector3Array = city.navigation.path_between(origin,junction)
		for c in temporary:grid.set_point_solid(c,false)
		return bypass
	return route

static func frontage(city: Node3D, origin: Vector3) -> PackedVector3Array:
	var path := PackedVector3Array()
	if city.map_id not in ["city","icefield","aegean"]:return path
	if not "scenery" in city or not is_instance_valid(city.scenery):return path
	var room: Node3D
	for building in city.scenery.get_children():
		if not building is Node3D or not (str(building.name).begins_with("Shop_") or building.name=="Room_bakery"):continue
		var local: Vector3 = building.to_local(origin)
		if absf(local.x)<3.1 and local.z>=-3.1 and local.z<3.9 and absf(local.y)<.6:
			room=building
			break
	if not room:return path
	var signpost := room.get_node_or_null("Entrance") as Node3D
	var end := signpost.position if signpost else Vector3(0.,.17,room.floor_size.y*.5+2.4)
	var from := room.to_local(origin)
	var waypoints := [Vector3(0.,from.y,maxf(from.z,1.55)),Vector3(0.,from.y,end.z+(1.82 if city.map_id=="aegean" else .82))]
	var point := origin
	var floor_cast := PhysicsRayQueryParameters3D.new()
	floor_cast.collision_mask = 8
	var space := city.get_world_3d().direct_space_state
	for stop: Vector3 in waypoints:
		var target := room.to_global(stop)
		var distance := Vector2(point.x-target.x,point.z-target.z).length()
		var initial := point
		var n := maxi(1,ceili(distance/.5))
		for k in range(1,n+1):
			var next := initial.lerp(target,float(k)/n)
			next.y=point.y
			floor_cast.from=next+Vector3.UP*.60;floor_cast.to=next-Vector3.UP*.77
			var support:=space.intersect_ray(floor_cast)
			if support.is_empty() or support.normal.y<.67:return PackedVector3Array()
			next.y=support.position.y+.025
			if not connected(city,point,next):return PackedVector3Array()
			path.append(next)
			point=next
	return path

static func stair_link(city: Node3D, origin: Vector3) -> PackedVector3Array:
	if not street_field:return PackedVector3Array()
	var component: int=city.navigation.component_of.get(city.navigation.closest_free(origin),-1)
	for branch: PackedVector3Array in street_field.get_meta("lanes",[]):
		var join: Vector3=branch[0]
		if component<0 or city.navigation.component_of.get(city.navigation.closest_free(join),-2)!=component:continue
		var first:PackedVector3Array=city.navigation.path_between(origin,join)
		if first.is_empty() or not stair_passage(city,first[-1],join):continue
		var last:=hill_streets(city,branch[-1])
		if last.is_empty():continue
		first.append_array(branch)
		first.append_array(last)
		return first
	return PackedVector3Array()
