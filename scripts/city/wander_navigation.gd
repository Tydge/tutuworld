extends Node
## Shared clearance grid and connected walking destinations across the whole island.
signal survey_frame
var grid:=AStarGrid2D.new()
var ready_for_paths:=false
var query:=PhysicsShapeQueryParameters3D.new()
var floor_query:=PhysicsRayQueryParameters3D.new()
var map_bounds:=Rect2i(-52,-46,105,93)
var component_of: Dictionary={}
var destinations: Dictionary={}
var sampling_ready:=false
var sampling_revision:=0
var floor_heights: Dictionary={}
var flat_survey_cells: Dictionary={}
var stair_reservations: Array=[]
var server_host := false
var departing:=false
const SURVEYS := {
	"city": "res://scenes/coastal/walk_grid.res",
	"valley": "res://scenes/valley_walk_grid.res",
	"icefield": "res://scenes/winter/walk_grid.res",
}
const SERVER_SLICE_USEC := 2000
const PLAYER_SLICE_USEC := 4000
const GROUND_MARGIN:=.45
const SUPPORT_OFFSETS=[Vector2.ZERO,Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN,Vector2(.7071,.7071),Vector2(.7071,-.7071),Vector2(-.7071,.7071),Vector2(-.7071,-.7071)]
func _enter_tree() -> void:
	departing=false
	get_tree().physics_frame.connect(survey_frame.emit)

func _ready() -> void:
	server_host = get_parent().has_method("chatting_with")
	if get_parent().has_method("navigation_bounds"): map_bounds=get_parent().navigation_bounds()
	grid.region=map_bounds;grid.cell_size=Vector2.ONE
	grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic=AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic=AStarGrid2D.HEURISTIC_OCTILE;grid.update()
	var footprint:=CylinderShape3D.new();footprint.radius=.94;footprint.height=2.40
	query.shape=footprint;query.collision_mask=5;query.collide_with_areas=false
	floor_query.collision_mask=8
	if not has_meta("survey_only"):build.call_deferred()
func blocked(space: PhysicsDirectSpaceState3D,x: int,z: int) -> bool:
	if not get_parent().can_navigate(Vector3(x,0,z)): return true
	for area: Rect2 in stair_reservations:
		if area.has_point(Vector2(x,z)):return true
	# The outdoor grid samples ground near its own height. Upper storeys must
	# never replace a street cell with the roof / highest floor above it.
	var map_id: String=get_parent().get("map_id")
	var top:=90. if map_id in ["valley","jade"] else 18.
	var site=preload("res://scripts/building/site.gd")
	if map_id=="aegean":top=preload("res://scripts/aegean/layout.gd").foot(x,z)+.85
	elif map_id=="jade":top=preload("res://scripts/jade/layout.gd").foot(x,z)+.79
	elif map_id=="icefield" and site.within(Vector2(x,z),map_id):
		top=preload("res://scripts/building/parcels.gd").base_height(map_id)+.75
	elif map_id=="city" and site.contains(Vector3(x,0,z)):
		top=.75
		var span: Rect2=preload("res://scripts/building/site.gd").CONNECTOR
		if span.has_point(Vector2(x,z)):top=maxf(top,preload("res://scripts/building/garden_bridge.gd").height_at(x,span)+.4)
	floor_query.from=Vector3(x,top,z);floor_query.to=Vector3(x,-1.5,z)
	var floor_hit:=space.intersect_ray(floor_query)
	if floor_hit.is_empty():
		floor_heights.erase(Vector2i(x,z));return true
	var height_: float=floor_hit.position.y
	# A legal center is insufficient at a bridge or cliff edge. Keep the feet supported.
	if not supported(Vector3(x,height_,z),space):return true
	floor_heights[Vector2i(x,z)]=height_
	query.transform=Transform3D(Basis.IDENTITY,Vector3(x,height_+1.39,z))
	return not space.intersect_shape(query,1).is_empty()
func supported(point: Vector3,space: PhysicsDirectSpaceState3D,margin: float=GROUND_MARGIN) -> bool:
	# At zero clearance all nine offsets collapse to the same point.
	for sample: Vector2 in ([Vector2.ZERO] if is_zero_approx(margin) else SUPPORT_OFFSETS):
		var offset:=Vector3(sample.x*margin,0,sample.y*margin)
		if not get_parent().can_navigate(point+offset):return false
		floor_query.from=point+offset+Vector3.UP*.4;floor_query.to=point+offset-Vector3.UP*.45
		var hit:=space.intersect_ray(floor_query)
		if hit.is_empty() or hit.normal.y<.7:return false
	return true
