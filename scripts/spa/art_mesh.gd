extends "res://scripts/aegean/masonry.gd"
## One indexed surface per rigid part. A per-vertex material number selects the
## finish without creating a draw call for every board, rivet or leaf.
enum Finish { STONE, WOOD, GLAZE, METAL, LEAF, CLOTH, LIGHT, BARK }
var material_spans: Array[Vector2i] = [Vector2i.ZERO]
static var shared_finish: ShaderMaterial

func use(kind: int) -> void:
	if material_spans.back().y != kind:
		material_spans.append(Vector2i(positions.size(),kind))

func transform_since(start: int, basis: Basis, offset: Vector3) -> void:
	for i in range(start,positions.size()):
		positions[i] = basis*positions[i]+offset
		normals[i] = (basis*normals[i]).normalized()

func bevel(p: Vector3, size_: Vector3, radius: float, hex: String) -> void:
	var h := size_*.5
	var cut := minf(radius,minf(h.x,h.z)*.63)
	var bevel_y := minf(cut*.44,h.y*.27)
	var low_y := p.y-h.y
	var high_y := p.y+h.y
	var points := PackedVector2Array([
		Vector2(-h.x+cut,-h.z),Vector2(h.x-cut,-h.z),
		Vector2(h.x,-h.z+cut),Vector2(h.x,h.z-cut),
		Vector2(h.x-cut,h.z),Vector2(-h.x+cut,h.z),
		Vector2(-h.x,h.z-cut),Vector2(-h.x,-h.z+cut)])
	var cap := []
	for i in points.size():
		var a := points[i]
		var b := points[(i+1)%points.size()]
		var ai := a-a.normalized()*bevel_y
		var bi := b-b.normalized()*bevel_y
		var aa := Vector3(a.x+p.x,high_y-bevel_y,a.y+p.z)
		var bb := Vector3(b.x+p.x,high_y-bevel_y,b.y+p.z)
		var at := Vector3(ai.x+p.x,high_y,ai.y+p.z)
		var bt := Vector3(bi.x+p.x,high_y,bi.y+p.z)
		var normal := Vector3(b.y-a.y,0,a.x-b.x).normalized()
		face(Vector3(aa.x,low_y,aa.z),Vector3(bb.x,low_y,bb.z),bb,aa,normal,hex)
		face(aa,bb,bt,at,(normal+Vector3.UP).normalized(),hex)
		cap.append(at)
	polygon(cap,Vector3.UP,ink(hex))

func beam(a: Vector3,b: Vector3,width: float,depth: float,hex: String) -> void:
	var direction := b-a
	if direction.length_squared() < .00001:
		return
	var start := positions.size()
	box(Vector3.ZERO,Vector3(width,direction.length(),depth),hex)
	transform_since(start,Basis(Quaternion(Vector3.UP,direction.normalized())),(a+b)*.5)

func rod(a: Vector3,b: Vector3,r: float,hex: String,end_r: float=-1.,sides: int=10) -> void:
	var direction := b-a
	if direction.length_squared() < .00001:
		return
	var start := positions.size()
	var ratio := end_r/r if end_r >= 0. else 1.
	turned(Vector3.ZERO,Vector2.ONE*r,[Vector2(1,0),Vector2(ratio,direction.length()),Vector2(.001,direction.length())],hex,sides)
	transform_since(start,Basis(Quaternion(Vector3.UP,direction.normalized())),a)

func leaf(a: Vector3,tip: Vector3,width: float,droop: float,hex: String) -> void:
	var axis := tip-a
	var side := axis.cross(Vector3.UP).normalized()
	if side.length_squared()<.01:
		side=Vector3.RIGHT
	var mid := a+axis*.53+Vector3.UP*droop
	var n := axis.cross(side).normalized()
	if n.y < 0.: n = -n
	var tint := ink(hex)
	polygon([a,mid-side*width,tip],(n+side*.36).normalized(),tint)
	polygon([a,tip,mid+side*width],(n-side*.36).normalized(),tint)

func mesh_resource() -> ArrayMesh:
	if positions.is_empty():
		return null
	var layers := PackedVector2Array()
	layers.resize(positions.size())
	for j in material_spans.size():
		var span := material_spans[j]
		var end := material_spans[j+1].x if j+1 < material_spans.size() else positions.size()
		for i in range(span.x,end):
			layers[i] = Vector2(span.y,0)
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = positions
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_COLOR] = colors
	data[Mesh.ARRAY_TEX_UV2] = layers
	data[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	if shared_finish == null:
		shared_finish = ShaderMaterial.new()
		shared_finish.shader = preload("res://assets/shaders/spa/garden_finish.gdshader")
		shared_finish.set_shader_parameter("timber",preload("res://assets/terrain/coastal/quay_oak.png"))
		shared_finish.set_shader_parameter("stone",preload("res://assets/terrain/soft_moss_rock_v1.png"))
	result.surface_set_material(0,shared_finish)
	return result
