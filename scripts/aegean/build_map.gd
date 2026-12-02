extends SceneTree
const L=preload("res://scripts/aegean/layout.gd")
const Island=preload("res://scripts/aegean/island.gd")
const Art=preload("res://scripts/aegean/architecture.gd")
const G=preload("res://scripts/geometry.gd")
const M=preload("res://scripts/aegean/masonry.gd")
func _initialize() -> void:build.call_deferred()
func build() -> void:
	var world:=Node3D.new();world.name="BlueCaldera";root.add_child(world)
	var env:=Environment.new();env.background_mode=Environment.BG_SKY;env.sky=Sky.new();env.sky.radiance_size=Sky.RADIANCE_SIZE_64
	var sky_m:=ShaderMaterial.new();sky_m.shader=preload("res://assets/shaders/aegean/sky.gdshader");env.sky.sky_material=sky_m
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.fog_enabled=true;env.fog_density=.00052;env.fog_sky_affect=.015;env.fog_aerial_perspective=.23
	var atmosphere:=WorldEnvironment.new();atmosphere.name="Atmosphere";atmosphere.environment=env;world.add_child(atmosphere)
	var sun:=DirectionalLight3D.new();sun.name="Sun";sun.shadow_enabled=true;sun.directional_shadow_max_distance=100.;world.add_child(sun)
	Art.group(world,"Streetlights")
	var island:=Art.group(world,"Island");var ocean:=ShaderMaterial.new();ocean.shader=preload("res://assets/shaders/aegean/sea.gdshader");island.set_meta("sea_material",ocean)
	var plane:=PlaneMesh.new();plane.size=Vector2(2400,2400);var sea:=G.mesh(island,plane,Vector3(50,-.75,0),ocean,"AegeanSea");sea.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Island.distant_shores(world);Island.countryside(world)
	var streets:=preload("res://scripts/aegean/streets.gd")
	preload("res://scripts/aegean/sacred_way.gd").build(world)
	preload("res://scripts/aegean/harbour_lane.gd").build(world)
	preload("res://scripts/aegean/hill_quarter.gd").build(world)
	streets.rim(world);streets.harbour(world);streets.steps(world);streets.terrace_lanes(world);streets.overlook(world)
	for k in 3:
		var z:float=[-21.,29.,-80.][k];var p:=Vector2(L.west(z)+4.8,z)
		if k==1:
			p=Vector2(-15.3,23.1);streets.pergola(world,p,1.27,k)
		else:streets.pergola(world,p,atan2(L.west(z+1.)-L.west(z-1.),2.),k)
	var quay:=Art.group(world,"HarbourMole",Vector3(L.dock().x+3.,.6,L.QUAY_Z));var pier:=M.new();pier.box(Vector3.ZERO,Vector3(8.,1.12,6.),"cabc9f");pier.build(quay,"CutStone")
	var floor_body:=StaticBody3D.new();floor_body.collision_layer=8;quay.add_child(floor_body);var cs:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(8.,1.12,6.);cs.shape=box;floor_body.add_child(cs)
	var light:=ShaderMaterial.new();light.shader=preload("res://assets/shaders/aegean/lamplight.gdshader");world.set_meta("lantern_material",light)
	var windows:=ShaderMaterial.new();windows.shader=preload("res://assets/shaders/aegean/window.gdshader");world.set_meta("lit_glass",windows)
	for i in L.HOUSES.size():
		var h:Array=L.HOUSES[i];Art.make(world,h,i)
		var room:=world.get_child(-1) as Node3D;var size_:Vector2=L.SIZES[h[4]]
		var quad:=QuadMesh.new();quad.size=Vector2(3.15,3.1);var pool:=G.mesh(room.get_node("Front"),quad,Vector3(-size_.x*.38,1.62,.192),light,"Lamplight");pool.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# A limited number of real, shadow-free lights make the nearby streets glow.
		if i<L.CIVIC.size():
			var lantern:=OmniLight3D.new();lantern.name="Lantern";lantern.position=Vector3(-size_.x*.38,2.38,size_.y*.5+.64);lantern.light_color=Color("ffb66c");lantern.light_energy=2.6;lantern.omni_range=5.8;lantern.omni_attenuation=1.35;lantern.distance_fade_enabled=true;lantern.distance_fade_begin=21.;lantern.distance_fade_length=7.;lantern.shadow_enabled=false;room.add_child(lantern)
		for side in ["Front","Rear","East","West"]:
			var panel:Node3D=room.get_node(side)
			M.batch_section(panel)
			if (i+["Front","Rear","East","West"].find(side))%5!=0:
				var x:float=size_.x*.5-1.3 if side=="Front" else 0.
				preload("res://scripts/aegean/evening.gd").windows(panel,x,light,windows,i)
		preload("res://scripts/aegean/evening.gd").batch_windows(room,windows,light)
		if h[0]=="chapel":preload("res://scripts/aegean/evening.gd").install_chapel(room)
		for node:GeometryInstance3D in room.get_node("Furnishing").find_children("*","GeometryInstance3D",true,false):node.visibility_range_end=26.;node.visibility_range_end_margin=2.
	var site:=Art.group(world,"AegeanBuildingSite");preload("res://scripts/building/site.gd").build_signs(site,"aegean")
	var plots:=M.new()
	for origin:Vector2 in L.LOT_ORIGINS:
		for side in [-1,1]:
			plots.box(Vector3(origin.x+12.+side*12.15,L.LOT_LEVEL+.04,origin.y+10.),Vector3(.20,.11,20.5),"baad8d")
			plots.box(Vector3(origin.x+12.,L.LOT_LEVEL+.04,origin.y+10.+side*10.15),Vector3(24.5,.11,.20),"baad8d")
	plots.build(site,"GardenBorders")
	var banks:=preload("res://scripts/aegean/terrain_cut.gd").new()
	banks.collect(world)
	Island.terrain(island,banks)
	var survey:=preload("res://scripts/aegean/navigation_bake.gd")
	if not await survey.bake(self,world):push_error("Disconnected Aegean street survey");quit(1);return
	# Embed the authored rooms individually to avoid instantiating several
	# thousand nodes on a single travel frame.
	var houses: Array[PackedScene] = []
	for room in world.get_children():
		if not room.has_meta("house_id"):continue
		own(room,room)
		var house := PackedScene.new()
		if house.pack(room)!=OK:
			push_error("Could not pack "+str(room.name));quit(1);return
		houses.append(house)
		world.remove_child(room)
		room.free()
	world.set_script(preload("res://scripts/aegean/blocks.gd"))
	world.set("houses",houses)
	own(world,world)
	var packed:=PackedScene.new();var err:=packed.pack(world)
	if err==OK:err=ResourceSaver.save(packed,"res://scenes/aegean_map.scn",ResourceSaver.FLAG_COMPRESS)
	print("AEGEAN_SCENERY_BAKED ",error_string(err));quit(err)
func own(n: Node,parent: Node) -> void:
	for child in n.get_children():child.owner=parent;own(child,parent)
