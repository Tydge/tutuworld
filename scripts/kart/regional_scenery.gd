extends Node3D
## The race uses just the native outdoor geometry and materials baked from its home map.
const Track = preload("res://scripts/kart/track.gd")
const G = preload("res://scripts/geometry.gd")
var track:Track
var models:Dictionary
var shadow_meshes:Dictionary
var placements:Dictionary={}
var footprints:Array[Vector3]=[]
var rng:=RandomNumberGenerator.new()
var daylight_materials:Array[ShaderMaterial]=[]
var warm_materials:Array[ShaderMaterial]=[]
var lamp_glass:Array[StandardMaterial3D]=[]

func build(line:Track, illumination:Node,staged:bool=false) -> void:
	track=line
	rng.seed=track.id.hash()+track.layout*977
	var kit:Resource=load("res://assets/kart/"+track.id+".res")
	models=kit.get_meta("models")
	shadow_meshes=kit.get_meta("shadow_meshes",{})
	var ground:ShaderMaterial=kit.get_meta("ground").duplicate()
	if track.id=="icefield":
		ground.set_shader_parameter("snow_color",Color("afbdcc"))
		ground.set_shader_parameter("mountains",true)
		ground.set_shader_parameter("town_paths",false)
	if kit.has_meta("terrain_mesh"):
		G.mesh(self,kit.get_meta("terrain_mesh"),Vector3.ZERO,ground,"RegionalGround").cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:terrain(ground)
	water(illumination)
	if track.layout > 0:
		var road: Resource = load(Track.Courses.road_path(track.id,track.layout))
		placements = road.get_meta("placements").duplicate()
	elif kit.has_meta("placements"):
		placements=kit.get_meta("placements").duplicate()
	else:populate()
	await flush(staged)

func populate() -> void:
	if track.layout > 0:
		var landmarks: Array = {
			"valley":[["fir","lodge"],["flowers","oak"],["lodge","stone"]],
			"icefield":[["crystal","pine"],["chalet","snowman"],["chapel","chalet"]],
			"jade":[["market","shop"],["garden","pine"],["drum","gate"]]
		}[track.id][track.layout-1]
		for i in 22:
			var s := track.length*(float(i)+.5)/22.
			var outward := track.tangent_at(s).orthogonal()*(1. if i%2 else -1.)
			var kind: String = landmarks[i%2]
			var k := 2.5 if kind in ["flowers","crystal","stone"] else 1.1
			place(kind,track.at_distance(s)+outward*(17.+i%3*4.),k,atan2(-outward.x,-outward.y),5.8)
	if track.id=="jade" and track.layout==0:
		place("gate",Vector2(104.,65.),1.2,-PI/2.,8.7)
		place("hall",Vector2(121.,65.),1.38,-PI/2.,11.9)
	for i in range(0,ceili(track.length/5.)):
		var s:=float(i)*5.
		var p:=track.at_distance(s)
		var t:=track.tangent_at(s)
		for side in [-1.,1.]:
			var side_dir:Vector2=t.orthogonal()*side
			var yaw:=atan2(-side_dir.x,-side_dir.y)
			match track.id:
				"valley":
					if i%23==3:place("lodge",p+side_dir*23.,.85,yaw,7.5)
					if i%2==0:place("fir" if rng.randf()<[.64,.90,.24,.77][track.layout] else "oak",p+side_dir*rng.randf_range(13.,24.),rng.randf_range(.44,.74),rng.randf()*TAU,2.9)
					if i%4==1:place("stone",p+side_dir*10.6,rng.randf_range(.59,1.15),yaw,.7)
					if i%3==0:place("flowers",p+side_dir*12.65,.64,yaw,2.4)
					if i%3!=0:place("fern",p+side_dir*rng.randf_range(11.4,16.4),rng.randf_range(.72,1.3),yaw,.73)
				"icefield":
					if i%[12,26,8,14][track.layout]==2 and p.x<32.:place("chapel" if i%36==2 else "chalet",p+side_dir*23.,.85,yaw,7.8)
					if i%4==0:place("pine",p+side_dir*rng.randf_range(14.,25.),rng.randf_range(.82,1.38),rng.randf()*TAU,3.4)
					if p.x>48. and i%4==2:place("crystal",p+side_dir*13.,rng.randf_range(2.3,3.8),yaw,2.6)
					if i%17==0 and p.x<35.:place("snowman",p+side_dir*11.1,1.,yaw,1.)
				"jade":
					if i%4==0:
						var kind:String=["market","shop","hall","shop","drum","market","garden"][posmod(i/4+int(side),7)]
						place(kind,p+side_dir*(22. if kind!="garden" else 16.),.88,yaw,7.9 if kind!="garden" else 5.)
					if i%6==2:place("pine",p+side_dir*15.8,.68,yaw,3.7)
	# Beyond the first row of scenery, native vegetation and buildings give bends depth.
	for i in ([440,385,260,330][track.layout] if track.id=="valley" else [275,240,200,235][track.layout]):
		var p:=Vector2(rng.randf_range(-177.,177.),rng.randf_range(-153.,153.))
		var name_:String
		var scale_:float
		var radius:float
		match track.id:
			"valley":
				name_="fir" if rng.randf()<.57 else "oak";scale_=rng.randf_range(.62,1.14);radius=4.1
			"icefield":
				name_="pine";scale_=rng.randf_range(.75,1.45);radius=3.4
			_:
				name_="pine" if i%3 else ["hall","drum","shop"][i%7%3];scale_=rng.randf_range(.72,1.15);radius=8.5 if name_!="pine" else 4.
		place(name_,p,scale_,rng.randf()*TAU,radius)

