extends SceneTree
## Bake a compact walking field for neighbourhoods separated by narrow public
## stairs. Every stored step has real floor and body clearance in the shipped map.
const Session=preload("res://scripts/services/session.gd")
const Maps=preload("res://scripts/services/map_routes.gd")
const Sites=preload("res://scripts/spa/sites.gd")
const Land=preload("res://scripts/building/parcels.gd")
const Aegean=preload("res://scripts/aegean/layout.gd")
const Routes=preload("res://scripts/spa/resident_routes.gd")
const OUTPUT := "res://scenes/aegean_spring_walk.res"
const DIRS:=[Vector2i(1,0),Vector2i(1,1),Vector2i(0,1),Vector2i(-1,1),Vector2i(-1,0),Vector2i(-1,-1),Vector2i(0,-1),Vector2i(1,-1)]
var cast:=PhysicsRayQueryParameters3D.new()
var clearance:=PhysicsShapeQueryParameters3D.new()
const Factory=preload("res://scripts/characters/animal_factory.gd")
var shapes:Array[CollisionShape3D]=[]
var walkers:Array[CharacterBody3D]=[]

func _initialize() -> void:run.call_deferred()

func run() -> void:
	var session:=Session.new();session.name="Session";root.add_child(session)
	session.create_character("测绘","bunny","")
	session.state().map_id="aegean"
	change_scene_to_file(Maps.scene("aegean"));await scene_changed
	var city:=current_scene
	while city.preparing or not is_instance_valid(city.navigation) or not city.navigation.ready_for_paths:await physics_frame
	for species:String in Factory.SCENES:
		var actor:=Factory.create(species)
		walkers.append(actor)
		for child in actor.get_children():
			if child is CollisionShape3D and not child.disabled:shapes.append(child)
	clearance.collision_mask=5
	clearance.margin=.035
	var coarse:=survey(city,.65)
	var fine:=survey(city,.40)
	var lanes:=link_stairs(city,coarse,fine)
	coarse.set_meta("lanes",lanes)
	var error:=ResourceSaver.save(coarse,OUTPUT,ResourceSaver.FLAG_COMPRESS)
	print("SPA_STREET_FIELD shared_lanes=",lanes.size()," result=",error)
	for actor in walkers:actor.free()
	current_scene.queue_free();session.queue_free()
	await process_frame;await process_frame
	quit(0 if error==OK else 1)

func free_passage(space:PhysicsDirectSpaceState3D,at:Vector3,motion:=Vector3.ZERO)->bool:
	for solid in shapes:
		clearance.shape=solid.shape
		clearance.transform=Transform3D(Basis.IDENTITY,at)*solid.transform
		clearance.motion=motion
		if motion==Vector3.ZERO:
			if not space.intersect_shape(clearance,1).is_empty():return false
		elif space.cast_motion(clearance)[0]<.999:return false
	return true