func surveyed_flat_floor(cell: Vector2i) -> float:
	if flat_survey_cells.has(cell):return flat_survey_cells[cell]
	var h: float=floor_heights.get(cell,INF)
	var p:=Vector2(cell)
	# Runtime plots stay on the full footprint check. The flat shortcut is
	# limited to nine adjacent cells with matching, pre-surveyed floors.
	var map_id: String = get_parent().map_id
	if map_id=="jade":
		var jade:=preload("res://scripts/jade/layout.gd")
		if absf(p.y-jade.river_z(p.x))<20. or absf(p.x)>jade.LIMIT.x-7. or absf(p.y)>jade.LIMIT.y-7. or Rect2(65,79,101,63).has_point(p):h=INF
		if is_finite(h):
			for pond: Vector2 in jade.PONDS:
				if absf(p.x-pond.x)<8. and absf(p.y-pond.y)<7.:h=INF;break
	elif preload("res://scripts/building/site.gd").within(p,map_id):
		h=INF
	if is_finite(h):
		for dz in range(-1,2):
			for dx in range(-1,2):
				var adjacent:=cell+Vector2i(dx,dz)
				if not component_of.has(adjacent) or absf(float(floor_heights.get(adjacent,INF))-h)>.07:
					h=INF;break
			if not is_finite(h):break
	flat_survey_cells[cell]=h
	return h
func can_step(from: Vector3,to: Vector3,use_flat_survey:=false) -> bool:
	var space: PhysicsDirectSpaceState3D=get_parent().get_world_3d().direct_space_state
	var next:=Vector3(to.x,from.y,to.z)
	if use_flat_survey and sampling_ready:
		var height_:=surveyed_flat_floor(Vector2i(roundi(next.x),roundi(next.z)))
		if absf(height_-from.y)<.20:
			floor_query.from=next+Vector3.UP*.4;floor_query.to=next-Vector3.UP*.45
			var support:=space.intersect_ray(floor_query)
			if not support.is_empty() and support.normal.y>.99 and absf(support.position.y-height_)<.09:return true
	if supported(next,space):return true
	# A previously displaced actor can walk back toward supported ground, without teleporting.
	if supported(from,space) or not supported(next,space,0.):return false
	var cell:=closest_free(from)
	if cell.x==999:return false
	var safe:=Vector2(cell.x,cell.y)
	return Vector2(to.x,to.z).distance_squared_to(safe)<Vector2(from.x,from.z).distance_squared_to(safe)
func stop_for_departure() -> void:
	if departing:return
	departing=true
	# Wake suspended searches while they still own a live map and can unwind.
	survey_frame.emit()

func _exit_tree() -> void:
	stop_for_departure()
	get_tree().physics_frame.disconnect(survey_frame.emit)

func next_navigation_frame() -> bool:
	if departing or not is_inside_tree():return false
	await survey_frame
	return not departing and is_inside_tree() and not is_queued_for_deletion()

func build() -> void:
	if not await next_navigation_frame():return
	reserve_stairs()
	var space: PhysicsDirectSpaceState3D=get_parent().get_world_3d().direct_space_state
	var host:=get_parent()
	var survey:Resource
	if SURVEYS.has(host.map_id) and not host.has_meta("survey_static_ground"):
		var survey_path: String=SURVEYS[host.map_id]
		if ResourceLoader.exists(survey_path):survey=load(survey_path)
	if host.map_id in ["jade","aegean"] or (survey and survey.get_meta("navigation_bounds",Rect2i())==map_bounds):
		var source:Object=host.scenery if host.map_id in ["jade","aegean"] else survey
		if await restore_baked(space,source) or departing or not is_inside_tree():return
	var count_:=0
	var slice_limit:=SERVER_SLICE_USEC if server_host else PLAYER_SLICE_USEC
	var slice := Time.get_ticks_usec()
	for z in range(map_bounds.position.y,map_bounds.end.y):
		for x in range(map_bounds.position.x,map_bounds.end.x):
			grid.set_point_solid(Vector2i(x,z),blocked(space,x,z));count_+=1
			# A single icefield cell can require ten terrain/collision probes.
			# Bound elapsed time on the client as well as on the shared server.
			if count_%8==0 and Time.get_ticks_usec()-slice>=slice_limit:
				if not await next_navigation_frame():return
				slice = Time.get_ticks_usec()
	await rebuild_destinations()
	if departing or not is_inside_tree():return
	ready_for_paths=true
	print("WANDER_GRID_READY cells=",count_," components=",destinations.size())