func waterway(p:Vector2) -> float:
	match track.id:
		"valley":return absf(p.x-4.*sin(p.y*.035))-6.3
		"icefield":return (Vector2(p.x-66.,(p.y+6.)*.76).length()-32.)
		_:return absf(p.x+10.)-5.6

func water_level(p:Vector2) -> float:
	if track.id=="valley":return -.18+.35*sin(p.y*.023)
	return preload("res://scripts/kart/ice_reflections.gd").LAKE_LEVEL if track.id=="icefield" else .22

func ground_level(p:Vector2) -> float:
	var edge:=Vector2(p.x/119.,p.y/103.).length()
	var hill:=smoothstep(.99,1.64,edge)*(24.+11.*sin(p.x*.044+p.y*.036)+8.*cos(p.y*.081)+4.*sin(p.x*.114-p.y*.029))
	if track.id=="jade":hill*=.37
	var land:=track.elevation(p)-.48+hill+.15*sin(p.x*.17)*cos(p.y*.11)
	if track.id=="icefield":land=maxf(land,water_level(p)+.16)
	var channel:=waterway(p)
	return lerpf(water_level(p)-1.25,land,smoothstep(-1.6,3.4,channel))

func terrain(material:Material) -> void:
	var mesh:=SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in range(-204,204,4):
		for x in range(-208,208,4):
			for offset in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
				var p:Vector2=Vector2(x,z)+offset*4.
				mesh.set_uv(p*.19)
				mesh.add_vertex(Vector3(p.x,ground_level(p),p.y))
	mesh.generate_normals()
	mesh.index()
	G.mesh(self,mesh.commit(),Vector3.ZERO,material,"RegionalGround").cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func water(illumination:Node) -> void:
	var mesh:ArrayMesh
	var material:ShaderMaterial
	if track.id=="icefield":
		mesh=load(Track.Courses.ICE_LAKE_MESH)
		material=mesh.surface_get_material(0).duplicate() as ShaderMaterial
		daylight_materials.append(material)
	else:
		material=illumination.ocean
		mesh=water_mesh(material)
	G.mesh(self,mesh,Vector3.ZERO,material,"Watercourse").cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func water_mesh(material:ShaderMaterial) -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in range(-206,206,4):
		for side in [Vector2(-1,0),Vector2(1,0),Vector2(1,1),Vector2(-1,0),Vector2(1,1),Vector2(-1,1)]:
			var wz:float=float(z)+side.y*4.
			var cx:=4.*sin(wz*.035) if track.id=="valley" else -10.
			var half_width:=8.3 if track.id=="valley" else 7.7
			if track.id=="icefield":
				cx=66.;half_width=sqrt(maxf(0.,34.*34.-pow((wz+6.)*.76,2.)))
			var p:=Vector2(cx+half_width*side.x,wz)
			st.set_uv(p*.1);st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(p.x,water_level(p),p.y))
	st.set_material(material)
	return st.commit()