func survey(city: Node3D, spacing:float) -> Resource:
	var rect:=Rect2(-117.,-130.,225.,241.)
	var cols:=ceili(rect.size.x/spacing)
	var rows:=ceili(rect.size.y/spacing)
	var floor_y:=PackedFloat32Array()
	floor_y.resize(cols*rows);floor_y.fill(INF)
	cast.collision_mask=8
	var reserved:Array[Rect2]=[]
	for id in Land.ids_for("aegean"):reserved.append(Land.bounds(id).grow(.85))
	var space:PhysicsDirectSpaceState3D=city.get_world_3d().direct_space_state
	var gate:=Sites.approach("aegean")
	for z in rows:
		for x in cols:
			var flat:=rect.position+Vector2(x,z)*spacing
			if not Aegean.can_walk(Vector3(flat.x,0,flat.y)) or reserved.any(func(r:Rect2):return r.has_point(flat)):continue
			if flat.y<gate.z+.30 and absf(flat.x-gate.x)>1.:continue
			var expected:=Aegean.foot(flat.x,flat.y)
			var point:=Vector3(flat.x,expected,flat.y)
			cast.from=point+Vector3.UP*1.60;cast.to=point-Vector3.UP*1.35
			var hit:=space.intersect_ray(cast)
			if hit.is_empty() or hit.normal.y<.69:continue
			point.y=hit.position.y+.025
			if free_passage(space,point):floor_y[z*cols+x]=hit.position.y
	var start:=Vector2i(((Vector2(gate.x,gate.z)-rect.position)/spacing).round())
	var directions:=PackedByteArray();directions.resize(cols*rows)
	var index:=start.y*cols+start.x
	assert(is_finite(floor_y[index]),"Entrance survey cell has no foot support.")
	directions[index]=9
	var queue:=PackedInt32Array([index]);var cursor:=0
	while cursor<queue.size():
		var at:=queue[cursor];cursor+=1
		var cell:=Vector2i(at%cols,at/cols)
		var from:=Vector3(rect.position.x+cell.x*spacing,floor_y[at]+.025,rect.position.y+cell.y*spacing)
		for k in DIRS.size():
			var step:Vector2i=DIRS[k];var next:=cell+step
			if next.x<0 or next.x>=cols or next.y<0 or next.y>=rows:continue
			var target:=next.y*cols+next.x
			var stride:=spacing*(1. if k%2==0 else sqrt(2.))
			if directions[target]!=0 or absf(floor_y[at]-floor_y[target])>stride*.80+.04:continue
			if k%2==1 and (not is_finite(floor_y[at+step.x]) or not is_finite(floor_y[at+step.y*cols])):continue
			var movement:=Vector3(step.x*spacing,floor_y[target]-floor_y[at],step.y*spacing)
			if not free_passage(space,from,movement):continue
			directions[target]=1+posmod(k+4,8)
			queue.append(target)
	for i in floor_y.size():
		if not directions[i]:floor_y[i]=0.
	var data:=Resource.new()
	data.set_meta("step",spacing);data.set_meta("origin",rect.position);data.set_meta("columns",cols)
	data.set_meta("heights",floor_y);data.set_meta("directions",directions)
	print("SPA_STREET_FIELD pitch=",spacing," connected=",queue.size())
	return data

func link_stairs(city:Node3D, coarse:Resource, fine:Resource) -> Array[PackedVector3Array]:
	# The two pitches sample different sides of curved stair jambs. Add only
	# short connecting lanes for isolated old-grid neighbourhoods; every walk
	# then rejoins the common, compact downhill field.
	var extras: Array[PackedVector3Array]=[]
	var seen:={}
	var heights:PackedFloat32Array=fine.get_meta("heights")
	var directions:PackedByteArray=fine.get_meta("directions")
	var cols:int=fine.get_meta("columns");var step:float=fine.get_meta("step");var origin:Vector2=fine.get_meta("origin")
	Routes.street_field=coarse
	for i in directions.size():
		if not directions[i]:continue
		var p:=Vector3(origin.x+(i%cols)*step,heights[i]+.025,origin.y+(i/cols)*step)
		var cell:=Vector2i(roundi(p.x),roundi(p.z))
		var group:int=city.navigation.component_of.get(cell,-1)
		if group<0 or seen.has(group):continue
		var nearest:=Vector3(cell.x,city.navigation.floor_heights[cell],cell.y)
		if not Routes.stair_passage(city,nearest,p):continue
		if not Routes.hill_streets(city,nearest).is_empty():
			extras.append(PackedVector3Array([nearest]))
			seen[group]=true
			continue
		var segment:=PackedVector3Array([nearest])
		var index:=i
		for guard in directions.size():
			var here:=Vector3(origin.x+(index%cols)*step,heights[index]+.025,origin.y+(index/cols)*step)
			segment.append(here)
			if guard%5==4 and not Routes.hill_streets(city,here).is_empty():break
			var direction:=int(directions[index])
			if direction==9:break
			var offset:Vector2i=DIRS[direction-1]
			index+=offset.x+offset.y*cols
		if segment.size()>1:
			extras.append(segment);seen[group]=true
	return extras
