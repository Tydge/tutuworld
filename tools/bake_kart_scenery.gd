extends SceneTree
## Export only the visible regional models used by the racetrack. Use --embedded
## after changing the source maps. No game actors, interiors or collision trees.
const G = preload("res://scripts/geometry.gd")
var meshes:Dictionary
var surfaces:Dictionary
var shadow_meshes:Dictionary

func _initialize() -> void:
	bake.call_deferred()

func bake() -> void:
	if OS.get_cmdline_user_args().has("--tour-only"):
		quit(bake_tour())
		return
	if OS.get_cmdline_user_args().has("--karts-only"):
		quit(bake_karts())
		return
	if OS.get_cmdline_user_args().has("--layouts-only"):
		for id in ["icefield","valley"]:
			var path:="res://assets/kart/%s.res"%id
			var kit:Resource=load(path)
			bake_layout(kit,id)
			if ResourceSaver.save(kit,path,ResourceSaver.FLAG_COMPRESS)!=OK:
				quit(1)
				return
		quit()
		return
	var surfaces_only:=OS.get_cmdline_user_args().has("--surfaces-only")
	if surfaces_only or DisplayServer.get_name()!="headless":
		var status:=bake_track_surfaces()
		if status!=OK or surfaces_only:
			quit(status)
			return
	if DisplayServer.get_name()=="headless":
		push_error("Use --embedded with a rendering device to preserve Jade's layered texture.")
		quit(1)
		return
	for id in ["valley","icefield","jade"]:
		if OS.get_cmdline_user_args().has("--jade-only") and id!="jade":continue
		var map:Node=load("res://scenes/"+id+"_map.scn").instantiate()
		meshes={}
		shadow_meshes={}
		match id:
			"valley":
				collect("fir",[map.get_node("AncientForest/DistantTrunks"),map.get_node("AncientForest/DistantCanopy")])
				collect("oak",map.get_node("WoodedRidges").find_children("*","MultiMeshInstance3D",false,false).slice(0,2))
				collect("lodge",[map.get_node("ValleyHome/Structure/Walls"),map.get_node("ValleyHome/Structure/Roof")])
				collect("stone",[map.get_node("RiverStones/WaterwornStone")])
				collect("fern",[map.get_node("ValleyHome/Furnishing/fern/ModuleBatch")])
				collect("flowers",[map.get_node("WildflowerGlade09/FlowerMeadow09")])
			"icefield":
				collect("pine",map.get_node("SnowPineGroves").find_children("*","MultiMeshInstance3D",false,false).slice(0,3))
				for pair in [["chapel","Room_chapel/Sections"],["chalet","Room_home_a/Sections"],["snowman","Winter_snowman"],["crystal","Winter_ice_crystal"]]:
					collect(pair[0],[map.get_node(pair[1])])
			"jade":
				for pair in [["drum","Hall_drum/DistantShell"],["hall","Hall_baihe/DistantShell"],["market","Shop_spice/DistantShell"],["shop","Shop_almond/DistantShell"],["pine","Grove/SweepingPine"],["gate","jade_gate/Joinery"],["garden","jade_moon_gate/Joinery"]]:
					var source:Node3D=map.get_node(pair[1])
					collect(pair[0],[source])
					if source.has_node("BuildingShadow"):
						shadow_meshes[pair[0]]=bake_shadow(source)
		if id=="jade":collect("lamp",[map.get_node("Shore_beacon/jade_lamp/Joinery")])
		else:collect("lamp",[map.get_node("Streetlights/Lamp")])
		if id=="jade":
			var shell:Mesh=meshes.drum
			var paint:ShaderMaterial=shell.surface_get_material(0)
			var skins:Texture2DArray=paint.get_shader_parameter("skins")
			if skins==null or skins.get_layers()==0 or skins.get_layer_data(0)==null or skins.get_layer_data(skins.get_layers()-1)==null:
				push_error("The jade roof and facade texture layers could not be read back.")
				map.free()
				quit(1)
				return
		var kit:=Resource.new()
		kit.set_meta("models",meshes)
		if not shadow_meshes.is_empty():kit.set_meta("shadow_meshes",shadow_meshes)
		var shader_file:String={"valley":"forest_floor","icefield":"polar_snow","jade":"jade_ground"}[id]+".gdshader"
		for item:MeshInstance3D in map.find_children("*","MeshInstance3D",true,false):
			if item.mesh==null or item.mesh.get_surface_count()==0:continue
			var mat:=item.get_active_material(0)
			if mat is ShaderMaterial and mat.shader.resource_path.get_file()==shader_file:
				if id=="jade":
					var ground:=await bake_jade_ground(mat,kit)
					if ground==null:
						map.free()
						quit(1)
						return
					kit.set_meta("ground",ground)
				else:
					kit.set_meta("ground",mat)
					bake_layout(kit,id)
				break
		assert(kit.has_meta("ground"),shader_file)
		var err:=ResourceSaver.save(kit,"res://assets/kart/"+id+".res",ResourceSaver.FLAG_COMPRESS)
		print(id," ",meshes.keys()," save=",err)
		map.free()
		if err!=OK:quit(1);return
	quit()

