extends RefCounted
const Sites=preload("res://scripts/spa/sites.gd")
const Catalog=preload("res://scripts/spa/catalog.gd")
const BathCheck=preload("res://tests/fixtures/spa_bathing_evidence.gd")
const DIFFERENCE_LAYER:=1<<18

func run(qa:SceneTree) -> void:
	var game:Node3D=qa.game;var session:Node=qa.session;var map_id:String=qa.map_id
	var old:Dictionary=session.spa_site(map_id).elements[0].duplicate(true)
	# A profile written by 22 has no temperature. Keep its existing pool ID, type, and water.
	old.erase("temperature");old.x=-4.;old.z=0.;old.rot=0
	var neighbour:=old.duplicate();neighbour.id="paired_pool";neighbour.x=4.;neighbour.temperature="hot"
	await qa.place_player(Sites.outside(map_id))
	var begin:Dictionary=await session.spa_request("spa_begin");if not qa.check(begin.get("ok",false),"通过公用温泉建设事务布置双池"):return
	var saved:Dictionary=await session.spa_request("spa_finish",{"lease":begin.lease,"revision":begin.revision,"elements":[old,neighbour]})
	if not qa.check(saved.get("ok",false),"已购旧池与一座同池形、同水质的热池并排发布"):return
	var wallet:int=session.state().coins
	await qa.key(KEY_E)
	var build:Button=await qa.menu_button("SpaBegin")
	if not qa.check(is_instance_valid(build),"玩家可以从入口再次编辑已买的池"):return
	await qa.click_control(build)
	var editor:Node=game.spa.editor
	for i in 30:await qa.physics_frame
	var aim:=Sites.center(map_id)+Vector3(old.x,0,old.z)
	await qa.click_point(qa.root.get_final_transform()*game.camera.unproject_position(aim))
	if not qa.check(editor.selected==old.id,"从编辑视角点中已有的池而非新增草稿"):return
	var cold:Button=editor.ui.find_child("TemperatureCold",true,false);var hot:Button=editor.ui.find_child("TemperatureHot",true,false)
	if not qa.check(is_instance_valid(cold) and is_instance_valid(hot) and cold.is_visible_in_tree() and hot.is_visible_in_tree(),"已建池显示冷热两颗真实按钮"):return
	for temperature:String in ["cold","hot","cold"]:
		await qa.click_control(hot if temperature=="hot" else cold)
		for i in 5:await qa.process_frame
		var mist_count:=BathCheck.steam_meshes(editor.placed[old.id]).size()
		if not qa.check(editor.selected_row().get("temperature","")==temperature and (mist_count>0)==(temperature=="hot"),"点"+temperature+"立即改变草稿水温及预览水汽"):return
		qa.check(session.state().coins==wallet,"调整水温草稿不扣钱")
	await qa.click_control(editor.ui.find_child("SpaPublish",true,false))
	var due:=Time.get_ticks_msec()+6000
	while Time.get_ticks_msec()<due and (editor.active or not game.spa.models.has(old.id) or game.spa.rows[old.id].get("temperature","")!="cold"):await qa.process_frame
	if not qa.check(not editor.active and session.state().coins==wallet,"发布旧池改温完成且原钱包不变"):return
	var hot_id:String=neighbour.id;var cold_id:String=old.id
	if not qa.check(game.spa.models.has(hot_id) and game.spa.models.has(cold_id),"两座并排同水质池都已呈现在真实庭院"):return
	var warm:Node3D=game.spa.models[hot_id];var cool:Node3D=game.spa.models[cold_id]
	qa.check(BathCheck.steam_meshes(warm).size()>0 and BathCheck.steam_meshes(cool).is_empty(),"发布的热池有水汽，冷池全部去汽")
	qa.check(BathCheck.ripple_shader(warm) and BathCheck.ripple_shader(cool),"同一种水在两池均保留真实动态水纹材质")
	var cam:=Camera3D.new();game.add_child(cam);cam.current=true
	var center:=Sites.center(map_id);cam.position=center+Vector3(2.5,6.7,11.);cam.look_at(center+Vector3.UP*.8);cam.fov=53.
	await qa.shot("same-water-hot-and-cold")
	cam.queue_free();game.camera.current=true
	var pool_row:Dictionary=game.spa.rows[hot_id];var posed:=Sites.from_row(map_id,pool_row)
	await qa.place_player(posed*Vector3(0,.12,-.10));await qa.key(KEY_E)
	if not qa.check(await qa.wait_for_use(pool_row),"玩家能在有明显热汽的并排热池落座"):return
	for i in 24:await qa.physics_frame
	var results:Dictionary={}
	results.hot=await picture_difference(qa,game,warm,game.bunny,posed)
	results.cold=await picture_difference(qa,game,cool,null,Sites.from_row(map_id,old))
	print("SPA_TEMPERATURE_PIXELS ",JSON.stringify(results))
	qa.check(results.hot.changed>180,"同帧同机位开关真实热汽会明显改变至少180个像素")
	qa.check(results.cold.changed<=3 and results.cold.wave_changes>35,"冷池高处没有可见热汽，实拍池内仍有动态水纹")
	qa.check(results.hot.eye_samples>35 and results.hot.eye_mean_delta<.16,"热汽中的双眼仍在画面内，脸部对照没有被浓雾遮没")
	await qa.key(KEY_E);await qa.wait_for_free()

