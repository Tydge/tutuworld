extends RefCounted
const G=preload("res://scripts/geometry.gd")
const Layout=preload("res://scripts/valley/valley_layout.gd")
const UI=preload("res://scripts/ui/ui_kit.gd")
const Routes=preload("res://scripts/services/map_routes.gd")
static func attach(city: Node3D) -> void:
	var dock:=Routes.dock(city.map_id)
	var height_: float=preload("res://scripts/icefield/icefield_layout.gd").DOCK_HEIGHT if city.map_id=="icefield" else .1
	if city.map_id=="aegean":height_=1.15
	if city.map_id=="jade":height_=2.05
	city.targets["boat"]={"kind":"boat","position":Vector3(dock.x,height_,dock.y),"radius":3.1}
	var boat:=Node3D.new();boat.name="TravelBoat";city.scenery.add_child(boat)
	boat.position=Vector3(16.3,-1.25,50) if city.map_id=="city" else Vector3(dock.x+4.3,Layout.water_level(dock.y+1.)-.12,dock.y+1.)
	if city.map_id=="icefield":boat.position=Vector3(-92.,-.4,121.)
	if city.map_id=="jade":boat.position=Vector3(4.25,-.38,209)
	if city.map_id=="aegean":boat.position=Vector3(dock.x-2.2,-.5,dock.y)
	if city.map_id=="valley": boat.rotation.y=.08
	var wood:=G.mat("c29b65");var trim:=G.mat("eee0ba")
	if city.map_id=="jade":
		preload("res://scripts/jade/sampan.gd").make(boat)
	else:
		var hull:=G.ball(boat,Vector3(0,.15,0),Vector3(1.05,.38,2.1),G.mat("598e88"),"Hull")
		G.ball(boat,Vector3(0,.37,0),Vector3(.91,.13,1.87),G.mat("6c6b50"),"Inside")
		for z in [-1.,0.,1.]: G.box(boat,Vector3(0,.47,z),Vector3(1.75,.12,.24),wood)
		for x in [-.82,.82]: G.capsule(boat,Vector3(x,.48,-1.3),Vector3(x,.48,1.3),.055,trim)
		G.capsule(boat,Vector3(-.8,.65,-.6),Vector3(1.3,.65,1.3),.035,wood)
		G.ball(boat,Vector3(1.3,.65,1.3),Vector3(.18,.045,.45),wood)
		var life_ring:=TorusMesh.new();life_ring.inner_radius=.23;life_ring.outer_radius=.36
		var ring:=G.mesh(boat,life_ring,Vector3(.98,.3,.25),trim,"LifeRing");ring.rotation.z=PI*.5
	var sign:=Node3D.new();sign.name="BoatSign";city.scenery.add_child(sign);sign.position=Vector3(dock.x+1.6,height_,dock.y-1);sign.rotation.y=PI
	G.capsule(sign,Vector3.ZERO,Vector3(0,1.65,0),.045,wood)
	G.box(sign,Vector3(0,1.30,0),Vector3(1.8,.64,.12),G.mat("e8d5a4"))
	G.text3d(sign,"回城 · 免费" if city.map_id!="city" else "山谷 · 冰原 · 玉京 · 蓝穹\n船票 10",Vector3(0,1.3,.075),20,Color("426d63"))
	preload("res://scripts/city/prop_collisions.gd").cylinder(sign,"SignCollision",Vector3(0,.7,0),.15,1.4)
	preload("res://scripts/city/prop_collisions.gd").box(sign,"SignBoardCollision",Vector3(0,1.3,0),Vector3(1.8,.64,.16))
static func load_crossing_scene(tree: SceneTree, path: String) -> PackedScene:
	if ResourceLoader.load_threaded_request(path,"PackedScene") != OK:
		return null
	while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await tree.process_frame
	# Godot retains failed requests too. Collect the result so the next sailing can retry.
	return ResourceLoader.load_threaded_get(path) as PackedScene

static func go(city: Node3D,destination: String="") -> void:
	if city.preparing or not city.session.job().is_empty(): return
	if destination=="":
		if city.map_id=="city":city.hud.open_panel("travel");return
		destination="city"
	if not Routes.allowed(city.map_id,destination):return
	var session: Node=city.session
	if city.map_id=="city" and session.state().coins<10: city.hud.notify("船票需要 10 贝壳币。");return
	city.preparing=true;city.paused=true;city.bunny.can_move=false;city.bunny.velocity=Vector3.ZERO
	session.set_player_position(city.bunny.position);session.active=false
	var tree:=city.get_tree()
	var cover:=CanvasLayer.new();cover.name="FerryCrossing";cover.layer=100;tree.root.add_child(cover)
	var veil:=ColorRect.new();veil.color=Color("f5f0df");cover.add_child(veil);veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var label:=UI.label("小船收帆，蓝穹港到了…" if destination=="aegean" else "河灯映着宫阙，玉京城到了…" if destination=="jade" else "穿过薄雾，冰原岛快到啦…" if destination=="icefield" else ("小船摇呀摇，山谷快到啦…" if destination=="valley" else "顺着海风，回家啦…"),27,UI.GREEN)
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	veil.add_child(label);label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await city.get_tree().process_frame
	var crossing_caldera: bool = city.map_id=="aegean" or destination=="aegean"
	var prior_layers: int=city.camera.cull_mask
	if crossing_caldera:city.camera.cull_mask=0
	var path := Routes.scenery(destination)
	var scene_path := Routes.scene(destination)
	var files: Array[String]=[path,scene_path]
	var prepared: Dictionary={}
	for file in files:
		var resource := await load_crossing_scene(tree,file)
		if resource == null:
			city.camera.cull_mask=prior_layers
			cover.queue_free();city.preparing=false;city.paused=false;city.bunny.can_move=true;session.active=true
			push_error("Ferry could not load "+file)
			var advice := "请重新导入工程资源后再试。" if OS.has_feature("editor") else "请检查客户端游戏资源后再试。"
			city.hud.notify("未能加载"+Routes.title(destination)+"，本次航行未扣费。"+advice)
			return
		prepared[file]=resource
	var result: Dictionary
	if session.is_online():result=await session.request_online("travel",{"destination":destination})
	else:result=session.dispatch("travel",{"destination":destination})
	if not result.ok:
		city.camera.cull_mask=prior_layers
		cover.queue_free();city.preparing=false;city.paused=false;city.bunny.can_move=true;session.active=true
		city.hud.notify(result.get("message","船未启航，请重新购票。"));return
	if crossing_caldera:
		label.text="渡船即将靠岸 · "+Routes.title(destination)
		city.navigation.stop_for_departure()
		city.process_mode=Node.PROCESS_MODE_DISABLED
		await tree.process_frame
		await preload("res://scripts/city/scene_departure.gd").dispose(city,true)
	session.set_meta("preloaded_map",prepared[path])
	tree.change_scene_to_packed.call_deferred(prepared[scene_path])
	await tree.scene_changed
	cover.layer=89
	var arrived:=tree.current_scene
	while is_instance_valid(arrived) and arrived.is_inside_tree() and arrived.preparing:await tree.process_frame
	cover.queue_free()