func bake_layout(kit:Resource,id:String) -> void:
	var region:=preload("res://scripts/kart/regional_scenery.gd").new()
	region.track=preload("res://scripts/kart/track.gd").new(id)
	region.terrain(kit.get_meta("ground"))
	kit.set_meta("terrain_mesh",region.get_node("RegionalGround").mesh)
	region.rng.seed=id.hash()
	region.populate()
	kit.set_meta("placements",region.placements)
	region.free()

# Bake the original district masks and material blends once on the actual
# course slopes. Dynamic headlights, sun and fog still light the terrain live.
func bake_jade_ground(source:ShaderMaterial,kit:Resource) -> ShaderMaterial:
	var viewport:=SubViewport.new()
	viewport.size=Vector2i(3072,3072)
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	root.add_child(viewport)
	var terrain:=preload("res://scripts/kart/regional_scenery.gd").new()
	terrain.track=preload("res://scripts/kart/track.gd").new("jade")
	viewport.add_child(terrain)
	var paint:=ShaderMaterial.new()
	paint.shader=Shader.new()
	paint.shader.code=source.shader.code.replace("render_mode cull_back;", "render_mode unshaded, cull_disabled;")
	for key in ["courts","stone","turf","paving","earth"]:
		paint.set_shader_parameter(key,source.get_shader_parameter(key))
	terrain.terrain(paint)
	kit.set_meta("terrain_mesh",terrain.get_node("RegionalGround").mesh)
	terrain.rng.seed=terrain.track.id.hash()
	terrain.populate()
	kit.set_meta("placements",terrain.placements)
	var camera:=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=416.
	viewport.add_child(camera)
	camera.look_at_from_position(Vector3(0,150,0),Vector3.ZERO,Vector3.FORWARD)
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var picture:=viewport.get_texture().get_image()
	viewport.free()
	if picture==null or picture.is_empty() or picture.get_pixel(1536,1536).get_luminance()<.015:
		push_error("Could not bake the Jade racetrack terrain.")
		return null
	picture.convert(Image.FORMAT_RGB8)
	picture.generate_mipmaps()
	picture.compress(Image.COMPRESS_S3TC)
	var material:=ShaderMaterial.new()
	material.shader=preload("res://assets/shaders/kart_jade_ground.gdshader")
	material.set_shader_parameter("apron",ImageTexture.create_from_image(picture))
	return material

func bake_tour() -> int:
	var art := preload("res://scripts/kart/circuit_art.gd").new()
	art.add_child(art.lighting)
	art.lighting.add_child(art.lighting.sun)
	for region: String in preload("res://scripts/kart/courses.gd").IDS:
		var status:=bake_tour_region(art,region)
		if status!=OK:
			art.free()
			return status
	art.free()
	return OK

