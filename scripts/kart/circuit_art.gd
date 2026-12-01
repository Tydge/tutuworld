extends Node3D
const Track = preload("res://scripts/kart/track.gd")
const G = preload("res://scripts/geometry.gd")
const Surface = preload("res://scripts/city/environment_materials.gd")
const CROWNS = [preload("res://scenes/coastal/oak.res"), preload("res://scenes/coastal/birch.res"), preload("res://scenes/coastal/pine.res")]
const FIXTURE = preload("res://scenes/coastal/lantern.res")
const LAMPS = 24
const COAST_LAMP_OFFSET := 13.1
var lighting := preload("res://scripts/kart/circuit_lighting.gd").new()
var track:Track
var batches := {}
var shapes := {}

func build(line,staged:bool=false) -> void:
	track=line
	add_child(lighting)
	lighting.build(track.id)
	if track.id!="coast":
		await build_regional(staged)
		return
	var rng:=RandomNumberGenerator.new()
	rng.seed=87204 + track.layout * 991
	sea()
	# Layered roadbed, edge paint, curbs and raised turf form a single continuous island.
	for verge_sign in [-1.,1.]:
		ribbon(10.*verge_sign,16.*verge_sign,-.34,"92b98b")
		ribbon(7.*verge_sign,10.*verge_sign,-.14,"d8c397")
	add_road()
	for sign_ in [-1.,1.]:
		ribbon(sign_*7.08,sign_*7.73,.045,"fff1cc","e57559",2.8)
		cliff(sign_)
	var step_count:=ceili(track.length/5.)
	for i in step_count:
		var s:float=track.length*i/step_count
		var p:Vector2=track.at_distance(s)
		var t:Vector2=track.tangent_at(s)
		var side := t.orthogonal()
		for sign_ in [-1.,1.]:
			var a:Vector2=p+side*sign_*8.55
			var end_s:float=track.length*(i+1)/step_count
			var b:Vector2=track.at_distance(end_s)+track.tangent_at(end_s).orthogonal()*sign_*8.55
			piece("box","f4ecce",track.xyz(a,.52),Vector3(.18,1.04,.2))
			var rail:=track.xyz(b,.67)-track.xyz(a,.67)
			var center:=(track.xyz(a,.67)+track.xyz(b,.67))*.5
			beam(center,rail,Vector2(.17,.19),"377783" if i%6<4 else "efae64")
		if i%3==0:
			var side_sign:float=1. if i%2 else -1.
			var tree_p:=p+side*side_sign*rng.randf_range(11.7,14.8)
			if tree_p.distance_to(track.at_distance(0))>19.:
				tree(track.xyz(tree_p,-.5),rng.randf_range(.85,1.5),i)
	# Harbourside landmarks give different identities to the long straight and the tight bends.
	if track.layout == 0:
		lighthouse(Vector2(94,37))
		harbor_village()
	elif track.layout == 1:
		harbor_village(Vector3(-10,-2.7,-99))
		for berth in 6:
			piece("skiff","hull",Vector3(104+berth%2*6,-3.0,-60+berth*16),Vector3.ONE*1.3,PI*.4)
	elif track.layout == 2:
		for hill_x in [-65,0,65]:
			var hill := G.mesh(self,preload("res://scenes/coastal/hill.res"),Vector3(hill_x,-4,-103),null,"Cape")
			var mill := preload("res://scenes/coastal/windmill.tscn").instantiate()
			hill.add_child(mill)
			mill.position = Vector3(3,12,1)
	else:
		lighthouse(Vector2(-118,19))
		for sail in 9:
			var hull := Vector3(113+sin(sail*.8)*9,-3.0,-80+sail*17)
			piece("skiff","hull",hull,Vector3.ONE,PI*.32)
			piece("tube","bc9466",hull+Vector3.UP*2.8,Vector3(.12,5.6,.12))
			piece("sail",["f6c85d","e57d68","70a5ac"][sail%3],hull+Vector3.UP*1.0,Vector3(3.5,4.5,1))
	add_tour_features()
	bunting(185.)
	grandstand(12.)
	start_gate()
	for s in [78.,157.,235.,315.,370.]:
		chevrons(s)
	for i in LAMPS:
		var station: float = track.length*i/LAMPS
		var side: float = 1. if i%2==0 else -1.
		var point: Vector2 = track.at_distance(station)+track.tangent_at(station).orthogonal()*COAST_LAMP_OFFSET*side
		piece("lantern","fixture",track.xyz(point,-.20),Vector3.ONE*1.30)
	for i in 7:
		var angle := TAU*i/7.+.18
		var island := G.mesh(self,preload("res://scenes/coastal/hill.res"),Vector3(cos(angle)*157.,-4.1,sin(angle)*174.),null,"OuterIsland")
		island.rotation.y = angle
		island.scale = Vector3(1.12,.73+.12*(i%3),.86)
		island.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if i==4:
			var mill := preload("res://scenes/coastal/windmill.tscn").instantiate()
			island.add_child(mill)
			mill.position = Vector3(4,12.4,1)
	for i in 4:
		var angle := i*1.8+.3
		piece("skiff","hull",Vector3(98.*cos(angle),-3.02,94.*sin(angle)),Vector3.ONE,angle)
	await flush_batches(staged)

