extends RefCounted
const C = preload("res://scripts/spa/catalog.gd")
const A = preload("res://scripts/spa/art_mesh.gd")
const Pools = preload("res://scripts/spa/pools.gd")
const Facilities = preload("res://scripts/spa/facilities.gd")
const Garden = preload("res://scripts/spa/garden_art.gd")
const G = preload("res://scripts/geometry.gd")
static var meshes := {}
static var water_materials := {}
static var vapor_materials: Dictionary = {}
static var pool_vapor: ShaderMaterial
static var bathing_rings: PlaneMesh
static var floating_finish: ShaderMaterial
static var stream_material: ShaderMaterial

static func part(parent: Node3D,id: String,shape: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = id
	node.mesh = shape
	parent.add_child(node)
	return node

static func body_mesh(id: String) -> ArrayMesh:
	if not meshes.has(id):
		if C.ITEMS[id].group == "pool":
			meshes[id] = Pools.shell(id)
		else:
			var m := A.new()
			if C.ITEMS[id].group == "facility":
				Facilities.fixed(id,m)
			else:
				Garden.fixed(id,m)
			meshes[id] = m.mesh_resource()
	return meshes[id]

static func water_material(water: String) -> ShaderMaterial:
	if not water_materials.has(water):
		var mat := ShaderMaterial.new()
		mat.shader=preload("res://assets/shaders/spa/spring_water.gdshader")
		mat.set_shader_parameter("ripple_normals",preload("res://assets/terrain/water_ripple_normals_v1.png"))
		mat.set_shader_parameter("deep",Color(C.WATERS[water].color))
		mat.set_shader_parameter("shore",Color(C.WATERS[water].edge))
		mat.set_shader_parameter("spring_kind",C.WATERS.keys().find(water))
		mat.set_shader_parameter("opacity",{"clear":.62,"milk":.91,"soda":.66}.get(water,.76))
		mat.set_shader_parameter("absorption",{"clear":.25,"milk":3.3,"soda":.86}.get(water,2.2))
		water_materials[water]=mat
	return water_materials[water]

static func add_steam(parent: Node3D,p: Vector3,size_: Vector2,phase: float=0.) -> MeshInstance3D:
	if not vapor_materials.has(phase):
		var material:=ShaderMaterial.new()
		material.shader=preload("res://assets/shaders/spa/steam.gdshader")
		material.set_shader_parameter("phase",phase)
		vapor_materials[phase]=material
	var key: String = "vapor_%s" % size_
	if not meshes.has(key):
		var q := QuadMesh.new()
		q.size=size_
		meshes[key]=q
	var node:=part(parent,"ThermalMist",meshes[key])
	node.position = p+Vector3.UP*size_.y*.5
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end=37.
	node.material_override=vapor_materials[phase]
	return node

static func garnish(id: String, water: String) -> ArrayMesh:
	var key:=id+"_"+water
	if meshes.has(key):
		return meshes[key]
	var m:=A.new()
	var radius: Vector2 = C.ITEMS[id]["size"]*.5
	var rng:=RandomNumberGenerator.new()
	rng.seed=573781+water.hash()%1050
	var h:=C.surface_height(id)
	for i in 28:
		var point:=Vector2(rng.randf_range(-.72,.72)*radius.x,rng.randf_range(-.72,.66)*radius.y-.29)
		if not C.pool_contains(id,point):continue
		var p:=Vector3(point.x,h+.028,point.y)
		var angle:=rng.randf()*TAU
		var along:=Vector3(cos(angle),0,sin(angle))
		if water=="yuzu":
			if i%3!=0:continue
			var r:=rng.randf_range(.112,.155)
			m.use(A.Finish.GLAZE);m.ellipsoid(p,Vector3(r,r*.89,r),["e5b545","eac34f","d5a644"][i%3],14,6)
			m.use(A.Finish.LEAF);m.leaf(p+Vector3.UP*r*.85,p+along*.13+Vector3.UP*(r+.055),.036,.014,"7c985c")
		elif water=="sakura":
			m.use(A.Finish.LEAF)
			var count:=5 if i%4==0 else 2
			for j in count:
				var a:=angle+j*TAU/5.
				m.leaf(p,p+Vector3(cos(a)*.128,.013,sin(a)*.128),.044,.018,["f1c6ca","e2a4ae","eec6be"][(i+j)%3])
		elif water=="herbal":
			m.use(A.Finish.LEAF)
			m.rod(p,p+along*.19,.009,"738859",-1,5)
			for j in 4:
				var d:=along.rotated(Vector3.UP,(-.67 if j%2==0 else .67))
				m.leaf(p+along*.04*j,p+along*.04*j+d*.16+Vector3.UP*.017,.040,.012,"92a660")
		elif water=="lavender":
			if i%2:continue
			m.use(A.Finish.LEAF)
			m.rod(p,p+along*.25,.011,"829872",-1,6)
			for j in 5:
				m.ellipsoid(p+along*(.08+j*.036)+Vector3.UP*.013,Vector3(.036,.028,.038),["a486ad","917fa6","ae9dbc"][j%3],7,3)
	var shape:=m.mesh_resource()
	meshes[key]=shape
	return shape

static func make(id: String, water: String="clear", temperature: String="") -> Node3D:
	var model:=Node3D.new()
	model.name="Spa_"+id
	model.set_meta("spa_kind",id)
	if not C.ITEMS.has(id):return model
	part(model,"Craftwork",body_mesh(id))
	if C.ITEMS[id].group=="pool":
		if not C.WATERS.has(water):water="clear"
		if temperature not in ["hot", "cold"]:
			temperature = C.default_temperature(water)
		model.set_meta("water",water)
		model.set_meta("temperature",temperature)
		var water_key:=id+"_water_mesh"
		if not meshes.has(water_key):meshes[water_key]=Pools.water_mesh(id)
		var surface:=part(model,"Water",meshes[water_key])
		surface.material_override=water_material(water)
		surface.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if id!="pool_marble":
			var source_key:=id+"_inlet"
			if not meshes.has(source_key):meshes[source_key]=Pools.source_stream(id)
			add_flow(model,"SpringInlet",meshes[source_key])
		if temperature == "hot":
			var steam_key := id + "_steam"
			if not meshes.has(steam_key): meshes[steam_key] = Pools.steam_mesh(id)
			if pool_vapor == null:
				pool_vapor = ShaderMaterial.new()
				pool_vapor.shader = preload("res://assets/shaders/spa/pool_steam.gdshader")
			var steam := part(model, "ThermalMist", meshes[steam_key])
			steam.material_override = pool_vapor
			steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			steam.visibility_range_end = 42.0
		if water in ["yuzu","sakura","herbal","lavender"]:
			var floating:=part(model,"Floating",garnish(id,water))
			if floating_finish==null:
				floating_finish=floating.get_active_material(0).duplicate() as ShaderMaterial
				floating_finish.set_shader_parameter("float_motion",1.)
			floating.material_override=floating_finish
			floating.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif C.ITEMS[id].group=="facility":
		add_work_parts(model,id)
	elif id=="tip_box":
		if not meshes.has("shell_tips"):
			var coin_mesh:=A.new()
			coin_mesh.use(A.Finish.GLAZE)
			for j in 8:
				var angle:=j*2.4
				var pos:=Vector3(cos(angle)*(.12+j*.017),1.092+(j%3)*.018,.17+sin(angle)*.11)
				coin_mesh.ellipsoid(pos,Vector3(.074,.029,.051),["e7c584","f0dcb2","eab69c"][j%3],10,4)
			meshes["shell_tips"]=coin_mesh.mesh_resource()
		part(model,"ShellTips",meshes["shell_tips"]).visible=false
		sign_text(model,"小费箱",Vector3(0,.55,.501),13,Color("f0dfb9"))
	elif id=="entrance":
		var nameplate:=sign_text(model,"露天温泉",Vector3(0,4.06,.655),27,Color("fff0cb"))
		nameplate.name="VenueSign"
	return model

static func sign_text(model:Node3D,words:String,position_:Vector3,size_:int,ink:Color) -> Label3D:
	var plate:=G.text3d(model,words,position_,size_,ink)
	plate.double_sided=false
	plate.visibility_range_end=27.
	plate.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return plate

static func add_flow(parent:Node3D,label:String,shape:Mesh) -> void:
	if stream_material==null:
		stream_material=ShaderMaterial.new()
		stream_material.shader=preload("res://assets/shaders/spa/pour.gdshader")
	var flow:=part(parent,label,shape)
	flow.material_override=stream_material
	flow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func add_work_parts(model: Node3D,id: String) -> void:
	var effects:=Node3D.new()
	effects.name="InUse"; effects.visible=false;model.add_child(effects)
	match id:
		"sauna":add_steam(effects,Vector3(1.55,.79,.46),Vector2(.80,1.22))
		"steam":add_steam(effects,Vector3(0,1.13,-.17),Vector2(.72,1.12))
		"tea":add_steam(effects,Vector3(-.26,1.32,-.15),Vector2(.55,.75))
		"footbath":add_steam(effects,Vector3(0,.32,.49),Vector2(.73,.61))
		"massage":
			var pad:=G.ball(effects,Vector3(.67,1.095,.33),Vector3(.072,.022,.064),G.mat("9ee3be",.4,1.3),"MassageLight")
			pad.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if id in ["shower","waterfall","bucket","scrub"]:
		var key:=id+"_stream"
		if not meshes.has(key):
			var m:=A.new();Facilities.water_stream(id,m);meshes[key]=m.mesh_resource()
		add_flow(effects,"Flow",meshes[key])
	if id in ["bucket","vending"]:
		var key:=id+"_moving"
		if not meshes.has(key):
			var m:=A.new();Facilities.moving(id,m);meshes[key]=m.mesh_resource()
		var moving:=part(model,"Moving",meshes[key])
		moving.position=Vector3(0,4.0,-.06) if id=="bucket" else Vector3(0,.40,.54)
		moving.visible=id=="bucket"
	if id=="vending":sign_text(model,"温 泉 牛 乳",Vector3(-.12,2.19,.47),13,Color("465b59"))

static func set_active(model: Node3D, active: bool) -> void:
	if model.get_meta("spa_active",false)==active:return
	model.set_meta("spa_active",active)
	var effects:=model.get_node_or_null("InUse") as Node3D
	if effects!=null:effects.visible=active
	var moving:=model.get_node_or_null("Moving") as Node3D
	if moving==null:return
	var bucket: bool = model.get_meta("spa_kind","")=="bucket"
	if not bucket:moving.visible=active
	var old:Tween=model.get_meta("working_tween",null) as Tween if model.has_meta("working_tween") else null
	if old:old.kill();model.remove_meta("working_tween")
	if not bucket and not active:return
	if moving.is_inside_tree():
		var track:=moving.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		model.set_meta("working_tween",track)
		if bucket:
			track.tween_property(moving,"rotation:x",1.11 if active else 0.,.38)
		elif active:
			moving.position.y=.56
			track.tween_property(moving,"position:y",.33,.27)
	else:
		moving.rotation.x=1.11 if bucket and active else 0.

static func set_tips(model: Node3D,count:int) -> void:
	var coins:=model.get_node_or_null("ShellTips") as Node3D
	if coins!=null:
		coins.visible=count>0
		coins.scale=Vector3.ONE*(.88+minf(count,30)*.006)
		coins.position.y=1.092*(1.-coins.scale.y)

static func splash(model: Node3D,local_point: Vector2,running:bool=true) -> void:
	var surface:=model.get_node_or_null("Water") as MeshInstance3D
	if surface==null or not surface.is_inside_tree():return
	var old:Tween=surface.get_meta("surface_tween",null) as Tween if surface.has_meta("surface_tween") else null
	if old:old.kill()
	surface.set_instance_shader_parameter("splash_center",local_point)
	surface.set_instance_shader_parameter("splash_strength",1. if running else .48)
	var wave:=surface.create_tween()
	surface.set_meta("surface_tween",wave)
	wave.tween_method(func(age:float):surface.set_instance_shader_parameter("splash_phase",age),0.,1.,.84)

static func bather_ripples() -> MeshInstance3D:
	if bathing_rings == null:
		var finish := ShaderMaterial.new()
		finish.shader = preload("res://assets/shaders/spa/bathing_ripples.gdshader")
		finish.render_priority = 1
		bathing_rings = PlaneMesh.new()
		bathing_rings.size = Vector2(1.74, 1.74)
		bathing_rings.material = finish
	var ring := MeshInstance3D.new()
	ring.name = "BathRipples"
	ring.mesh = bathing_rings
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.visibility_range_end = 26.0
	return ring

static func towel(species: String="bunny") -> Node3D:
	var n:=Node3D.new();n.name="SpaTowel"
	if not meshes.has("spa_washcloth"):
		var cloth:=A.new()
		cloth.use(A.Finish.CLOTH)
		cloth.bevel(Vector3(0,.0,0),Vector3(.66,.083,.43),.052,"e0d9bf")
		cloth.bevel(Vector3(.008,.052,.009),Vector3(.647,.069,.415),.051,"f3ecda")
		cloth.bevel(Vector3(.006,.091,.018),Vector3(.61,.045,.39),.043,"fff6df")
		for x in [-.223,-.191]:
			cloth.bevel(Vector3(x,.115,.014),Vector3(.021,.007,.34),.006,"8ca9ad")
		for i in 15:
			cloth.rod(Vector3(-.27+i*.037,.024,.213),Vector3(-.27+i*.037,.009,.235),.006,"eee6ce",-1,5)
		meshes["spa_washcloth"]=cloth.mesh_resource()
	part(n,"FoldedTerry",meshes["spa_washcloth"])
	match species:
		"panda":n.position=Vector3(0,.596,.12)
		"cat","cat_teacher":n.position=Vector3(0,.55,.105)
		_:n.position=Vector3(.01,.716,.16)
	n.rotation.x=.13
	n.rotation.y=.14
	return n

static func drink(kind: String="milk") -> Node3D:
	var n:=Node3D.new();n.name="SpaDrink"
	var key:="drink_"+kind
	if not meshes.has(key):
		var m:=A.new()
		if kind=="tea":
			Facilities.bowl(m,Vector3(0,-.062,0),.137,.17,"b2b9a2")
			m.use(A.Finish.GLAZE);m.ellipsoid(Vector3(0,.06,0),Vector3(.115,.007,.115),"9a955a",12,3)
		else:
			Facilities.milk_bottle(m,Vector3(0,-.11,0),.33)
		meshes[key]=m.mesh_resource()
	part(n,"Vessel",meshes[key])
	return n

static func add_collision(parent: Node3D,id: String) -> void:
	preload("res://scripts/spa/prop_collisions.gd").attach(parent,id)