func place(key:String,p:Vector2,k:float,yaw:float,r:float) -> void:
	if waterway(p)<1. or p.distance_to(track.podium_center())<14.+r or p.distance_to(track.podium_center()+Vector2(0,10))<10.+r:return
	var nearest:Vector2=track.sample(p).point
	if p.distance_to(nearest)<9.6+r:return
	for item in footprints:
		if p.distance_squared_to(Vector2(item.x,item.z))<pow(r+item.y,2.):return
	footprints.append(Vector3(p.x,r,p.y))
	var base:=ground_level(p)
	var pose:=Transform3D(Basis(Vector3.UP,yaw).scaled_local(Vector3.ONE*k),Vector3(p.x,base,p.y))
	store_instance(key,pose)

func add_lamp(p:Vector3,yaw:float,k:float) -> void:
	store_instance("lamp",Transform3D(Basis(Vector3.UP,yaw).scaled_local(Vector3.ONE*k),p))

func store_instance(key:String,pose:Transform3D) -> void:
	# Each block can be culled as a whole and picks a mesh LOD at its own distance.
	var span:=40. if track.id=="jade" else 58.
	var cell:=Vector2i(floori(pose.origin.x/span),floori(pose.origin.z/span))
	if not placements.has(cell):placements[cell]={}
	if not placements[cell].has(key):placements[cell][key]=[]
	placements[cell][key].append(pose)

func flush(staged:bool=false) -> void:
	var deadline:=Time.get_ticks_usec()+5000
	for bucket in placements.values():
		add_block(bucket)
		if staged and Time.get_ticks_usec()>=deadline:
			await get_tree().process_frame
			deadline=Time.get_ticks_usec()+5000
	placements.clear()
	footprints.clear()

func add_block(bucket:Dictionary) -> void:
	for key in bucket:
		var mesh:Mesh=models[key]
		for s in mesh.get_surface_count():
			var m:=mesh.surface_get_material(s)
			if key=="lamp" and m is StandardMaterial3D and m.emission_enabled and not lamp_glass.has(m):lamp_glass.append(m)
			if m is ShaderMaterial and m.shader.resource_path.get_file() in ["jade_distant_house.gdshader","jade_silk_lantern.gdshader"] and not warm_materials.has(m):warm_materials.append(m)
		if track.id=="jade" and key!="pine" and bucket[key].size()==1:
			# Individual facades reuse the same type of render pipeline as the
			# adjoining city and get their own screen-space detail level.
			var pose:Transform3D=bucket[key][0]
			var house:=MeshInstance3D.new()
			house.name=key
			house.mesh=mesh
			house.transform=pose
			house.lod_bias=.70
			if shadow_meshes.has(key):
				house.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var depth:=MeshInstance3D.new()
				depth.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				depth.mesh=shadow_meshes[key]
				house.add_child(depth)
			add_child(house)
			continue
		var instances:=MultiMesh.new()
		instances.transform_format=MultiMesh.TRANSFORM_3D
		instances.use_custom_data=true
		instances.mesh=mesh
		instances.instance_count=bucket[key].size()
		var origin:Vector3=bucket[key][0].origin
		for i in instances.instance_count:
			var local:Transform3D=bucket[key][i]
			local.origin-=origin
			instances.set_instance_transform(i,local)
			instances.set_instance_custom_data(i,Color(.5,.5,0.,1.))
		var group:=MultiMeshInstance3D.new()
		group.position=origin
		group.name=key
		group.lod_bias=.70 if track.id=="jade" else .82
		group.multimesh=instances
		add_child(group)
		if shadow_meshes.has(key):
			group.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var shadows:=MultiMesh.new()
			shadows.transform_format=MultiMesh.TRANSFORM_3D
			shadows.instance_count=instances.instance_count
			shadows.mesh=shadow_meshes[key]
			for i in shadows.instance_count:
				var pose:Transform3D=bucket[key][i]
				pose.origin-=origin
				shadows.set_instance_transform(i,pose)
			var caster:=MultiMeshInstance3D.new()
			caster.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			caster.multimesh=shadows
			group.add_child(caster)