func build_regional(staged:bool=false) -> void:
	var region:Node3D
	if track.id=="aegean":region=preload("res://scripts/kart/aegean_scenery.gd").new()
	else:region=preload("res://scripts/kart/regional_scenery.gd").new()
	add_child(region)
	await region.build(track,lighting,staged)
	lighting.region=region
	var tones:Array={"valley":["b2a084","8b7258","e0bc86"],"icefield":["d4e2e9","58889d","e2ae63"],"jade":["a8a39c","905246","d3a457"],"aegean":["ccbfa9","e4e0d4","416f91"]}[track.id]
	add_road()
	for sign_ in [-1.,1.]:
		ribbon(7.05*sign_,9.15*sign_,-.13,tones[0])
		ribbon(7.08*sign_,7.64*sign_,.045,"fff1cc",tones[1],2.8)
	if staged:await get_tree().process_frame
	var stations:=ceili(track.length/4.5)
	for i in stations:
		var s:=track.length*i/stations
		var next_s:=track.length*(i+1)/stations
		for sign_ in [-1.,1.]:
			var p:Vector2=track.at_distance(s)+track.tangent_at(s).orthogonal()*sign_*8.65
			var q:Vector2=track.at_distance(next_s)+track.tangent_at(next_s).orthogonal()*sign_*8.65
			var bridge:bool=region.waterway(p)<2.
			var a:=track.xyz(p,.72)
			var b:=track.xyz(q,.72)
			piece("box",tones[1],track.xyz(p,.36),Vector3(.24,.94,.24))
			beam((a+b)*.5,b-a,Vector2(.19,.16),tones[2] if i%6==0 else tones[1])
			if bridge:
				# A continuous deck edge and masonry piers carry the road over the water.
				beam((a+b)*.5-Vector3.UP*1.06,b-a,Vector2(.34,.58),tones[0])
				if i%2==0:
					var foot:float=region.water_level(p)-1.1
					var h:=a.y-.8-foot
					piece("box",tones[1],Vector3(a.x,foot+h*.5,a.z),Vector3(.65,h,.65))
	for i in LAMPS:
		var s:=track.length*i/LAMPS
		var p:=track.at_distance(s)+track.tangent_at(s).orthogonal()*(9.35 if i%2==0 else -9.35)
		region.add_lamp(track.xyz(p,-.13),-track.tangent_at(s).angle(),1.18)
	await region.flush(staged)
	add_tour_features()
	start_gate()
	for i in range(1,14):
		var s:=track.length*i/14.
		if absf(angle_difference(track.tangent_at(s).angle(),track.tangent_at(s+14.).angle()))>.31:chevrons(s)
	await flush_batches(staged)

