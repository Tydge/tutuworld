extends RefCounted
## Bake the bank beneath the walkable slabs and ramps. One terrain cell on the town
## side is about one metre across. Its corners also need clearance at stair edges.
const INNER := 1.55
const OUTER := 2.4
const BUCKET := 4.0
var surfaces: Dictionary = {}

func collect(world: Node3D) -> void:
	for collider: CollisionShape3D in world.find_children("*","CollisionShape3D",true,false):
		var body := collider.get_parent() as StaticBody3D
		if not body or body.collision_layer != 8: continue
		var xf := collider.global_transform
		if collider.shape is BoxShape3D:
			var half: Vector3 = collider.shape.size*.5
			var a := xf*Vector3(-half.x,half.y,-half.z)
			var b := xf*Vector3(half.x,half.y,-half.z)
			var c := xf*Vector3(half.x,half.y,half.z)
			var d := xf*Vector3(-half.x,half.y,half.z)
			add_floor(a,b,c)
			add_floor(a,c,d)
		elif collider.shape is ConcavePolygonShape3D:
			var faces: PackedVector3Array = xf*collider.shape.get_faces()
			for i in range(0,faces.size(),3):
				add_floor(faces[i],faces[i+1],faces[i+2])

func add_floor(a: Vector3,b: Vector3,c: Vector3) -> void:
	var normal := (b-a).cross(c-a)
	if absf(normal.y)<.001: return
	var p := Vector2(a.x,a.z)
	var q := Vector2(b.x,b.z)
	var r := Vector2(c.x,c.z)
	var face_rect := Rect2(p,Vector2.ZERO).expand(q).expand(r)
	var footprint := face_rect.grow(OUTER)
	var floor_ := {"p":p, "q":q, "r":r, "h":a.y, "slope":Vector2(-normal.x,-normal.z)/normal.y, "bounds":footprint, "face_rect":face_rect, "sign":signf((q-p).cross(r-p))}
	var start := Vector2i((footprint.position/BUCKET).floor())
	var end := Vector2i((footprint.end/BUCKET).floor())
	for z in range(start.y,end.y+1):
		for x in range(start.x,end.x+1):
			var key := Vector2i(x,z)
			if not surfaces.has(key): surfaces[key]=[]
			surfaces[key].append(floor_)

func grade(at: Vector3) -> Vector3:
	var point := Vector2(at.x,at.z)
	var key := Vector2i((point/BUCKET).floor())
	if not surfaces.has(key): return at
	var original := at.y
	for floor_: Dictionary in surfaces[key]:
		if not floor_.bounds.has_point(point): continue
		var ceiling: float = floor_.h+floor_.slope.dot(point-floor_.p)-.14
		if at.y<=ceiling: continue
		var distance := 0.0
		if not Geometry2D.point_is_inside_triangle(point,floor_.p,floor_.q,floor_.r):
			var pq := Geometry2D.get_closest_point_to_segment(point,floor_.p,floor_.q)
			var qr := Geometry2D.get_closest_point_to_segment(point,floor_.q,floor_.r)
			var rp := Geometry2D.get_closest_point_to_segment(point,floor_.r,floor_.p)
			distance=sqrt(minf(point.distance_squared_to(pq),minf(point.distance_squared_to(qr),point.distance_squared_to(rp))))
		# Preserve the bank beside the actual footprint, especially between two
		# houses that sit several metres apart vertically.
		if distance>0.0:
			ceiling=maxf(ceiling,original-lerpf(1.4,.15,smoothstep(0.,INNER,distance)))
		at.y=minf(at.y,lerpf(ceiling,original,smoothstep(INNER,OUTER,distance)))
	if preload("res://scripts/aegean/layout.gd").in_door_approach(at):
		at.y=maxf(at.y,original-.06)
	return at

## At walls on different levels an approach can pass right beside a lower
## courtyard. Split only the conflicting bank triangles at the real floor
## boundary so both the upper approach and the lower tiles can stay intact.
func emit_triangle(mesh: RefCounted,a: Vector3,b: Vector3,c: Vector3,color: Color) -> void:
	var ap:=Vector2(a.x,a.z)
	var bp:=Vector2(b.x,b.z)
	var cp:=Vector2(c.x,c.z)
	var bounds:=Rect2(ap,Vector2.ZERO).expand(bp).expand(cp)
	var key:=Vector2i((bounds.get_center()/BUCKET).floor())
	var patches: Array[PackedVector3Array]=[PackedVector3Array([a,b,c])]
	for floor_: Dictionary in surfaces.get(key,[]):
		if not floor_.face_rect.intersects(bounds):continue
		var output: Array[PackedVector3Array]=[]
		for patch in patches:
			cut_patch(patch,floor_,output)
		patches=output
	for patch in patches:
		for i in range(1,patch.size()-1):
			var normal:Vector3=(patch[i+1]-patch[0]).cross(patch[i]-patch[0])
			if normal.length_squared()>1e-12:
				mesh.polygon([patch[0],patch[i],patch[i+1]],normal.normalized(),color)

func cut_patch(patch: PackedVector3Array,floor_: Dictionary,out: Array[PackedVector3Array]) -> void:
	var raised:=false
	for vertex in patch:
		if vertex.y>floor_.h+floor_.slope.dot(Vector2(vertex.x,vertex.z)-floor_.p)-.065:
			raised=true
			break
	if not raised:
		out.append(patch)
		return
	var edges: Array[Vector2]=[floor_.p,floor_.q,floor_.r]
	var inside:=patch
	var outside: Array[PackedVector3Array]=[]
	for i in 3:
		var origin:=edges[i]
		var axis:=edges[(i+1)%3]-origin
		var inner:=PackedVector3Array()
		var outer:=PackedVector3Array()
		var v:=inside[-1]
		var side:float=floor_.sign*axis.cross(Vector2(v.x,v.z)-origin)
		for w in inside:
			var next:float=floor_.sign*axis.cross(Vector2(w.x,w.z)-origin)
			if (side<0.)!=(next<0.):
				var crosspoint:=v.lerp(w,side/(side-next))
				inner.append(crosspoint)
				outer.append(crosspoint)
			if next<0.:outer.append(w)
			else:inner.append(w)
			v=w;side=next
		if inner.size()<3:
			out.append(patch)
			return
		if outer.size()>=3:outside.append(outer)
		inside=inner
	outside.append(inside)
	for part in outside:
		for i in part.size():
			var p:=Vector2(part[i].x,part[i].z)
			var on_floor:=true
			for j in 3:
				if floor_.sign*(edges[(j+1)%3]-edges[j]).cross(p-edges[j])<-.000025:
					on_floor=false
					break
			if on_floor:
				var v:=part[i]
				v.y=minf(v.y,floor_.h+floor_.slope.dot(p-floor_.p)-.065)
				part[i]=v
		out.append(part)