func bake_tour_region(art:Node3D,region:String,target_dir:="res://assets/kart") -> int:
	for layout in range(0 if region=="aegean" else 1,4):
		art.track=preload("res://scripts/kart/track.gd").new(region,layout)
		var mesh:ArrayMesh=art.bake_road_mesh()
		if region!="coast":
			var scenery:Node3D
			if region=="aegean":scenery=preload("res://scripts/kart/aegean_scenery.gd").new()
			else:scenery=preload("res://scripts/kart/regional_scenery.gd").new()
			scenery.track=art.track
			scenery.rng.seed=region.hash()+layout*977
			scenery.populate()
			mesh.set_meta("placements",scenery.placements)
			if region=="aegean":mesh.set_meta("terrain_mesh",scenery.terrain_mesh())
			scenery.free()
		var result:=ResourceSaver.save(mesh,target_dir.path_join(art.track.Courses.road_path(region,layout).get_file()),ResourceSaver.FLAG_COMPRESS)
		if result!=OK:return result
	return OK

func bake_track_surfaces() -> int:
	var art:=preload("res://scripts/kart/circuit_art.gd").new()
	art.add_child(art.lighting)
	art.lighting.add_child(art.lighting.sun)
	var water:=preload("res://scripts/kart/regional_scenery.gd").new()
	var status:=OK
	for id:String in preload("res://scripts/kart/courses.gd").IDS:
		if id=="aegean" or (OS.get_cmdline_user_args().has("--jade-only") and id!="jade"):continue
		art.track=preload("res://scripts/kart/track.gd").new(id)
		status=ResourceSaver.save(art.bake_road_mesh(),art.track.Courses.road_path(id),ResourceSaver.FLAG_COMPRESS)
		if status!=OK:break
		if id=="icefield":
			water.track=art.track
			var ice:=ShaderMaterial.new()
			ice.shader=load(art.track.Courses.ICE_ASSETS.lake)
			status=ResourceSaver.save(water.water_mesh(ice),art.track.Courses.ICE_LAKE_MESH,ResourceSaver.FLAG_COMPRESS)
			if status!=OK:break
	water.free()
	art.free()
	return status

# The source map already identifies opaque shadow geometry. Merge it without
# facade UVs or colours so coplanar tiles and beams can collapse together.
func bake_shadow(source:Node3D) -> Mesh:
	var depth:=SurfaceTool.new()
	depth.begin(Mesh.PRIMITIVE_TRIANGLES)
	for item:MeshInstance3D in source.find_children("*","MeshInstance3D",true,false):
		if item.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:continue
		var pose:=item.transform
		var parent:=item.get_parent()
		while parent!=source:
			pose=parent.transform*pose
			parent=parent.get_parent()
		for s in item.mesh.get_surface_count():
			var data:=item.mesh.surface_get_arrays(s)
			var vertices:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
			var indices:PackedInt32Array=data[Mesh.ARRAY_INDEX]
			for index in indices:depth.add_vertex(pose*vertices[index])
	depth.index()
	var lod:=ImporterMesh.new()
	lod.add_surface(Mesh.PRIMITIVE_TRIANGLES,depth.commit_to_arrays())
	lod.generate_lods(60.,90.,[])
	var arrays:=lod.get_surface_arrays(0)
	# The metre-scale unified silhouette stays stable as the sun crosses a house.
	var tier:=lod.get_surface_lod_count(0)-1
	if tier>=0:arrays[Mesh.ARRAY_INDEX]=lod.get_surface_lod_indices(0,tier)
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