func add_tour_features() -> void:
	if track.pad_station < 0.:return
	var palette: Array = {"coast":["397c84","fff1ba"],"valley":["5b8053","fff1ba"],"icefield":["316889","d0ffe7"],"jade":["a7423f","ffe7a2"],"aegean":["196692","fff1b1"]}[track.id]
	var s := track.pad_station
	# Each painted arrow follows the road height, including bank-side slopes.
	for row in [-1.8,0.,1.8]:
		var tip := feature_point(s+row+1.,track.pad_lane,.10)
		for side in [-1.,1.]:
			var end := feature_point(s+row-1.,track.pad_lane+side*1.8,.10)
			beam((tip+end)*.5,tip-end,Vector2(.45,.07),palette[0])
			beam((tip+end)*.5+Vector3.UP*.045,tip-end,Vector2(.24,.05),palette[1])
	for marker in track.marker_stations:
		var foot := feature_point(marker.x,marker.y,.03)
		match track.id:
			"coast":
				piece("tube","bd6e43",foot+Vector3.UP*.48,Vector3(1.25,.96,1.25))
				for h in [.16,.72]:piece("tube","ffedbd",foot+Vector3.UP*h,Vector3(1.28,.14,1.28))
			"valley":
				for side in [-.4,.4]:
					piece("tube","91663d",foot+Vector3(side,.38,0),Vector3(.75,.75,.75))
				piece("tube","e3c698",foot+Vector3.UP*.81,Vector3(.64,.91,.64))
			"icefield":
				for side in [-.42,0.,.4]:
					piece("rock","8acbd4",foot+Vector3(side,.55,0),Vector3(.6,1.3-absf(side),.85))
			"aegean":
				piece("tube","ad694e",foot+Vector3.UP*.58,Vector3(1.2,1.16,1.2))
				for h in [.24,.89]:piece("tube","f0c181",foot+Vector3.UP*h,Vector3(1.24,.13,1.24))
			"jade":
				piece("box","986854",foot+Vector3.UP*.12,Vector3(1.3,.24,1.3))
				piece("tube","b04038",foot+Vector3.UP*.62,Vector3(.74,1.12,.74))
				piece("rock","e7bd65",foot+Vector3.UP*1.22,Vector3(.75,.35,.75))

func feature_point(s: float,lane: float,above: float) -> Vector3:
	return track.xyz(track.at_distance(s)+track.tangent_at(s).orthogonal()*lane,above)

func sea() -> void:
	var surface:=PlaneMesh.new()
	surface.size=Vector2(680,680)
	var tide := G.mesh(self,surface,Vector3(0,-3,0),lighting.ocean,"Tide")
	tide.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func add_road() -> void:
	# The bound surface lets the renderer prepare the exact mesh/material
	# format during threaded loading. Lighting and mirrors belong to this race.
	var mesh:ArrayMesh=load(Track.Courses.road_path(track.id,track.layout))
	lighting.road=mesh.surface_get_material(0).duplicate() as ShaderMaterial
	G.mesh(self,mesh,Vector3.ZERO,lighting.road,"Asphalt").cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func bake_road_mesh() -> ArrayMesh:
	var asphalt:=ShaderMaterial.new()
	if track.id=="icefield":asphalt.shader=load(Track.Courses.ICE_ASSETS.road)
	else:asphalt.shader=preload("res://assets/shaders/kart_road.gdshader")
	asphalt.set_shader_parameter("course_length",track.length)
	asphalt.set_shader_parameter("dash_count",maxf(1.,roundf(track.length/10.)))
	match track.id:
		"coast":asphalt.set_shader_parameter("lamp_offset",COAST_LAMP_OFFSET)
		"valley":
			asphalt.set_shader_parameter("surface_color",Color("826953"))
			asphalt.set_shader_parameter("surface_detail",load(Track.Courses.ROAD_DETAIL[track.id]))
			asphalt.set_shader_parameter("detail_strength",.78)
		"icefield":
			asphalt.set_shader_parameter("surface_color",Color("597381"))
			asphalt.set_shader_parameter("surface_detail",load(Track.Courses.ROAD_DETAIL[track.id]))
			asphalt.set_shader_parameter("detail_strength",.5)
			asphalt.set_shader_parameter("ice_limits",track.ice_limits)
			asphalt.set_shader_parameter("ice_ramp_m",Track.ICE_RAMP_M)
		"aegean":
			asphalt.set_shader_parameter("surface_color",Color("8c908c"))
			asphalt.set_shader_parameter("surface_detail",load(Track.Courses.ROAD_DETAIL[track.id]))
			asphalt.set_shader_parameter("detail_strength",.66)
			asphalt.set_shader_parameter("tile_scale",.18)
		"jade":
			asphalt.set_shader_parameter("surface_color",Color("697475"))
			asphalt.set_shader_parameter("surface_detail",load(Track.Courses.ROAD_DETAIL[track.id]))
			asphalt.set_shader_parameter("detail_strength",.95)
			asphalt.set_shader_parameter("tile_scale",.16)
	return ribbon_mesh(-7.05,7.05,0.,"485664","",2.3,asphalt)