func picture_difference(qa:SceneTree,game:Node3D,pool:Node3D,actor:CharacterBody3D,pose:Transform3D) -> Dictionary:
	# Render simultaneously against the very same world, clock and water shader. Only the control
	# camera omits this pool's vapour layer. Moving residents and water are identical in both frames.
	var steam:=BathCheck.steam_meshes(pool);var layers:Array[int]=[]
	for n in steam:layers.append(n.layers);n.layers=DIFFERENCE_LAYER
	var views:Array[SubViewport]=[];var cameras:Array[Camera3D]=[]
	var look:=pose*Vector3(0,1.12,-.22);var eye:=pose*Vector3(.25,2.5,4.4)
	for control in [false,true]:
		var view:=SubViewport.new();view.size=Vector2i(440,288);view.world_3d=game.get_world_3d();view.render_target_update_mode=SubViewport.UPDATE_ALWAYS;qa.root.add_child(view);views.append(view)
		var camera:=Camera3D.new();view.add_child(camera);camera.current=true;camera.fov=49.;camera.position=eye;camera.look_at(look)
		if control:camera.cull_mask&=~DIFFERENCE_LAYER
		cameras.append(camera)
	for i in 8:await RenderingServer.frame_post_draw
	var current:=views[0].get_texture().get_image();var reference:=views[1].get_texture().get_image()
	var initial:=current;var changed:=0;var eye_samples:=0;var eye_delta:=0.
	var on_screen:=cameras[0].unproject_position(actor.eyes.global_position) if actor!=null else Vector2.INF
	for y in range(16,current.get_height()-16):
		for x in range(16,current.get_width()-16):
			var delta:=color_delta(current.get_pixel(x,y),reference.get_pixel(x,y))
			if delta>.035:changed+=1
			if Vector2(x,y).distance_squared_to(on_screen)<64:eye_samples+=1;eye_delta+=delta
	var q:=cameras[0].unproject_position(pose*Vector3(0,.745,.15));var waves:=0
	for i in 22:await RenderingServer.frame_post_draw
	var later:=views[0].get_texture().get_image()
	for y in range(maxi(0,int(q.y)-14),mini(later.get_height(),int(q.y)+15)):
		for x in range(maxi(0,int(q.x)-24),mini(later.get_width(),int(q.x)+25)):
			if color_delta(initial.get_pixel(x,y),later.get_pixel(x,y))>.009:waves+=1
	var filename:="hot" if actor else "cold"
	current.save_png(qa.out.path_join(filename+"-rendered.png"));reference.save_png(qa.out.path_join(filename+"-without-vapour.png"))
	for i in steam.size():steam[i].layers=layers[i]
	for view in views:view.queue_free()
	await qa.process_frame
	return {"changed":changed,"wave_changes":waves,"eye_samples":eye_samples,"eye_mean_delta":eye_delta/maxi(1,eye_samples)}

func color_delta(a:Color,b:Color) -> float:
	return maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b)))