func restore_baked(space: PhysicsDirectSpaceState3D, source:Object) -> bool:
	var heights:PackedFloat32Array=source.get_meta("navigation_heights",PackedFloat32Array())
	var regions:PackedInt32Array=source.get_meta("navigation_components",PackedInt32Array())
	if heights.size()!=map_bounds.get_area() or regions.size()!=heights.size():return false
	var host:=get_parent()
	var land=preload("res://scripts/building/parcels.gd")
	var state:Dictionary=host.session.state()
	var layout:Dictionary=land.layout_for(state,host.map_id)
	var sites:Dictionary=state.get("building_sites",{}).merged(host.get_meta("pending_construction_sites",{}))
	var changed:Array[Rect2i]=[]
	for id in land.ids_for(host.map_id):
		if sites.has(id) or layout.get("elements",[]).any(func(row):return land.contains_row(id,row,layout)):
			changed.append(Rect2i(land.bounds(id).grow(2.)).intersection(map_bounds))
	# Early coastal saves could place pieces on the commons, outside today's parcels.
	if host.map_id=="city":
		var legacy_bounds := Rect2()
		var have_legacy := false
		for row in layout.get("elements",[]):
			if land.IDS.any(func(id):return land.contains_row(id,row,layout)):continue
			var bounds:Rect2=land.row_bounds(row,layout)
			if not bounds.position.is_finite():continue
			legacy_bounds=legacy_bounds.merge(bounds) if have_legacy else bounds
			have_legacy=true
		if have_legacy:changed.append(Rect2i(legacy_bounds.grow(2.)).intersection(map_bounds))
	var i:=0
	var slice:=Time.get_ticks_usec()
	var slice_limit:=SERVER_SLICE_USEC if server_host else PLAYER_SLICE_USEC
	for z in range(map_bounds.position.y,map_bounds.end.y):
		for x in range(map_bounds.position.x,map_bounds.end.x):
			var cell:=Vector2i(x,z)
			var component:=regions[i]
			grid.set_point_solid(cell,component<0)
			if component>=0:
				floor_heights[cell]=heights[i]
				component_of[cell]=component
				if not destinations.has(component):destinations[component]=[[],[],[],[],[],[],[],[],[]]
				destinations[component][zone(Vector3(x,0,z))].append(cell)
			i+=1
		if Time.get_ticks_usec()-slice>slice_limit:
			if not await next_navigation_frame():return false
			slice=Time.get_ticks_usec()
	# Only occupied plots differ from the shipped island. Probe their actual
	# floors, walls and construction fences before connecting destinations.
	var connectivity_changed:=false
	for rect in changed:
		for z in range(rect.position.y,rect.end.y+1):
			for x in range(rect.position.x,rect.end.x+1):
				var cell:=Vector2i(x,z)
				if grid.is_in_boundsv(cell):
					var solid:=blocked(space,x,z)
					if solid!=grid.is_point_solid(cell):connectivity_changed=true
					grid.set_point_solid(cell,solid)
					if solid:floor_heights.erase(cell)
				if Time.get_ticks_usec()-slice>=slice_limit:
					if not await next_navigation_frame():return false
					slice=Time.get_ticks_usec()
	if connectivity_changed:
		component_of.clear()
		destinations.clear()
		await rebuild_destinations()
	if departing or not is_inside_tree():return false
	sampling_ready=true
	ready_for_paths=true
	print("WANDER_GRID_READY baked cells=",i," components=",destinations.size())
	return true
static func zone(point: Vector3) -> int:
	var column:=0 if point.x< -18 else (2 if point.x>18 else 1)
	var row:=0 if point.z< -14 else (2 if point.z>14 else 1)
	return row*3+column