func ribbon(a:float,b:float,y:float,color:String,alternate:String="",spacing:float=2.3) -> void:
	var material:Material
	var node_name:="Ribbon"
	if color in ["92b98b","d8c397"]:
		var ground := ShaderMaterial.new()
		if color=="92b98b":
			ground.shader=preload("res://assets/shaders/meadow.gdshader")
			ground.set_shader_parameter("lawn_texture",Surface.LAWN)
		else:
			ground.shader=preload("res://assets/shaders/beach_sand.gdshader")
			ground.set_shader_parameter("sand_texture",Surface.SAND)
		material=ground
		node_name="Verge"
	else:
		var paint:=StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo=true
		paint.cull_mode=BaseMaterial3D.CULL_DISABLED
		material=paint
	var mesh:=ribbon_mesh(a,b,y,color,alternate,spacing,material)
	G.mesh(self,mesh,Vector3.ZERO,material,node_name).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func ribbon_mesh(a:float,b:float,y:float,color:String,alternate:String,spacing:float,material:Material) -> ArrayMesh:
	if b<a:
		var low:=b
		b=a
		a=low
	var mesh:=SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n:=ceili(track.length/spacing)
	for i in n:
		var s:float=track.length*i/n
		var v:float=track.length*(i+1)/n
		var p:Vector2=track.at_distance(s)
		var q:Vector2=track.at_distance(v)
		var l:Vector2=track.tangent_at(s).orthogonal()
		var m:Vector2=track.tangent_at(v).orthogonal()
		var tint:=Color(alternate if alternate!="" and i%2 else color).srgb_to_linear()
		var slices:=maxi(1,ceili(absf(b-a)/1.25))
		for j in slices:
			var left:=lerpf(a,b,float(j)/slices)
			var right:=lerpf(a,b,float(j+1)/slices)
			var quad := [p+l*left,p+l*right,q+m*right,q+m*left]
			var uv := [Vector2(float(i)*LAMPS/n,left),Vector2(float(i)*LAMPS/n,right),Vector2(float(i+1)*LAMPS/n,right),Vector2(float(i+1)*LAMPS/n,left)]
			for corner in [0,1,2,0,2,3]:
				var vertex: Vector2=quad[corner]
				mesh.set_uv(uv[corner])
				mesh.set_color(tint)
				mesh.set_normal(Vector3.UP)
				mesh.add_vertex(track.xyz(vertex,y))
	mesh.set_material(material)
	return mesh.commit()

func cliff(sign_:float) -> void:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Use the exact same stations and height as the outer turf ribbon.
	var n:=ceili(track.length/2.3)
	for i in n:
		var s:float=track.length*i/n
		var v:float=track.length*(i+1)/n
		var pa:Vector2=track.at_distance(s)+track.tangent_at(s).orthogonal()*16.*sign_
		var pb:Vector2=track.at_distance(v)+track.tangent_at(v).orthogonal()*16.*sign_
		var a:=track.xyz(pa,-.34)
		var b:=track.xyz(pb,-.34)
		var low_a:=Vector3(pa.x,-4.,pa.y)
		var low_b:=Vector3(pb.x,-4.,pb.y)
		for vertex in [a,b,low_b,a,low_b,low_a]:
			st.set_color(Color("b9a589" if i%5 else "ccae8d").srgb_to_linear())
			st.set_uv(Vector2((s if vertex==a or vertex==low_a else v)*.19,vertex.y*.19))
			st.add_vertex(vertex)
	st.generate_normals()
	var m:=StandardMaterial3D.new()
	m.albedo_texture=Surface.MOUNTAIN
	m.roughness=1.
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	G.mesh(self,st.commit(),Vector3.ZERO,m,"Bluff")

func shape(kind:String) -> Mesh:
	if shapes.has(kind):return shapes[kind]
	var mesh:Mesh
	match kind:
		"oak","birch","pine":mesh=CROWNS[["oak","birch","pine"].find(kind)]
		"lantern":mesh=FIXTURE
		"skiff":mesh=preload("res://scenes/coastal/skiff.res")
		"box":mesh=BoxMesh.new()
		"sail":
			var sail:=SurfaceTool.new()
			sail.begin(Mesh.PRIMITIVE_TRIANGLES)
			for v in [Vector3(.04,0,0),Vector3(.04,1,0),Vector3(.9,0,.10)]:sail.add_vertex(v)
			sail.generate_normals()
			mesh=sail.commit()
		"tube":
			var tube:=CylinderMesh.new()
			tube.radial_segments=12
			tube.rings=1
			tube.height=1.
			tube.bottom_radius=.5
			tube.top_radius=.5
			mesh=tube
		_:
			var ball:=SphereMesh.new()
			ball.radius=.5
			ball.height=1.
			ball.radial_segments=10
			ball.rings=4
			mesh=ball
	shapes[kind]=mesh
	return mesh

