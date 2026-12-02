extends SceneTree
## Exercise every public-bath activity from the actual in-world interaction and input path.
const Session = preload("res://scripts/services/session.gd")
const Sites = preload("res://scripts/spa/sites.gd")
const Catalog = preload("res://scripts/spa/catalog.gd")
const Wardrobe = preload("res://tests/kart_wardrobe_fixture.gd")
const Evidence = preload("res://tests/test_support.gd")
const MAP := "icefield"
var session: Node
var game: Node3D
var failures: Array[String] = []
var passes := 0
var out: String

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if not OS.get_cmdline_user_args().has("--test") or DisplayServer.get_name()=="headless":
		push_error("Run spa_playthrough through tools/dev.py test with a graphics device.")
		quit(2)
		return
	out=Evidence.output_dir()
	root.size=Vector2i(1280,800)
	session=Session.new()
	session.name="Session"
	root.add_child(session)
	var species:="bunny"
	for item:String in OS.get_cmdline_user_args():
		if item.begins_with("--species="):species=item.trim_prefix("--species=")
	session.create_character("温泉体验员",species,"scarf_red")
	session.settings.background_throttle=false
	session.settings.render_quality="balanced"
	session.settings.sound=false
	Engine.max_fps=60
	var state:Dictionary=session.state()
	state.map_id=MAP
	var arrival:=Sites.outside(MAP)
	state.player_position=[arrival.x,arrival.y,arrival.z]
	# The test character funds a full catalog garden through the same purchase transaction as players.
	state.coins=10000
	Wardrobe.wear(state)
	session.set_testing_time(15,50)
	change_scene_to_file("res://scenes/icefield.tscn")
	await scene_changed
	game=current_scene
	while game.preparing or not is_instance_valid(game.camera) or not game.navigation.ready_for_paths:
		await physics_frame
	for i in 15:await physics_frame
	if not check(Wardrobe.dressed(game.bunny),"角色干地入场戴齐帽子、连身衣、围巾，并保留双色印花"): finish();return
	if OS.get_cmdline_user_args().has("--ledger-only"):
		await long_guestbook()
		finish();return
	if OS.get_cmdline_user_args().has("--outfit-only"):
		for row: Dictionary in session.spa_site(MAP).elements:
			if Catalog.ITEMS[row.kind].group=="pool":
				await test_pool(row,true)
				break
		finish()
		return
	var benchmark:=OS.get_cmdline_user_args().has("--benchmark-garden")
	if not benchmark and not await exercise_editor():finish();return
	var entries:=make_garden()
	await place_player(arrival)
	var begin: Dictionary=await session.spa_request("spa_begin")
	if not check(begin.get("ok",false),"公开场地允许通过正常施工事务建立全目录验收庭园"):finish();return
	var published: Dictionary=await session.spa_request("spa_finish",{"lease":begin.lease,"revision":begin.revision,"elements":entries})
	if not check(published.get("ok",false),"实际付款并保存八池、十二设施及十二种装饰 "+str(published.get("message",""))):finish();return
	var models_due:=Time.get_ticks_msec()+12000
	while game.spa.models.size()<entries.size() and Time.get_ticks_msec()<models_due:await process_frame
	if not check(game.spa.models.size()==entries.size(),"全部32件已购实体均在游戏世界中建成"):finish();return
	for row:Dictionary in entries:
		if Catalog.ITEMS[row.kind].group=="decor":check(game.spa.models.has(row.id) and is_instance_valid(game.spa.models[row.id].get_node_or_null("Craftwork")),row.kind+" 可随购买的庭园保存并在世界里生成实体陈设")
	if benchmark:
		await benchmark_garden()
		finish();return
	for row: Dictionary in entries:
		if Catalog.ITEMS[row.kind].group=="pool":
			await test_pool(row,row.kind in ["pool_cedar","pool_moon"])
		elif Catalog.ITEMS[row.kind].group=="facility":
			await test_facility(row)
	await observe_guests()
	finish()

