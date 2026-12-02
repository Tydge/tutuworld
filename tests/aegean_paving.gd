extends SceneTree
## Compare projected footprints, not just identical triangles. A narrow stair
## nosing can share depth with a larger stone even when their vertices differ.
const MASON = preload("res://assets/shaders/aegean/plaster.gdshader")
const CELL := 4.0
var planes: Dictionary = {}
var conflicts: Array[String] = []
var surfaces := 0
var checked := 0
var stair_joints := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var island := preload("res://scenes/aegean_map.scn").instantiate()
	root.add_child(island)
	for node: MeshInstance3D in island.find_children("*","MeshInstance3D",true,false):
		var mesh := node.mesh as ArrayMesh
		if not mesh: continue
		for surface in mesh.get_surface_count():
			var material := node.get_active_material(surface) as ShaderMaterial
			if material and material.shader == MASON:
				surfaces += 1
				check_mesh(node, mesh.surface_get_arrays(surface))
	print("AEGEAN_PAVING meshes=",surfaces," horizontal_faces=",checked," stair_joints=",stair_joints," failures=",conflicts.size())
	if not conflicts.is_empty(): push_error(conflicts[0])
	island.free()
	quit(0 if surfaces>500 and checked>6000 and stair_joints>380 and conflicts.is_empty() else 1)

func check_mesh(node: MeshInstance3D,arrays: Array) -> void:
	var points: PackedVector3Array = node.global_transform*arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	if node.name=="StoneTreads": check_stair_joints(points,indices)
	for i in range(0,indices.size(),3):
		var a := points[indices[i]]
		var b := points[indices[i+1]]
		var c := points[indices[i+2]]
		if maxf(absf(a.y-b.y),absf(a.y-c.y))>.0002: continue
		var p := Vector2(a.x,a.z)
		var q := Vector2(b.x,b.z)
		var r := Vector2(c.x,c.z)
		if (q-p).cross(r-p)<.002: continue # Godot front faces wind clockwise from above.
		var triangle := PackedVector2Array([p,q,r])
		var bounds := Rect2(p,Vector2.ZERO).expand(q).expand(r)
		var start := Vector2i((bounds.position/CELL).floor())
		var end := Vector2i((bounds.end/CELL).floor())
		var tint := colors[indices[i]]
		var height := roundi(a.y*2000.)
		var current := {"points":triangle, "bounds":bounds, "color":tint, "id":checked, "name":node.name}
		checked+=1
		var visited := {}
		for z in range(start.y,end.y+1):
			for x in range(start.x,end.x+1):
				var key := Vector3i(x,height,z)
				if not planes.has(key): planes[key]=[]
				for other: Dictionary in planes[key]:
					if tint==other.color or visited.has(other.id) or not bounds.intersects(other.bounds): continue
					visited[other.id]=true
					for cut: PackedVector2Array in Geometry2D.intersect_polygons(triangle,other.points):
						var twice_area := 0.0
						for j in range(1,cut.size()-1): twice_area+=(cut[j]-cut[0]).cross(cut[j+1]-cut[0])
						if absf(twice_area)>.002:
							conflicts.append("%s overlaps %s at %s"%[node.name,other.name,a])
				planes[key].append(current)

func check_stair_joints(points: PackedVector3Array,indices: PackedInt32Array) -> void:
	# Each nosing is 11 cm deep. Its top and underside share a plan footprint.
	var stones := {}
	for i in range(0,indices.size(),3):
		var a:=points[indices[i]]
		var b:=points[indices[i+1]]
		var c:=points[indices[i+2]]
		if maxf(absf(a.y-b.y),absf(a.y-c.y))>.0002: continue
		var lo:=a.min(b).min(c)
		var hi:=a.max(b).max(c)
		if absf(hi.x-lo.x-.11)>.0002 or hi.z-lo.z<2.49: continue
		var station:=Vector2i(roundi(lo.x*1000.),roundi((lo.z+hi.z)*500.))
		var heights:Vector2=stones.get(station,Vector2(INF,-INF))
		stones[station]=Vector2(minf(heights.x,lo.y),maxf(heights.y,hi.y))
	for station:Vector2i in stones:
		var next:=station+Vector2i(720,0)
		if not stones.has(next): continue
		stair_joints+=1
		var a:Vector2=stones[station]
		var b:Vector2=stones[next]
		if maxf(b.x-a.y,a.x-b.y)>.001:
			conflicts.append("Light visible between adjacent risers at "+str(Vector2(station)*.001))