func piece(kind:String, color:String, p:Vector3, dims:Vector3, yaw:float=0.) -> void:
	add_piece(kind,color,Transform3D(Basis(Vector3.UP,yaw).scaled_local(dims),p))

func add_piece(kind:String, color:String, xform:Transform3D) -> void:
	var key:=kind+"/"+color
	if not batches.has(key):batches[key]=[]
	batches[key].append(xform)

func beam(center:Vector3, direction:Vector3, wh:Vector2, color:String) -> void:
	var orientation:=Basis.looking_at(direction.normalized(),Vector3.UP)
	add_piece("box",color,Transform3D(orientation.scaled_local(Vector3(wh.x,wh.y,direction.length())),center))

func flush_batches(staged:bool=false) -> void:
	var deadline:=Time.get_ticks_usec()+5000
	for key: String in batches:
		var data:=MultiMesh.new()
		data.transform_format=MultiMesh.TRANSFORM_3D
		data.mesh=shape(key.get_slice("/",0))
		data.instance_count=batches[key].size()
		for i in data.instance_count:data.set_instance_transform(i,batches[key][i])
		var group:=MultiMeshInstance3D.new()
		group.multimesh=data
		var kind:=key.get_slice("/",0)
		var color:=key.get_slice("/",1)
		if kind=="lantern":group.material_override=lighting.lantern
		elif color=="bark":group.material_override=Surface.bark(Color("94714d"))
		elif kind=="sail":
			var cloth:StandardMaterial3D=G.mat(color).duplicate()
			cloth.cull_mode=BaseMaterial3D.CULL_DISABLED
			group.material_override=cloth
		elif kind not in ["oak","birch","pine","skiff"]:group.material_override=G.mat(color)
		if kind in ["lantern","skiff","sail"]:group.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(group)
		if staged and Time.get_ticks_usec()>=deadline:
			await get_tree().process_frame
			deadline=Time.get_ticks_usec()+5000
	batches.clear()

func tree(at:Vector3, k:float, i:int) -> void:
	var species:=posmod(floori(i/3.),3)
	var kind: String=["oak","birch","pine"][species]
	var dims: Vector3=[Vector3(4.8,4.2,4.4),Vector3(3.7,4.6,3.4),Vector3(4.4,5.7,4.3)][species]*k
	var bounds: AABB=CROWNS[species].get_aabb()
	var crown_basis:=Basis(Vector3.UP,float(i)*2.4).scaled_local(dims/bounds.size)
	var center:=at+Vector3.UP*(2.35*k+dims.y*.5)
	add_piece(kind,"leaves",Transform3D(crown_basis,center-crown_basis*bounds.get_center()))
	piece("tube","bark",at+Vector3.UP*1.95*k,Vector3(.49,4.05,.52)*k)
	for branch in [-1.,1.]:
		var lean:=Basis(Vector3.FORWARD,branch*.55).scaled_local(Vector3(.22,2.3,.23)*k)
		add_piece("tube","bark",Transform3D(lean,at+Vector3(branch*.47,3.16,.05)*k))

func lighthouse(p:Vector2) -> void:
	var base:=G.mesh(self,preload("res://scenes/coastal/headland.res"),Vector3(p.x+5.9,-3.35,p.y+2.),null,"LanternPoint")
	var tower:=preload("res://scenes/coastal/lighthouse.tscn").instantiate()
	base.add_child(tower)
	tower.position=Vector3(-5.9,5.42,-2.)

func harbor_village(center := Vector3(-16,-2.7,-88)) -> void:
	piece("rock","c5af8c",center,Vector3(49,11,29))
	piece("rock","9fbc88",center+Vector3.UP*.8,Vector3(45,10,26))
	for i in 6:
		var x:float=(i%3-1)*8.2
		var z:=float(floori(i/3.))*5.-3.
		var pos:=center+Vector3(x,6.0-absf(x)*.05,z)
		var h:=3.+(i%2)*.9
		piece("box","e9cda7",pos+Vector3.UP*h*.5,Vector3(5.0,h,3.8))
		for side in [-1.,1.]:
			var roof:=Basis(Vector3.RIGHT,-float(side)*.49).scaled_local(Vector3(5.7,.32,2.42))
			add_piece("box","bd6853",Transform3D(roof,pos+Vector3(0,h+.41,side*1.03)))
		for dir in [-1.,1.]:
			piece("box","4c858a",pos+Vector3(dir*1.2,h*.65,1.92),Vector3(.76,1.03,.12))
	var pier:=center+Vector3(8,2.8,13)
	piece("box","ad815d",pier,Vector3(16,.42,2.8))
	for j in 5:
		piece("tube","81684f",pier+Vector3(j*3.5-7,-1,1.3),Vector3(.36,3.2,.36))