func benchmark_garden() -> void:
	await place_player(Sites.center(MAP)+Vector3(0,0,1))
	game.yaw=.65;game.pitch=.49;game.distance_=18.
	var deadline:=Time.get_ticks_msec()+25000
	while game.spa.guests.is_empty() and Time.get_ticks_msec()<deadline:await process_frame
	if not check(not game.spa.guests.is_empty(),"营业压力场景有使用设施的真实访客"):return
	for i in 45:await RenderingServer.frame_post_draw
	var samples:Array[float]=[];var prior:=Time.get_ticks_usec();var gpu_draws:=0;var guests:=0
	for frame in 240:
		game.yaw+=.004
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec();samples.append((now-prior)/1000.);prior=now
		gpu_draws=maxi(gpu_draws,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		guests=maxi(guests,game.spa.guests.size())
	samples.sort()
	var sum:=0.;for value:float in samples:sum+=value
	var row:={"models":game.spa.models.size(),"visible_guests":guests,"frames":samples.size(),"fps":1000.*samples.size()/sum,"p95_ms":samples[ceili(samples.size()*.95)-1],"max_ms":samples[-1],"over_50ms":samples.filter(func(value):return value>50.).size(),"max_draw_calls":gpu_draws,"gpu":RenderingServer.get_video_adapter_name(),"resolution":str(root.size),"scale_3d":root.scaling_3d_scale}
	var file:=FileAccess.open(out.path_join("operating-performance.json"),FileAccess.WRITE)
	if file:file.store_string(JSON.stringify(row,"  "))
	print("SPA_OPERATING_PERFORMANCE ",JSON.stringify(row))
	check(row.p95_ms<=25. and row.max_ms<=50.,"全部八池十二设施十二陈设营业时镜头转动 P95 ≤25 ms，单帧 ≤50 ms")
	await shot("operating-garden")

func long_guestbook() -> void:
	await place_player(Sites.outside(MAP))
	await key(KEY_E)
	var start_button:=await menu_button("SpaBegin")
	if not check(is_instance_valid(start_button),"精简入口提供可点击的建造操作"):return
	for i in 15:await process_frame
	await shot("01-compact-entrance")
	await key(KEY_ESCAPE)
	var opened:Dictionary=await session.spa_request("spa_begin")
	if not check(opened.get("ok",false),"长名录使用真实购买事务布置"):return
	var rows:=[]
	for x in 5:
		for z in 5:
			rows.append({"id":"bath_%d_%d"%[x,z],"kind":"pool_cedar","x":-15.+7.5*x,"z":-15.+7.5*z,"rot":0,"water":Catalog.WATERS.keys()[(x+z)%8]})
	var published:Dictionary=await session.spa_request("spa_finish",{"lease":opened.lease,"revision":opened.revision,"elements":rows})
	if not check(published.get("ok",false),"25座可用池子能够营业并列入入口名录"):return
	await place_player(Sites.outside(MAP))
	await key(KEY_E);start_button=await menu_button("SpaBegin")
	if not is_instance_valid(start_button):check(false,"25池入口仍能找到建造");return
	for i in 18:await process_frame
	var scroll:ScrollContainer=game.spa.bath_list.get_parent().get_parent()
	var bar:=scroll.get_v_scroll_bar();var original:=start_button.get_global_rect()
	if not check(bar.max_value>bar.page+1.,"超长营业名单能在菜单内滚动"):return
	var location:Vector2=root.get_final_transform()*(scroll.get_global_transform_with_canvas()*(scroll.size*.5))
	for i in 7:
		for pressed in [true,false]:
			var event:=InputEventMouseButton.new();event.button_index=MOUSE_BUTTON_WHEEL_DOWN;event.pressed=pressed;event.position=location;event.global_position=location;Input.parse_input_event(event);Input.flush_buffered_events()
		await process_frame
	check(scroll.scroll_vertical>0,"实际鼠标滚轮可以浏览后续池子和客簿")
	check(original.is_equal_approx(start_button.get_global_rect()) and game.spa.collect_button.is_visible_in_tree(),"滚动时底部建造和小费按钮保持固定")
	await shot("02-long-guestbook")
	await click_control(start_button)
	for i in 20:await process_frame
	check(game.spa.editor.active,"滚到名录底部仍可通过固定按钮进入施工")
	if game.spa.editor.active:await game.spa.editor.discard()

func exercise_editor() -> bool:
	await place_player(Sites.outside(MAP))
	await key(KEY_E)
	var build:=await menu_button("SpaBegin")
	if not check(is_instance_valid(build),"在入口按 E 能打开公共温泉并找到建造按钮"):return false
	for i in 20:await process_frame
	await shot("01-entrance-menu")
	await click_control(build)
	var until:=Time.get_ticks_msec()+5000
	while Time.get_ticks_msec()<until and not game.spa.editor.active:await process_frame
	if not check(game.spa.editor.active,"点击入口面板真实进入温泉专用编辑器"):return false
	var editor:Node=game.spa.editor
	var existing:int=editor.draft.size()
	var balance:int=session.state().coins
	for group: String in ["facility","decor","pool"]:
		await click_control(editor.ui.find_child("SpaTab_"+group,true,false))
		check(editor.ui.cards.size()>=(8 if group=="pool" else 12),group+" 分类列出完整目录")
	var icon:Button=editor.ui.find_child("SpaItem_pool_cedar",true,false)
	if not check(is_instance_valid(icon) and icon.is_visible_in_tree(),"温泉目录有实际池体卡片"):return false
	await click_control(icon)
	var water:OptionButton=editor.ui.find_child("SpaWater",true,false)
	check(water.item_count>=8,"泉质下拉列表提供全部八种水")
	var choice:=Catalog.WATERS.keys().find("yuzu")
	water.select(choice)
	water.item_selected.emit(choice)
	await key(KEY_R)
	var world_at:=Sites.center(MAP)+Vector3(4,0,3)
	await click_point(root.get_final_transform()*game.camera.unproject_position(world_at))
	if not check(editor.draft.size()==existing+1,"通过鼠标实际在可用位置放下桧木池"):return false
	check(editor.draft[-1].water=="yuzu" and int(editor.draft[-1].rot)==1,"放置保留挑选的泉质和 R 旋转后的方位")
	check(session.state().coins==balance,"施工预览不提前扣款")
	await click_control(editor.ui.find_child("SpaUndo",true,false))
	check(editor.draft.size()==existing,"撤销从草稿移除新池")
	await click_control(editor.ui.find_child("SpaRedo",true,false))
	check(editor.draft.size()==existing+1,"重做恢复原位置、泉质和旋转")
	await shot("02-public-spa-editor")
	await click_control(editor.ui.find_child("SpaPublish",true,false))
	until=Time.get_ticks_msec()+5000
	while editor.active and Time.get_ticks_msec()<until:await process_frame
	if not check(not editor.active,"点击确认完成后回到可步行的温泉"):return false
	if not check(session.state().coins==balance-int(Catalog.ITEMS.pool_cedar.price),"真实编辑器只按实际购买的一个池子扣费"):return false
	await place_player(Sites.outside(MAP))
	if not check(game.hud.build_button.is_visible_in_tree() and not game.hud.build_button.disabled,"门厅底栏的建造按钮可用"):return false
	await click_control(game.hud.build_button)
	until=Time.get_ticks_msec()+3000
	while not editor.active and Time.get_ticks_msec()<until:await process_frame
	if not check(editor.active,"关闭面板时直接点击常驻底栏亦可进入温泉施工"):return false
	await editor.discard()
	return check(not editor.active,"放弃空草稿可以回到营业状态")

func make_garden() -> Array:
	var entries:=[]
	var waters:=Catalog.WATERS.keys()
	var pool_index:=0
	var facility_index:=0
	var decor_index:=0
	for kind: String in Catalog.ITEMS:
		match Catalog.ITEMS[kind].group:
			"pool":
				entries.append({"id":kind,"kind":kind,"x":-14.+9.*(pool_index%4),"z":-14.+10.*floori(pool_index/4.),"rot":0,"water":waters[pool_index%waters.size()]})
				pool_index+=1
			"facility":
				entries.append({"id":kind,"kind":kind,"x":-15.+6.*(facility_index%6),"z":4.+9.*floori(facility_index/6.),"rot":0})
				facility_index+=1
			"decor":
				entries.append({"id":kind,"kind":kind,"x":-17.5+6.*(decor_index%6),"z":8.5 if decor_index<6 else 18.,"rot":0})
				decor_index+=1
	return entries

func test_pool(row: Dictionary, photograph: bool) -> void:
	var transform_:=Sites.from_row(MAP,row)
	var approach:=transform_*Catalog.approach(row.kind)
	await place_player(approach)
	if not check(Wardrobe.dressed(game.bunny),row.kind+" 池沿干地保持原装"):return
	game.bunny.run_enabled=true
	var foot:=transform_*Vector3(0,0,-.25)
	if not check(await walk_to(foot,190),row.kind+" 真实跑步输入可从入口进入水域"):return
	if not check(wet(),row.kind+" 三个原穿搭槽隐藏并正确出现头巾"):return
	if photograph:
		game.yaw=.45
		game.pitch=.32
		game.distance_=5.8
		for i in 10:await process_frame
		await shot("03-bathing-"+str(row.kind))
	await key(KEY_E)
	var using:=await wait_for_use(row)
	check(using and game.bunny.action=="spa_bathe",row.kind+" 按 E 在池内实际坐泡，呈现泡汤动作")
	if using:
		await key(KEY_E)
		await wait_for_free()
	# E may bring the bather to shore. Re-enter and walk out to exercise the waterline itself.
	if not wet():await walk_to(foot,180)
	var dry:=transform_*(Catalog.approach(row.kind)+Vector3.BACK*.45)
	var out_of_water:=await walk_to(dry,190)
	check(out_of_water and Wardrobe.dressed(game.bunny) and not game.bunny.head.has_node("SpaTowel"),row.kind+" 从实际水面跑回干地后准确恢复原衣颜色、图案和配饰")

func test_facility(row: Dictionary) -> void:
	var station:=Sites.from_row(MAP,row)*Catalog.approach(row.kind)
	await place_player(station)
	var before:int=session.state().coins
	await key(KEY_E)
	var using:=await wait_for_use(row)
	if not check(using,row.kind+" 正面按 E 成功激活实际设施"):return
	var expected: String="spa_"+Catalog.ITEMS[row.kind].action
	check(game.bunny.action==expected,row.kind+" 呈现对应的角色动作 "+expected)
	if row.kind in ["tea","vending"]:
		check(game.bunny.right_arm.has_node("SpaDrink"),row.kind+" 饮品出现在角色手里")
	if row.kind=="vending":check(session.state().coins==before-3,"售货机实际消费三贝取得牛奶")
	if row.kind in ["sauna","vending","massage","bucket"]:
		game.yaw=.35
		game.pitch=.30
		game.distance_=5.5
		for i in 15:await process_frame
		await shot("04-"+str(row.kind))
	await key(KEY_E)
	check(await wait_for_free() and not game.bunny.seated,row.kind+" 能主动结束、收走道具并恢复移动")

func observe_guests() -> void:
	await place_player(Sites.outside(MAP))
	var saw_use:=false
	var saw_travel:=false
	var photographed:=false
	var deadline:=Time.get_ticks_msec()+120000
	while Time.get_ticks_msec()<deadline:
		var live: Dictionary=session.spa_live(MAP)
		for guest:Dictionary in live.get("guests",[]):
			if guest.phase=="walk":saw_travel=true
			if guest.phase=="use":
				saw_use=true
				if not photographed and game.spa.guests.has(guest.key):
					var bather:CharacterBody3D=game.spa.guests[guest.key].actor
					var eye:Vector3=bather.global_position+Vector3.UP*1.12
					var lens:=Camera3D.new();game.add_child(lens);lens.current=true
					lens.global_position=eye+Vector3(3.6,2.4,4.8);lens.look_at(eye);lens.fov=47.
					for i in 5:await RenderingServer.frame_post_draw
					await shot("05-visiting-resident")
					lens.queue_free();game.camera.current=true;photographed=true
		if saw_use and saw_travel and session.spa_site(MAP).tips>0 and session.spa_site(MAP).visits>0:break
		await process_frame
	check(saw_travel and saw_use,"来访居民实际步行至设施并使用")
	if not check(int(session.spa_site(MAP).tips)>0,"自然来访结算后入口存在随机小费"):return
	await place_player(Sites.outside(MAP))
	await key(KEY_E)
	var collect:=await menu_button("SpaCollect")
	if not check(is_instance_valid(collect),"从实际入口界面能收取小费"):return
	var due:int=session.spa_site(MAP).tips
	var before:int=session.state().coins
	await click_control(collect)
	for i in 12:await physics_frame
	check(session.spa_site(MAP).tips==0 and session.state().coins==before+due,"自然产生的小费全部进入领取者钱包")

func place_player(position_: Vector3) -> void:
	Input.action_release("move_up")
	game.bunny.position=position_+Vector3.UP*.08
	game.bunny.velocity=Vector3.ZERO
	game.bunny.reset_physics_interpolation()
	session.set_player_position(game.bunny.position)
	for i in 12:await physics_frame
	game.update_target()

func walk_to(destination: Vector3,steps: int) -> bool:
	Input.action_press("move_up")
	for i in steps:
		var here: Vector3=game.bunny.position
		var gap:=Vector2(destination.x-here.x,destination.z-here.z)
		if gap.length()<.34:
			Input.action_release("move_up")
			for settle in 5:await physics_frame
			return true
		game.yaw=atan2(-gap.x,-gap.y)
		await physics_frame
	Input.action_release("move_up")
	print("SPA_POOL_WALK_BLOCKED ",game.bunny.position," destination=",destination)
	return false

func wet() -> bool:
	var actor: CharacterBody3D=game.bunny
	if not actor.head.has_node("SpaTowel") or not actor.head.get_node("SpaTowel").is_visible_in_tree():return false
	for part: Node3D in actor.find_children("Wardrobe_*","Node3D",true,false):
		if part.is_visible_in_tree():return false
	return true

func wait_for_use(row: Dictionary) -> bool:
	var deadline:=Time.get_ticks_msec()+2000
	while Time.get_ticks_msec()<deadline:
		var use: Dictionary=session.spa_live(MAP).get("uses",{}).get(session.active_character_id,{})
		if use.get("id","")==row.id and game.bunny.action.begins_with("spa_"):return true
		await process_frame
	return false

func wait_for_free() -> bool:
	var deadline:=Time.get_ticks_msec()+2000
	while Time.get_ticks_msec()<deadline:
		if not session.spa_live(MAP).get("uses",{}).has(session.active_character_id) and not game.bunny.seated:return true
		await process_frame
	return false

func key(code: Key) -> void:
	for down in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=code
		event.physical_keycode=code
		event.pressed=down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await physics_frame

func menu_button(node_name: String) -> Button:
	var deadline:=Time.get_ticks_msec()+4000
	while Time.get_ticks_msec()<deadline:
		var button:Button=game.hud.overlay.find_child(node_name,true,false)
		if is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled:return button
		await process_frame
	return null

func click_control(control: Control) -> void:
	var point:Vector2=root.get_final_transform() * (control.get_global_transform_with_canvas()*(control.size*.5))
	await click_point(point)

func click_point(point: Vector2) -> void:
	var motion:=InputEventMouseMotion.new()
	motion.position=point
	Input.parse_input_event(motion)
	await process_frame
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=point
		event.global_position=point
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame

func shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	check(image!=null and image.save_png(out.path_join(label+".png"))==OK,"实机截图 "+label)

func check(ok: bool,message:String) -> bool:
	print("PASS " if ok else "FAIL ",message)
	if ok:passes+=1
	else:failures.append(message)
	return ok

func finish() -> void:
	Input.action_release("move_up")
	close_test.call_deferred()

func close_test() -> void:
	if is_instance_valid(game):game.queue_free()
	await process_frame
	await process_frame
	if is_instance_valid(session):session.queue_free()
	await process_frame
	await process_frame
	print("SPA_PLAYTHROUGH_RESULT ","PASS" if failures.is_empty() else "FAIL"," passed=",passes," failures=",failures)
	quit(0 if failures.is_empty() else 1)
