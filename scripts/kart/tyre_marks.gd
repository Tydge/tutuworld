extends MultiMeshInstance3D
const Track=preload("res://scripts/kart/track.gd")
const CAPACITY:=768 # Two triangles per wheel sample.
const HALF_WIDTH:=.0725
var track:Track:
	set(value):
		track=value
		if track and multimesh:set_track_bounds()
var previous:Dictionary={}
var cursor:=0

func _ready() -> void:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for point in [Vector3.ZERO,Vector3.RIGHT,Vector3.BACK]:
		st.set_normal(Vector3.UP)
		st.add_vertex(point)
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("414c54")
	mat.roughness=1.
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	multimesh=MultiMesh.new()
	multimesh.transform_format=MultiMesh.TRANSFORM_3D
	multimesh.mesh=st.commit()
	multimesh.instance_count=CAPACITY
	multimesh.visible_instance_count=0
	if track:set_track_bounds()
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func set_track_bounds() -> void:
	# Skid updates only change a few triangles. Keep their known course bounds
	# so culling never needs to read back and scan the whole GPU instance buffer.
	var area:=track.bounds.grow(Track.WIDTH+3.)
	multimesh.custom_aabb=AABB(Vector3(area.position.x,-8.,area.position.y),Vector3(area.size.x,32.,area.size.y))

func trace(id:String, car:Dictionary) -> void:
	if not car.drifting or car.out or car.finished>=0 or car.get("air",0.)>.025:
		previous.erase(id)
		return
	var forward:=Vector2.from_angle(car.heading)
	var side:=forward.orthogonal()
	var axle:Vector2=car.p-forward*.86
	var last:Dictionary=previous.get(id,{})
	var travelled:=axle.distance_squared_to(last.get("axle",axle))
	if not last.is_empty() and travelled<.09:return
	var edges:=[track.xyz(axle+side*(-.89-HALF_WIDTH),.047),track.xyz(axle+side*(-.89+HALF_WIDTH),.047),
		track.xyz(axle+side*(.89-HALF_WIDTH),.047),track.xyz(axle+side*(.89+HALF_WIDTH),.047)]
	if not last.is_empty() and travelled<5.:
		# Share the exact endpoints of consecutive segments, including on banked ground.
		for i in [0,2]:
			triangle(last.edges[i],last.edges[i+1],edges[i+1])
			triangle(last.edges[i],edges[i+1],edges[i])
	previous[id]={"axle":axle,"edges":edges}

func triangle(a:Vector3,b:Vector3,c:Vector3) -> void:
	var x:=b-a
	var z:=c-a
	var normal:=z.cross(x)
	if normal.length_squared()<.0000001:return
	var up:=normal.normalized()
	if up.y<0.:up=-up
	multimesh.set_instance_transform(cursor,Transform3D(Basis(x,up,z),a))
	multimesh.visible_instance_count=maxi(multimesh.visible_instance_count,cursor+1)
	cursor=(cursor+1)%CAPACITY

func clear() -> void:
	previous.clear()
	cursor=0
	multimesh.visible_instance_count=0