func bunting(s:float) -> void:
	var p:Vector2=track.at_distance(s)
	var t:Vector2=track.tangent_at(s)
	var across:=t.orthogonal()
	var center:=track.xyz(p,6.6)
	for dir in [-1.,1.]:
		var foot:=track.xyz(p+across*8.9*dir)
		var top:Vector3=center+Vector3(across.x,0,across.y)*8.9*dir
		piece("tube","bc9466",(foot+top)*.5,Vector3(.24,top.y-foot.y,.24))
	for i in 18:
		var u:=(i+.5)/18.
		var dip:=sin(PI*u)
		var knot:=center+Vector3(across.x,0,across.y)*(u-.5)*17.8-Vector3.UP*dip*.65
		piece("box","7a7761",knot,Vector3(.055,.055,1.05),-t.angle())
		var flag:=Basis(Vector3.UP,-t.angle()-PI*.5).scaled_local(Vector3(.66,-.85,.7))
		add_piece("sail",["dc765b","3f8f98","f9cd75","f1e3c4"][i%4],Transform3D(flag,knot))

func grandstand(s:float) -> void:
	var p:Vector2=track.at_distance(s)
	var tangent:Vector2=track.tangent_at(s)
	for row in 3:
		var at:Vector2=p+tangent.orthogonal()*(11.2+row*1.25)
		var pos:=track.xyz(at,row*.55)
		piece("box","eddebc",pos,Vector3(15.,.8,1.8),-tangent.angle())
		for j in 10:
			var viewer:=pos+Vector3(tangent.x,0,tangent.y)*(j-4.5)*1.35+Vector3.UP*.88
			piece("rock",["dd805e","457e86","e6b456"][j%3],viewer,Vector3(.62,1.,.65))
			piece("rock","fff1d8",viewer+Vector3.UP*.64,Vector3(.65,.60,.63))
	var roof:Vector2=p+tangent.orthogonal()*13.
	piece("box","368e90",track.xyz(roof,4.7),Vector3(17,.32,5.7),-tangent.angle())
	for side in [-1,1]:
		piece("box","f1d1a0",track.xyz(roof+tangent*7.4*side,2.2),Vector3(.24,5.,.24))

func start_gate() -> void:
	var p:Vector2=track.at_distance(0)
	var t:Vector2=track.tangent_at(0)
	var cross:=t.orthogonal()
	var base:=track.xyz(p)
	for dir in [-1,1]:
		var foot:=track.xyz(p+cross*8.1*dir)
		piece("box","e6a35f",Vector3(foot.x,(base.y+6+foot.y)*.5,foot.z),Vector3(.72,base.y+6-foot.y,.85),-t.angle())
	piece("box","215765",base+Vector3.UP*6.,Vector3(.85,1.65,17.1),-t.angle())
	var label:=G.text3d(self,"海 风 杯    /    "+track.title,base+Vector3.UP*6.-Vector3(t.x,0,t.y)*.45,82,Color("fff3d4"))
	label.rotation.y=atan2(-t.x,-t.y)
	label.pixel_size=.012
	label.double_sided=true

func chevrons(s:float) -> void:
	var tangent:Vector2=track.tangent_at(s)
	var bend:=signf(angle_difference(tangent.angle(),track.tangent_at(s+15.).angle()))
	if bend==0.:return
	var where:Vector2=track.at_distance(s)+tangent.orthogonal()*bend*9.7
	var pos:=track.xyz(where,1.9)
	piece("box","265964",pos,Vector3(.23,1.8,3.0),-tangent.angle())
	var chevron:=G.text3d(self,"❯❯" if bend>0 else "❮❮",pos-Vector3(tangent.x,0,tangent.y)*.14,94,Color("ffdb83"))
	chevron.rotation.y=atan2(-tangent.x,-tangent.y)
	chevron.pixel_size=.014