func rebuild_destinations() -> void:
	sampling_revision+=1;var generation:=sampling_revision;sampling_ready=false
	var components: Dictionary={};var buckets: Dictionary={};var component:=0;var visited:=0
	for z in range(map_bounds.position.y,map_bounds.end.y):
		for x in range(map_bounds.position.x,map_bounds.end.x):
			var start:=Vector2i(x,z)
			if grid.is_point_solid(start) or components.has(start): continue
			var queue: Array[Vector2i]=[start];components[start]=component
			var areas: Array=[]
			for i in range(9): areas.append([])
			var cursor:=0
			while cursor<queue.size():
				var cell:=queue[cursor];cursor+=1
				areas[zone(Vector3(cell.x,0,cell.y))].append(cell)
				for offset in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
					var next: Vector2i=cell+offset
					if not grid.is_in_boundsv(next) or grid.is_point_solid(next) or components.has(next): continue
					components[next]=component;queue.append(next)
				visited+=1
				if visited%1200==0:
					if not await next_navigation_frame():return
					if generation!=sampling_revision: return
			buckets[component]=areas;component+=1
	if generation!=sampling_revision: return
	component_of=components;destinations=buckets;sampling_ready=true
func closest_free(p: Vector3) -> Vector2i:
	var origin:=Vector2i(roundi(p.x),roundi(p.z));var result:=Vector2i(999,999);var closest:=1e9
	for ring in range(6):
		for z in range(-ring,ring+1):
			for x in range(-ring,ring+1):
				if ring>0 and absi(x)!=ring and absi(z)!=ring: continue
				var q:=origin+Vector2i(x,z)
				if not grid.is_in_boundsv(q) or grid.is_point_solid(q): continue
				var d:=Vector2(q.x-p.x,q.y-p.z).length_squared()
				if d<closest: result=q;closest=d
		if result.x!=999: break
	return result
func random_destination(from: Vector3,rng: RandomNumberGenerator,recent: Array[int]) -> Dictionary:
	if not sampling_ready: return {}
	var cell:=closest_free(from)
	if not component_of.has(cell): return {}
	var areas: Array=destinations[component_of[cell]]
	var preferred: Array[int]=[];var fallback: Array[int]=[]
	for i in range(9):
		if areas[i].is_empty(): continue
		fallback.append(i)
		if i!=zone(from) and not recent.has(i): preferred.append(i)
	var choices: Array[int]=preferred if not preferred.is_empty() else fallback
	if choices.is_empty(): return {}
	var selected: int=choices[rng.randi_range(0,choices.size()-1)]
	var destination: Vector2i=areas[selected][rng.randi_range(0,areas[selected].size()-1)]
	return {"position":Vector3(destination.x,floor_heights.get(destination,0.0),destination.y),"zone":selected}
func path_between(from: Vector3,to: Vector3) -> PackedVector3Array:
	var path:=PackedVector3Array()
	if not ready_for_paths: return path
	var a:=closest_free(from);var b:=closest_free(to)
	if a.x==999 or b.x==999: return path
	if sampling_ready and component_of.get(a,-1)!=component_of.get(b,-2): return path
	for id in grid.get_id_path(a,b): path.append(Vector3(id.x,floor_heights.get(id,0.0),id.y))
	return path
func refresh_region(bounds: AABB) -> void:
	flat_survey_cells.clear()
	if not ready_for_paths: return
	if not await next_navigation_frame():return
	if not await next_navigation_frame():return
	reserve_stairs()
	var space: PhysicsDirectSpaceState3D=get_parent().get_world_3d().direct_space_state
	var slice:=Time.get_ticks_usec()
	for z in range(floori(bounds.position.z)-1,ceili(bounds.end.z)+2):
		for x in range(floori(bounds.position.x)-1,ceili(bounds.end.x)+2):
			var cell:=Vector2i(x,z)
			if grid.is_in_boundsv(cell):grid.set_point_solid(cell,blocked(space,x,z))
			if Time.get_ticks_usec()-slice>=3000:
				if not await next_navigation_frame():return
				slice=Time.get_ticks_usec()
	await rebuild_destinations()

func reserve_stairs() -> void:
	stair_reservations.clear()
	var editor: Variant=get_parent().get("build_mode")
	var layout: Dictionary={}
	if is_instance_valid(editor):layout=editor.layout
	elif get_parent().has_method("online_players"):layout=preload("res://scripts/building/parcels.gd").layout_for(get_parent().session.state(),get_parent().map_id)
	for row in layout.get("elements",[]):
		if row.type=="stairs" and int(row.get("storey",0))==0:
			for area in preload("res://scripts/building/stairs.gd").parts(row):stair_reservations.append(area.grow(.45))
