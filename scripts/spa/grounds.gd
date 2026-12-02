extends RefCounted
const Sites = preload("res://scripts/spa/sites.gd")
const G = preload("res://scripts/geometry.gd")

static func build(root: Node3D, map_id: String, visual: bool) -> void:
	var site: Dictionary = Sites.MAPS[map_id]
	var c := Sites.center(map_id)
	var dir := Sites.shore_direction(map_id)
	var land := Sites.approach(map_id)
	var length := (land-c).dot(dir)
	var terrace := Node3D.new()
	terrace.name = "Promenade"
	terrace.position = c
	terrace.rotation.y = atan2(dir.x,dir.z)
	root.add_child(terrace)
	slab(terrace,Vector3(0,-.24,0),Vector3(40.8,.48,40.8))
	slab(terrace,Vector3(0,-.19,22.94),Vector3(9.6,.38,5.12))
	var rise := land.y-c.y
	var span := length-Sites.PORCH_END
	var slope := -atan2(rise,span)
	var bridge_basis:=Basis(Vector3.RIGHT,slope)
	var mid := Vector3(0,rise*.5,(length+Sites.PORCH_END)*.5)-bridge_basis.y*.12
	var bridge_size := Vector3(Sites.BRIDGE_WIDTH,.24,Vector2(span,rise).length())
	slab(terrace,mid,bridge_size+Vector3.BACK*.04).rotation.x=slope
	# Rails sit outside the editable footprint. They have the same gaps in
	# rendered and server physics, including the widened entry landing.
	var rails := [
		[Vector2(-20.42,-20.42),Vector2(20.42,-20.42)],
		[Vector2(-20.42,-20.42),Vector2(-20.42,20.42)],
		[Vector2(20.42,-20.42),Vector2(20.42,20.42)],
		[Vector2(-20.42,20.42),Vector2(-4.8,20.42)],
		[Vector2(4.8,20.42),Vector2(20.42,20.42)],
		[Vector2(-4.8,20.42),Vector2(-4.8,25.4)],[Vector2(4.8,20.42),Vector2(4.8,25.4)],
		[Vector2(-4.8,25.4),Vector2(-2.27,25.4)],[Vector2(2.27,25.4),Vector2(4.8,25.4)],
		[Vector2(-2.27,25.4),Vector2(-2.27,length-.8)],[Vector2(2.27,25.4),Vector2(2.27,length-.8)]
	]
	var post_transforms: Array[Transform3D] = []
	var light_transforms: Array[Transform3D] = []
	var posts_seen:Dictionary={}
	var lights_seen:Dictionary={}
	for line: Array in rails:
		var a := Vector3(line[0].x,0,line[0].y)
		var b := Vector3(line[1].x,0,line[1].y)
		a.y=rise*clampf((a.z-Sites.PORCH_END)/span,0.,1.)
		b.y=rise*clampf((b.z-Sites.PORCH_END)/span,0.,1.)
		var along := (b-a).normalized()
		var basis := Basis(Vector3.UP,atan2(along.x,along.z))*Basis(Vector3.RIGHT,-asin(along.y))
		var bar := (a+b)*.5
		var size_ := Vector3(.15,.82,a.distance_to(b))
		var body := G.solid_box(terrace,bar+Vector3.UP*.38,size_,"Balustrade")
		body.basis=basis
		if not visual:continue
		for h:float in [.33,.83]:
			var rail := G.box(terrace,bar+Vector3.UP*h,Vector3(.12,.095,size_.z-.14),G.mat(site.trim))
			rail.basis=basis
		var n := maxi(1,ceili(size_.z/2.9))
		for j in range(n+1):
			var at := a.lerp(b,float(j)/n)
			var key:=Vector2i(roundi(at.x*100.),roundi(at.z*100.))
			if not posts_seen.has(key):
				add_box_transform(post_transforms,at+Vector3.UP*.47,Vector3(.145,.94,.145))
				posts_seen[key]=true
			if j%3==0 and size_.z>5. and not lights_seen.has(key):
				add_box_transform(light_transforms,at+Vector3.UP*.99,Vector3(.18,.17,.18))
				lights_seen[key]=true
	if not visual:return
	var paving := ShaderMaterial.new()
	paving.shader=preload("res://assets/shaders/spa_paving.gdshader")
	paving.set_shader_parameter("limestone",Color(site.stone))
	paving.set_shader_parameter("grout",Color(site.stone).darkened(.18))
	paving.set_shader_parameter("border",Color(site.trim))
	var tile_sizes:Dictionary={"city":Vector2(1.9,.95),"valley":Vector2(2.45,1.35),"icefield":Vector2(2.75,1.38),"jade":Vector2(1.65,.87),"aegean":Vector2(2.35,1.20)}
	paving.set_shader_parameter("tile_metres",tile_sizes[map_id])
	paving.set_shader_parameter("stone_map",preload("res://assets/terrain/village_stone_paving_v1.png"))
	G.box(terrace,Vector3(0,-.145,0),Vector3(40.8,.29,40.8),paving,"TerracePaving")
	G.box(terrace,Vector3(0,-.15,22.95),Vector3(9.6,.30,5.10),paving,"WelcomeLanding")
	var timber_path:=map_id in ["city","valley"]
	G.box(terrace,mid,bridge_size,G.mat(site.wood) if timber_path else paving,"Walkway").rotation.x=slope
	if timber_path:
		var cross_ties: Array[Transform3D] = []
		for i in range(ceili(span/.32)):
			var z := Sites.PORCH_END+i*.32+.13
			var top:=Vector3(0,rise*(z-Sites.PORCH_END)/span,z)
			cross_ties.append(Transform3D(bridge_basis.scaled_local(Vector3(Sites.BRIDGE_WIDTH-.06,.013,.018)),top+bridge_basis.y*.01))
		batch_boxes(terrace,cross_ties,G.mat(Color(site.wood).darkened(.22).to_html(false)),"BoardJoints")
	batch_boxes(terrace,post_transforms,G.mat(site.wood),"CedarPosts")
	batch_boxes(terrace,light_transforms,G.mat("f2c582",.65,.5),"LanternCaps")
	if map_id=="city":
		var pilings: Array[Transform3D] = []
		for x in [-18.,-10.,0.,10.,18.]:
			for z in [-18.,-10.,0.,10.,18.]:
				add_box_transform(pilings,Vector3(x,-2.35,z),Vector3(.52,4.5,.52))
		for z in range(22,ceili(length),4):
			for x:float in [-1.8,1.8]:add_box_transform(pilings,Vector3(x,-2.35,z),Vector3(.27,4.5,.27))
		batch_boxes(terrace,pilings,G.mat("675d50"),"PierSupports")
	else:
		# The inland baths stand on a stone plinth. Its upper edge
		# stops under the paving so the two finishes never compete at a seam.
		G.box(terrace,Vector3(0,-1.56,0),Vector3(40.64,2.64,40.64),G.mat(Color(site.stone).darkened(.18).to_html(false)),"GardenFoundation")
		var base_size:=Vector3(bridge_size.x-.18,.96,bridge_size.z-.10)
		var bank:=G.box(terrace,mid-bridge_basis.y*(bridge_size.y*.5+.475),base_size,G.mat(Color(site.stone).darkened(.22).to_html(false)),"PathFoundation")
		bank.rotation.x=slope
	shore_gardens(terrace,map_id)
	var frame := G.mat(site.trim)
	for x in [-20.22,20.22]:
		G.box(terrace,Vector3(x,-.28,0),Vector3(.44,.46,40.8),frame)
	for z in [-20.22,20.22]:
		G.box(terrace,Vector3(0,-.29,z),Vector3(40.6,.44,.44),frame)
	var sign_pos := Vector3(2.35,-.01+rise,length-.95)
	G.box(terrace,sign_pos+Vector3.UP*.79,Vector3(.15,1.58,.15),G.mat(site.wood))
	G.box(terrace,sign_pos+Vector3.UP*1.48,Vector3(2.1,.59,.14),frame)
	var letters := G.text3d(terrace,"露天温泉",sign_pos+Vector3(0,1.48,.085),29,Color("ffefca"))
	letters.pixel_size=.009
	letters.double_sided=false
	letters.visibility_range_end=29.