func collect(key:String, roots:Array) -> void:
	surfaces={}
	for n:Node3D in roots:visit(n,Transform3D.IDENTITY)
	assert(not surfaces.is_empty(),key)
	var merged:=ArrayMesh.new()
	for material in surfaces:
		var builder:SurfaceTool=surfaces[material]
		var m:Material=material
		if m is ShaderMaterial and m.shader.resource_path.get_file() in ["ancient_bark.gdshader","ancient_foliage.gdshader"]:
			m=m.duplicate()
			m.set_shader_parameter("forest_lod",0)
			m.set_shader_parameter("follow_game_camera",false)
		builder.set_material(m)
		builder.commit(merged)
	var levels:=ImporterMesh.new()
	for s in merged.get_surface_count():
		levels.add_surface(Mesh.PRIMITIVE_TRIANGLES,merged.surface_get_arrays(s),[],{},merged.surface_get_material(s))
	levels.generate_lods(55.,80.,[])
	if key in ["drum","hall","market","shop"]:
		# These combined facades contain disconnected beams, window lattices and
		# tiles. The importer's metre-scale error keeps even far blocks at LOD 0.
		# Keep full geometry close by and select the textured tiers in screen space.
		var facade:=ArrayMesh.new()
		for s in levels.get_surface_count():
			var tiers:={}
			for i in levels.get_surface_lod_count(s):
				var error:=levels.get_surface_lod_size(s,i)
				tiers[error*.018]=levels.get_surface_lod_indices(s,i)
			facade.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,levels.get_surface_arrays(s),[],tiers)
			facade.surface_set_material(s,levels.get_surface_material(s))
		meshes[key]=facade
	else:meshes[key]=levels.get_mesh()

func visit(n:Node3D,pose:Transform3D) -> void:
	if n.name in ["LanternHalo","WarmPool"]:return
	if n is GeometryInstance3D and n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:return
	if n is MeshInstance3D and n.mesh:
		for s in n.mesh.get_surface_count():
			var mat:Material=n.material_override if n.material_override else n.get_active_material(s)
			append_surface(n.mesh,s,mat,pose)
	elif n is MultiMeshInstance3D and n.multimesh:
		var m:Mesh=n.multimesh.mesh
		for s in m.get_surface_count():append_surface(m,s,n.material_override if n.material_override else m.surface_get_material(s),pose)
	for child in n.get_children():
		if child is Node3D and not (child is CollisionObject3D or child is Label3D):
			visit(child,pose*child.transform)

func append_surface(mesh:Mesh,s:int,m:Material,pose:Transform3D) -> void:
	if not surfaces.has(m):
		var builder:=SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		surfaces[m]=builder
	G.append_indexed(surfaces[m],mesh,s,pose)


# Build the static chassis and mirrored wheels outside the game loop.
func bake_karts() -> int:
	var kit:=Resource.new()
	var bodies:={}
	var wheels:={}
	for color in ["dc7554","3f9393","dbac49","8576ad"]:
		var chassis:=Node3D.new()
		var paint:=G.mat(color,.36)
		var rubber:=G.mat("283844")
		var ivory:=G.mat("fff1cd")
		G.box(chassis,Vector3(0,.34,0),Vector3(1.78,.20,2.55),rubber)
		G.ball(chassis,Vector3(0,.53,.49),Vector3(.94,.30,1.13),paint)
		G.box(chassis,Vector3(0,.57,1.34),Vector3(1.83,.20,.27),ivory)
		bonnet_stripe(chassis,ivory)
		G.ball(chassis,Vector3(0,.61,-.45),Vector3(.59,.18,.58),rubber)
		G.box(chassis,Vector3(0,.78,-.94),Vector3(1.45,.38,.35),paint)
		for sign_ in [-1.,1.]:
			G.box(chassis,Vector3(sign_*.73,.56,-.18),Vector3(.38,.34,1.36),paint)
			G.box(chassis,Vector3(sign_*.65,.96,-1.12),Vector3(.10,.45,.10),rubber)
			var hub:=Node3D.new()
			G.cylinder(hub,Vector3.ZERO,.335,.29,rubber).rotation.z=PI/2.
			G.cylinder(hub,Vector3(sign_*.158,0,0),.19,.028,ivory).rotation.z=PI/2.
			G.cylinder(hub,Vector3(sign_*.18,0,0),.105,.038,paint).rotation.z=PI/2.
			wheels[str(sign_)+color]=baked_coachwork(hub)
			hub.free()
			var nozzle:=G.cylinder(chassis,Vector3(sign_*.51,.40,-1.31),.13,.27,rubber)
			nozzle.rotation.x=PI/2.
		G.box(chassis,Vector3(0,1.16,-1.15),Vector3(1.96,.14,.45),paint)
		bodies[color]=baked_coachwork(chassis)
		chassis.free()
	for key in wheels:wheels[key]=kart_lods(wheels[key])
	for key in bodies:bodies[key]=kart_lods(bodies[key])
	var sphere:=SphereMesh.new()
	sphere.radius=1.
	sphere.height=2.
	sphere.radial_segments=48
	sphere.rings=24
	kit.set_meta("rider_sphere",kart_lods(sphere))
	kit.set_meta("bodies",bodies)
	kit.set_meta("wheels",wheels)
	return ResourceSaver.save(kit,"res://assets/kart/chassis.res",ResourceSaver.FLAG_COMPRESS)

