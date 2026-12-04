extends RefCounted
## Observe pauses in natural resident journeys without moving a person or changing a route.
const Passing = preload("res://scripts/spa/resident_passing.gd")
const Driver = preload("res://scripts/city/npc_driver.gd")

static func input_state(world: Node3D) -> Dictionary:
	return {"position":str(world.bunny.position),"intent":str(world.bunny.walking_intent),"velocity":str(world.bunny.velocity),"seated":world.bunny.seated,"talking_to":world.talking_npc}

static func resident_identity(actor: CharacterBody3D) -> Dictionary:
	return {"id":str(actor.name),"species":actor.rig_profile.species_id,"position":str(actor.position),"velocity":str(actor.velocity),"layer":actor.collision_layer,"seated":actor.seated}

static func driver_state(actor: CharacterBody3D, state_override: Dictionary) -> Dictionary:
	var row:=resident_identity(actor)
	for driver:Node in actor.get_children():
		if not driver is Driver:continue
		if state_override.has(str(actor.name)):driver.rng.state=str(state_override[str(actor.name)]).to_int()
		row["routine"]={"seed":str(driver.rng.seed),"state":str(driver.rng.state),"path":str(driver.path),"cursor":driver.path_index,"repaths":driver.repath_count,"wait":driver.wait,"speed":driver.speed}
		break
	return row

static func true_bodies_ahead(world: Node3D, actor: CharacterBody3D, motion: Vector3) -> Array:
	var hits: Array = []
	var space := world.get_world_3d().direct_space_state
	for part: Node in actor.get_children():
		if not part is CollisionShape3D or part.disabled:continue
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape=part.shape;query.transform=part.global_transform;query.motion=motion
		query.exclude=[actor.get_rid()];query.collision_mask=7;query.margin=.016
		var sweep := space.cast_motion(query)
		query.transform.origin+=motion*(minf(1.,sweep[0]+.02) if not sweep.is_empty() else 1.)
		query.motion=Vector3.ZERO
		for hit: Dictionary in space.intersect_shape(query,8):
			var body: CollisionObject3D=hit.collider as CollisionObject3D
			if not body:continue
			var shape: Object=body.shape_owner_get_owner(body.shape_find_owner(hit.shape))
			hits.append({"own_shape":str(part.name),"other":str(body.get_path()),"other_shape":str(shape.name) if shape is Node else "","layer":body.collision_layer})
	return hits

static func snapshot(world: Node3D, clock_: RefCounted, elapsed: float) -> Dictionary:
	var rows: Dictionary = {}
	for trip: Dictionary in clock_.guests:
		var actor: CharacterBody3D = trip.actor
		var passing: Dictionary = trip.get("passing",{})
		var path: PackedVector3Array = trip.track if passing.is_empty() else passing.points
		var cursor: int=trip.cursor if passing.is_empty() else passing.cursor
		var here:=actor.position
		var speed: float=trip.speed
		if not passing.is_empty() and passing.cursor==0:speed=5.7 if passing.get("retreat",false) else maxf(speed,3.7)
		var next_position:=here
		var remaining:=speed/Engine.physics_ticks_per_second
		for i in range(cursor,path.size()):
			var distance:=next_position.distance_to(path[i])
			next_position=next_position.move_toward(path[i],remaining)
			remaining-=distance
			if remaining<=.0001:break
		var bodies: Array=[world.bunny]
		if trip.phase in ["approach","return"] and here.distance_squared_to(world.bunny.position)<144.:
			for neighbour: Dictionary in clock_.guests:
				if neighbour.phase in ["approach","return"]:bodies.append(neighbour.actor)
		var blocked:=Passing.blocking_body(actor,here,next_position,bodies)
		var next_mark: Variant=str(path[cursor]) if cursor<path.size() else null
		var near: Dictionary={}
		for other: CharacterBody3D in world.npcs+[world.bunny]:
			if other!=actor and other.position.distance_squared_to(here)<25.:near[str(other.name)]=resident_identity(other)
		var space:=world.get_world_3d().direct_space_state
		var footing:Variant=Passing.floor_at(world,next_position,space)
		rows[str(actor.name)]={
			"phase":trip.phase, "origin":str(trip.origin), "actor":resident_identity(actor),
			"street_cursor":trip.cursor, "street_length":trip.track.size(),
			"passing_cursor":passing.get("cursor",-1), "passing_resume":passing.get("resume",-1),
			"passing_points":str(passing.get("points",PackedVector3Array())),
			"next_waypoint":next_mark, "next_physics_step":str(next_position),
			"next_floor_support":str(footing) if footing!=null else null,
			"next_passing_check":trip.get("next_passing_check",0.),
			"merge_peer":trip.get("merge_peer",""), "merge_wait":trip.get("merge_wait",0.),
			"blocked_by_actual_motion_rule":str(blocked.name) if blocked else null,
			"bodies_within_5m":near, "head_and_torso_colliders_ahead":true_bodies_ahead(world,actor,next_position-here),
			"facility_id":trip.id, "stay_remaining":trip.get("stay",0.), "visited":trip.visited.duplicate()
		}
	return {
		"simulated_seconds":elapsed, "resident_clock":clock_.elapsed, "world_seconds":world.session.state().time,
		"rng_seed":str(clock_.rng.seed), "rng_state":str(clock_.rng.state),
		"paused":world.paused, "preparing":world.preparing, "session_active":world.session.active,
		"player":input_state(world), "residents":rows
	}
