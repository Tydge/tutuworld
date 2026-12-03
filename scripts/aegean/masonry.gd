extends RefCounted
## Indexed vertex-colour geometry. Static sections share one material and draw in a single pass.
var positions:=PackedVector3Array()
var normals:=PackedVector3Array()
var colors:=PackedColorArray()
var indices:=PackedInt32Array()
var flowering_stems: Array[Transform3D] = []
static var finish: ShaderMaterial
static var inks: Dictionary={}
## Only the caldera stair and the chapel receive a custom evening wash. The
## other masonry draws can all use the same unlit plaster material.
static func landmark_material(node:MeshInstance3D, lights:int) -> ShaderMaterial:
	var material:=node.get_active_material(0).duplicate() as ShaderMaterial
	material.set_shader_parameter("landmark_lights",lights)
	node.material_override=material
	return material
static func ink(hex: String) -> Color:
	if not inks.has(hex):inks[hex]=Color(hex).srgb_to_linear()
	return inks[hex]
func polygon(points: Array,normal: Vector3,col: Color) -> void:
	var start:=positions.size()
	for p:Vector3 in points:positions.append(p);normals.append(normal);colors.append(col)
	var flip:=((points[1]-points[0]) as Vector3).cross(points[2]-points[0]).dot(normal)>0.
	for i in range(1,points.size()-1):indices.append(start);indices.append(start+i+int(flip));indices.append(start+i+1-int(flip))
func face(a: Vector3,b: Vector3,c: Vector3,d: Vector3,normal: Vector3,hex: String) -> void:polygon([a,b,c,d],normal,ink(hex))
func box(p: Vector3,size_: Vector3,col: String) -> void:
	var h:=size_*.5
	var a:=p-h;var b:=p+h
	face(Vector3(a.x,b.y,a.z),Vector3(b.x,b.y,a.z),b,Vector3(a.x,b.y,b.z),Vector3.UP,col)
	face(a,Vector3(b.x,a.y,a.z),Vector3(b.x,a.y,b.z),Vector3(a.x,a.y,b.z),Vector3.DOWN,col)
	for z: float in [a.z,b.z]:
		face(Vector3(a.x,a.y,z),Vector3(b.x,a.y,z),Vector3(b.x,b.y,z),Vector3(a.x,b.y,z),Vector3.FORWARD if z==a.z else Vector3.BACK,col)
	for x: float in [a.x,b.x]:
		face(Vector3(x,a.y,a.z),Vector3(x,a.y,b.z),Vector3(x,b.y,b.z),Vector3(x,b.y,a.z),Vector3.LEFT if x==a.x else Vector3.RIGHT,col)
func turned(p: Vector3,radii: Vector2,profile: Array,hex: String,sides: int=24) -> void:
	var start:=positions.size();var color:=ink(hex)
	for j in profile.size():
		var ring: Vector2=profile[j]
		var tangent:Vector2=Vector2(profile[mini(j+1,profile.size()-1)])-Vector2(profile[maxi(0,j-1)])
		for i in sides:
			var angle:=TAU*i/sides
			positions.append(p+Vector3(cos(angle)*ring.x*radii.x,ring.y,sin(angle)*ring.x*radii.y))
			normals.append(Vector3(cos(angle)*tangent.y/radii.x,-tangent.x,sin(angle)*tangent.y/radii.y).normalized());colors.append(color)
	for j in range(1,profile.size()):
		for i in sides:
			var a:=start+(j-1)*sides+i;var b:=start+(j-1)*sides+(i+1)%sides
			indices.append_array(PackedInt32Array([a,b,b+sides,a,b+sides,a+sides]))
func ellipsoid(p: Vector3,r: Vector3,hex: String,sides: int=10,rings: int=5) -> void:
	var profile:Array=[]
	for k in range(rings+1):
		var angle:float=PI*k/rings-PI*.5;profile.append(Vector2(maxf(.002,cos(angle)),sin(angle)*r.y))
	turned(p,Vector2(r.x,r.z),profile,hex,sides)
func build(parent: Node3D,id: String) -> MeshInstance3D:
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=positions;arrays[Mesh.ARRAY_NORMAL]=normals;arrays[Mesh.ARRAY_COLOR]=colors;arrays[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	if not finish:
		finish=ShaderMaterial.new();finish.shader=preload("res://assets/shaders/aegean/plaster.gdshader");finish.set_shader_parameter("lime_grain",preload("res://assets/terrain/soft_lime_plaster_v1.png"))
	mesh.surface_set_material(0,finish)
	var node:=MeshInstance3D.new();node.name=id;node.mesh=mesh;parent.add_child(node)
	preload("res://scripts/aegean/flower_cards.gd").bake(parent,flowering_stems)
	return node
## Collapse authored primitives within a cutaway section; collision and interactive nodes are kept.
static func batch_section(section:Node3D,cutoff:float=0.) -> void:
	var out=load("res://scripts/aegean/masonry.gd").new()
	var sources:Array=[]
	for node:MeshInstance3D in section.find_children("*","MeshInstance3D",true,false):
		if node.material_override!=null or not node.mesh is ArrayMesh or node.mesh.surface_get_material(0)!=finish:continue
		var xf:=section.global_transform.affine_inverse()*node.global_transform
		var arrays:=node.mesh.surface_get_arrays(0);var start:int=out.positions.size()
		for p:Vector3 in arrays[Mesh.ARRAY_VERTEX]:out.positions.append(xf*p)
		for n:Vector3 in arrays[Mesh.ARRAY_NORMAL]:out.normals.append((xf.basis*n).normalized())
		out.colors.append_array(arrays[Mesh.ARRAY_COLOR])
		for i:int in arrays[Mesh.ARRAY_INDEX]:out.indices.append(start+i)
		sources.append(node)
	if sources.size()<2:return
	for node in sources:node.get_parent().remove_child(node);node.free()
	var merged:MeshInstance3D=out.build(section,"PaintedSection");merged.visibility_range_end=cutoff