## Small rocky plantings outside the rail make the water's edge local to the island.
## They leave the entire buildable square and its entrance clear.
static func shore_gardens(terrace:Node3D,map_id:String) -> void:
	const Art=preload("res://scripts/spa/art_mesh.gd")
	var palette:Array={
		"city":["a69e89","9f967f","6e8b65","eab995"],
		"valley":["80816a","9c9674","67835a","aec095"],
		"icefield":["758795","97a5ac","97b1a4","e1eaeb"],
		"jade":["918276","a0927c","778361","d39c99"],
		"aegean":["cbb590","dbc6a6","82916c","c98db5"]
	}[map_id]
	var shapes:=Art.new()
	var rng:=RandomNumberGenerator.new()
	rng.seed=map_id.hash()
	for bank:Vector2 in [Vector2(-22,-17),Vector2(-15,-22),Vector2(16,-22),Vector2(22,-14),Vector2(22,15),Vector2(-22,15)]:
		var normal:=Vector2(signf(bank.x),0) if absf(bank.x)>absf(bank.y) else Vector2(0,signf(bank.y))
		var tangent:=normal.orthogonal()
		for i in 6:
			var point:=bank+tangent*(i-2.5)*rng.randf_range(.8,1.35)+normal*rng.randf_range(.65,1.4)
			var pos:=Vector3(point.x,-.68+rng.randf_range(-.24,.16),point.y)
			var length_:=rng.randf_range(1.27,2.15)
			var height:=rng.randf_range(.88,1.32)
			var width:=rng.randf_range(.95,1.39)
			shapes.use(Art.Finish.STONE)
			shapes.ellipsoid(pos,Vector3(length_,height,width),palette[i%2],10,5)
			if map_id=="icefield":
				shapes.ellipsoid(pos+Vector3.UP*height*.82,Vector3(length_*.77,height*.27,width*.78),palette[3],10,4)
			elif i%2==0:
				shapes.use(Art.Finish.LEAF)
				var tuft:=pos+Vector3.UP*(height*.94)
				for j in 7:
					var angle:=j*TAU/7.+rng.randf_range(-.18,.18)
					var tip:=tuft+Vector3(cos(angle)*.36,rng.randf_range(.34,.72),sin(angle)*.36)
					shapes.leaf(tuft,tip,.075,.12,palette[2])
					if j%3==0 and map_id in ["city","jade","aegean"]:
						shapes.ellipsoid(tip,Vector3(.12,.07,.095),palette[3],7,3)
	var ledges:=MeshInstance3D.new()
	ledges.name="ShorePlantings";ledges.mesh=shapes.mesh_resource()
	ledges.visibility_range_end=155.
	terrace.add_child(ledges)

static func slab(parent: Node3D, pos: Vector3, size_: Vector3) -> StaticBody3D:
	var body := G.solid_box(parent,pos,size_,"WalkableDeck")
	body.collision_layer=8
	body.collision_mask=0
	return body

static func add_box_transform(list:Array[Transform3D],pos:Vector3,size_:Vector3) -> void:
	list.append(Transform3D(Basis.from_scale(size_),pos))

static func batch_boxes(parent:Node3D, transforms:Array[Transform3D], material:Material, label:String) -> void:
	if transforms.is_empty():return
	var multi:=MultiMesh.new()
	multi.transform_format=MultiMesh.TRANSFORM_3D
	multi.mesh=BoxMesh.new()
	multi.instance_count=transforms.size()
	for i in transforms.size():multi.set_instance_transform(i,transforms[i])
	var node:=MultiMeshInstance3D.new()
	node.name=label
	node.multimesh=multi
	node.material_override=material
	node.visibility_range_end=175.
	parent.add_child(node)
