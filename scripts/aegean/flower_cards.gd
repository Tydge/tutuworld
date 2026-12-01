extends RefCounted
## A bowed strip per flowering stem, baked into a single draw per facade or pergola.
static var material: StandardMaterial3D

static func bake(parent: Node3D, stems: Array[Transform3D]) -> void:
	if stems.is_empty():return
	var points:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var uv:=PackedVector2Array()
	var indices:=PackedInt32Array()
	for stem: Transform3D in stems:
		var start:=points.size()
		for col in 3:
			var x:=col*.5
			var bow:=.11*sin(x*PI)
			for row in 2:
				points.append(stem*Vector3((x-.5)*1.50,.5-row,bow))
				normals.append((stem.basis*Vector3((x-.5)*.35,.55,.65)).normalized())
				uv.append(Vector2(x,row))
		for i in [0,1,2,2,1,3,2,3,4,4,3,5]:indices.append(start+i)
	var data:=[];data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=points;data[Mesh.ARRAY_NORMAL]=normals;data[Mesh.ARRAY_TEX_UV]=uv;data[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	if not material:
		material=StandardMaterial3D.new()
		material.albedo_texture=load("res://assets/terrain/aegean/bougainvillea.png")
		material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		material.alpha_scissor_threshold=.34
		material.cull_mode=BaseMaterial3D.CULL_DISABLED
		material.roughness=.93
		material.metallic_specular=.13
		material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var blossoms:=MeshInstance3D.new()
	blossoms.name="FloweringStems";blossoms.mesh=mesh;blossoms.material_override=material
	blossoms.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blossoms.visibility_range_end=64.
	parent.add_child(blossoms)
