extends RefCounted
const G=preload("res://scripts/geometry.gd")
static func install_chapel(room:Node3D) -> void:
	# The lower arcade and belfry are larger than a household lantern and receive dedicated grazing lights.
	for fixture in [[Vector3(-7.05,5.32,4.48),Vector3(-6.28,11.2,3.60),5.3,14.0,37.],[Vector3(1.11,5.45,4.87),Vector3(1.2,9.,-.40),4.0,14.5,48.],[Vector3(-6.33,8.52,3.71),Vector3(-6.32,11.28,3.60),2.4,5.5,58.],[Vector3(5.8,.83,6.93),Vector3(4.3,3.2,5.91),3.3,8.4,57.]]:
		var light:=SpotLight3D.new();light.name="SanctuaryLamp";room.add_child(light);light.position=fixture[0]
		light.look_at(room.to_global(fixture[1]),Vector3.UP);light.light_color=Color("ffb972");light.spot_range=fixture[3];light.spot_angle=fixture[4];light.spot_attenuation=.76;light.spot_angle_attenuation=.79;light.distance_fade_enabled=true;light.distance_fade_begin=75.;light.distance_fade_length=40.;light.shadow_enabled=false;light.set_meta("watts",fixture[2])
static func windows(panel:Node3D,x:float,light:ShaderMaterial,glass:ShaderMaterial,idx:int) -> void:
	for sign_:float in [-1.,1.]:
		var pane:=QuadMesh.new();pane.size=Vector2(1.76,1.69)
		var window:=G.mesh(panel,pane,Vector3(x,2.28,sign_*.237),glass,"WindowLight");window.rotation.y=PI if sign_<0 else 0.;window.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;window.visibility_range_end=144.
		var wash:=QuadMesh.new();wash.size=Vector2(3.8,3.20)
		var pool:=G.mesh(panel,wash,Vector3(x,1.90,sign_*.199),light,"WindowBounce");pool.rotation.y=PI if sign_<0 else 0.;pool.set_instance_shader_parameter("brightness",.57 if idx%2 else .80);pool.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;pool.visibility_range_end=125.
## Each building submits its twilight glass and wall reflections in two static draws.
## The vertices and UVs are saved in the packed scene, including on a headless bake.
static func batch_windows(room:Node3D,glass:Material,wash:Material) -> void:
	var dusk:=Node3D.new();dusk.name="TwilightWindows";room.add_child(dusk)
	for mat:Material in [glass,wash]:
		var vertices:=PackedVector3Array()
		var uvs:=PackedVector2Array()
		var indices:=PackedInt32Array()
		var parts:Array[Node]=[]
		for source:MeshInstance3D in room.find_children("*","MeshInstance3D",true,false):
			if source.material_override!=mat or not source.mesh is QuadMesh:continue
			var pose:=room.global_transform.affine_inverse()*source.global_transform
			var half_size:Vector2=source.mesh.size*.5
			var base:=vertices.size()
			for uv:Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]:
				var local:=Vector3((uv.x*2.-1.)*half_size.x,(1.-uv.y*2.)*half_size.y,0.)
				vertices.append(pose*local)
				uvs.append(uv)
			for offset:int in [0,1,2,0,2,3]:indices.append(base+offset)
			parts.append(source)
		if vertices.is_empty():continue
		var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_TEX_UV]=uvs;arrays[Mesh.ARRAY_INDEX]=indices
		var panes:=ArrayMesh.new();panes.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		panes.surface_set_material(0,mat)
		var node:=MeshInstance3D.new();node.name="AmberGlass" if mat==glass else "WallSpill"
		node.mesh=panes;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end=128.;dusk.add_child(node)
		if mat==wash:node.set_instance_shader_parameter("brightness",.72)
		for part in parts:part.get_parent().remove_child(part);part.free()