## Conform the paint strip to the bonnet ellipsoid all the way to its tip.
func bonnet_stripe(parent:Node3D, paint:Material) -> void:
	var center:=Vector3(0,.53,.49)
	var radii:=Vector3(.94,.30,1.13)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var strips:=8
	for i in strips:
		var lo:=lerpf(.39,1.31,float(i)/strips)
		var hi:=lerpf(.39,1.31,float(i+1)/strips)
		var quad:=[Vector2(-.12,lo),Vector2(.12,lo),Vector2(.12,hi),Vector2(-.12,hi)]
		for corner in [0,1,2,0,2,3]:
			var xz:Vector2=quad[corner]
			var u:=xz.x/radii.x
			var v:=(xz.y-center.z)/radii.z
			var h:=sqrt(maxf(0.,1.-u*u-v*v))
			var normal:=Vector3(u/radii.x,h/radii.y,v/radii.z).normalized()
			st.set_normal(normal)
			st.add_vertex(Vector3(xz.x,center.y+radii.y*h,xz.y)+normal*.006)
	G.mesh(parent,st.commit(),Vector3.ZERO,paint,"BonnetStripe")

func baked_coachwork(parent: Node3D) -> ArrayMesh:
	var painted := SurfaceTool.new()
	painted.begin(Mesh.PRIMITIVE_TRIANGLES)
	var indices := PackedInt32Array()
	var offset := 0
	for child in parent.get_children():
		var part := child as MeshInstance3D
		if part == null or not part.visible or not part.material_override is StandardMaterial3D or part.material_override.emission_enabled:
			continue
		var arrays := part.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var pose := part.transform
		var normal_basis := pose.basis.inverse().transposed()
		var color: Color = part.material_override.albedo_color.srgb_to_linear()
		for i in vertices.size():
			painted.set_normal((normal_basis*normals[i]).normalized())
			painted.set_color(color)
			painted.add_vertex(pose*vertices[i])
		if arrays[Mesh.ARRAY_INDEX] != null:
			for index in arrays[Mesh.ARRAY_INDEX]: indices.append(offset+index)
		else:
			for i in vertices.size(): indices.append(offset+i)
		offset += vertices.size()
	for index in indices: painted.add_index(index)
	var pigment := StandardMaterial3D.new()
	pigment.vertex_color_use_as_albedo = true
	pigment.roughness = .67
	painted.set_material(pigment)
	return painted.commit()

# Preserve the full close-up surface; the renderer selects the lower-error
# index buffers as the opponent occupies fewer pixels.
func kart_lods(mesh:Mesh) -> ArrayMesh:
	var lod:=ImporterMesh.new()
	lod.add_surface(Mesh.PRIMITIVE_TRIANGLES,mesh.surface_get_arrays(0),[],{},mesh.surface_get_material(0))
	lod.generate_lods(60.,80.,[])
	return lod.get_mesh()
