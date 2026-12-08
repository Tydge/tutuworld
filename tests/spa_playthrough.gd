extends SceneTree
## Exercise every public-bath activity from the actual in-world interaction and input path.
const Session = preload("res://scripts/services/session.gd")
const Sites = preload("res://scripts/spa/sites.gd")
const Catalog = preload("res://scripts/spa/catalog.gd")
const BathCheck = preload("res://tests/fixtures/spa_bathing_evidence.gd")
const Wardrobe = preload("res://tests/kart_wardrobe_fixture.gd")
const Evidence = preload("res://tests/test_support.gd")
const Maps = preload("res://scripts/services/map_routes.gd")
const Rules = preload("res://scripts/spa/rules.gd")
const Mature = preload("res://tests/fixtures/spa_mature_layout.gd")
var map_id := "icefield"
var session: Node
var game: Node3D
var failures: Array[String] = []
var passes := 0
var out: String
var arrival_probe:Mature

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
	var at_capacity:=OS.get_cmdline_user_args().has("--benchmark-capacity")
	var mature:=at_capacity or OS.get_cmdline_user_args().has("--benchmark-mature")
	if mature:map_id="aegean"
	var state:Dictionary=session.state()
	state.map_id=map_id
	var arrival:=Sites.outside(map_id)
	state.player_position=[arrival.x,arrival.y,arrival.z]
	# The test character funds a full catalog garden through the same purchase transaction as players.
	state.coins=10000
	Wardrobe.wear(state)
	session.set_testing_time(15,50)
	change_scene_to_file(Maps.scene(map_id))
	await scene_changed
	game=current_scene
	while game.preparing or not is_instance_valid(game.camera) or not game.navigation.ready_for_paths:
		await physics_frame
	for i in 15:await physics_frame
	if not check(Wardrobe.dressed(game.bunny),"角色干地入场戴齐帽子、连身衣、围巾，并保留双色印花"): finish();return
	if OS.get_cmdline_user_args().has("--temperature-only"):
		await preload("res://tests/fixtures/spa_temperature_experience.gd").new().run(self)
		finish();return
	if OS.get_cmdline_user_args().has("--ledger-only"):
		await long_guestbook()
		finish();return
	if OS.get_cmdline_user_args().has("--tip-race-only"):
		await observe_guests(true)
		finish();return
	if OS.get_cmdline_user_args().has("--outfit-only"):
		await all_pool_wardrobes()
		finish();return
	var benchmark:=mature or OS.get_cmdline_user_args().has("--benchmark-garden")
	if not benchmark and not await exercise_editor():finish();return
	var entries:=Mature.layout(at_capacity) if mature else make_garden()
	if at_capacity and not check(entries.size()==Rules.MAX_ITEMS and not Rules.validate(map_id,entries+[entries.back()]).ok,"180 件达到摆放上限，第 181 件被拒绝"):finish();return
	var before_wallet:int=state.coins
	var price:int=Rules.quote(session.spa_site(map_id),entries).cost
	await place_player(arrival)
	var begin: Dictionary=await session.spa_request("spa_begin")
	if not check(begin.get("ok",false),"公开场地允许通过正常施工事务建立全目录验收庭园"):finish();return
	if mature:
		var before_open:=Time.get_ticks_msec()+2500
		while not game.spa.guests.is_empty() and Time.get_ticks_msec()<before_open:await process_frame
		if not check(game.spa.guests.is_empty(),"重新营业前，原有访客均已撤离"):finish();return
		arrival_probe=Mature.new()
		arrival_probe.watch_arrival(game)
		for i in 4:await RenderingServer.frame_post_draw
	var construction_started:=Time.get_ticks_usec()
	var published: Dictionary=await session.spa_request("spa_finish",{"lease":begin.lease,"revision":begin.revision,"elements":entries})
	if not check(published.get("ok",false),"实际付款保存整座营业庭院 "+str(published.get("message",""))):finish();return
	if mature and not check(before_wallet-int(state.coins)==price and price>0,"成熟汤园实扣报价 %d 贝"%price):finish();return
	var models_due:=Time.get_ticks_msec()+12000
	while game.spa.models.size()<entries.size() and Time.get_ticks_msec()<models_due:await process_frame
	if not check(game.spa.models.size()==entries.size(),"全部%d件已购实体均在游戏世界中建成"%entries.size()):finish();return
	var construction_ms:=(Time.get_ticks_usec()-construction_started)/1000.
	for row:Dictionary in entries:
		if Catalog.ITEMS[row.kind].group=="decor":check(game.spa.models.has(row.id) and is_instance_valid(game.spa.models[row.id].get_node_or_null("Craftwork")),row.kind+" 可随购买的庭园保存并在世界里生成实体陈设")
	if benchmark:
		await benchmark_garden(entries,arrival_probe,price,construction_ms)
		if OS.get_cmdline_user_args().has("--garden-lifetime"):
			await preload("res://tests/fixtures/spa_garden_lifetime.gd").new().run(self)
		finish();return
	for row: Dictionary in entries:
		if Catalog.ITEMS[row.kind].group=="pool":
			await test_pool(row)
		elif Catalog.ITEMS[row.kind].group=="facility":
			await test_facility(row)
	await observe_guests()
	finish()

func all_pool_wardrobes() -> void:
	var entries:=make_garden().filter(func(row:Dictionary):return Catalog.ITEMS[row.kind].group=="pool")
	await place_player(Sites.outside(map_id))
	var lease:Dictionary=await session.spa_request("spa_begin")
	if not check(lease.get("ok",false),"三体型实走使用同一套八池可经营园地"):return
	var ready:Dictionary=await session.spa_request("spa_finish",{"lease":lease.lease,"revision":lease.revision,"elements":entries})
	if not check(ready.get("ok",false),"已购得全部八种池体供该体型逐一试泡"):return
	var deadline:=Time.get_ticks_msec()+8000
	while Time.get_ticks_msec()<deadline and not entries.all(func(r:Dictionary):return game.spa.models.has(r.id)):await process_frame
	if not check(entries.all(func(r:Dictionary):return game.spa.models.has(r.id)),"八池真实渲染模型已经就绪"):return
	for row:Dictionary in entries:await test_pool(row)

func benchmark_garden(entries:Array,first_guest:Mature,price:int,construction_ms:float) -> void:
	var viewing_point:=Sites.center(map_id)+Vector3(0,0,1)
	if first_guest:
		for row:Dictionary in entries:
			if row.id=="service_2":
				viewing_point=Sites.from_row(map_id,row)*(Catalog.approach(row.kind)+Vector3.BACK*.65)
				break
	await place_player(viewing_point)
	if first_guest and not check(game.bunny.is_on_floor() and not wet(),"实际角色在经营庭院的干燥公用小径驻足"):
		return
	game.yaw=.65;game.pitch=.49;game.distance_=18.
	var deadline:=Time.get_ticks_msec()+180000
	var next_trace_ms:=Time.get_ticks_msec()+30000
	while BathCheck.garden_visitors(game,true)==0 and Time.get_ticks_msec()<deadline:
		await process_frame
		if Time.get_ticks_msec()>=next_trace_ms:
			next_trace_ms+=30000
			print("SPA_GARDEN_ARRIVAL_PROGRESS ",JSON.stringify(session.spa_live(map_id).get("guests",[])))
	if not check(BathCheck.garden_visitors(game,true)>0,"原地图居民已亲自抵达并使用营业庭院中的实体设施"):return
	var native_window := OS.get_cmdline_user_args().has("--observe-native-window")
	if native_window:
		root.mode=Window.MODE_WINDOWED
		for i in 15:await process_frame
		root.size=Vector2i(1280,800)
		root.grab_focus()
	for i in 45:await RenderingServer.frame_post_draw
	var focused_frames := 0
	var start_hour:=fposmod(float(session.state().time)/150.,24.)
	var detailed:=OS.get_cmdline_user_args().has("--long-garden")
	var audit:=preload("res://tests/fixtures/spa_frame_trace.gd").new()
	var slow_frames:Array[Dictionary]=[]
	if detailed:
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
		audit.begin(game)
	var samples:Array[float]=[];var prior:=Time.get_ticks_usec();var gpu_draws:=0;var guests:=0
	for frame in 240:
		game.yaw+=.004
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		var elapsed:=(now-prior)/1000.
		samples.append(elapsed)
		if native_window and root.has_focus():focused_frames+=1
		if detailed:
			audit.frame(prior,now,frame+1)
			if elapsed>35.:
				var viewport:=root.get_viewport_rid()
				slow_frames.append({"sample":frame+1,"unix_seconds":Time.get_unix_time_from_system(),
					"wall_ms":elapsed,"render_cpu_ms":RenderingServer.viewport_get_measured_render_time_cpu(viewport),
					"render_gpu_ms":RenderingServer.viewport_get_measured_render_time_gpu(viewport)})
		prior=now
		gpu_draws=maxi(gpu_draws,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		guests=maxi(guests,BathCheck.garden_visitors(game))
	samples.sort()
	var sum:=0.;for value:float in samples:sum+=value
	var row:={"models":game.spa.models.size(),"visible_guests":guests,"frames":samples.size(),"fps":1000.*samples.size()/sum,"p95_ms":samples[ceili(samples.size()*.95)-1],"max_ms":samples[-1],"over_50ms":samples.filter(func(value):return value>50.).size(),"max_draw_calls":gpu_draws,"gpu":RenderingServer.get_video_adapter_name(),"resolution":str(root.size),"scale_3d":root.scaling_3d_scale}
	row.game_hour_at_pan_start=start_hour
	if native_window:
		row.window={"display":OS.get_environment("TUTU_QA_DISPLAY"),"mode":root.mode,"focused_frames":focused_frames,"frames":samples.size(),"actual_size":str(root.size),"os_pixels":str(DisplayServer.window_get_size())}
		check(row.window.display=="native_window" and root.mode==Window.MODE_WINDOWED and root.size==Vector2i(1280,800) and focused_frames>=.9*samples.size(),"普通原生游戏窗口在营业转镜期间实际持有焦点")
	if detailed:
		audit.finish()
		row.slow_frame_context=audit.windows
		row.slow_frames=slow_frames
		row.displayed_bodies=audit.body_summary()
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),false)
	var name:="operating-performance"
	row["paid_commit_to_all_models_ms"]=construction_ms
	if first_guest:
		first_guest.stop()
		var summary:=Mature.describe(game,entries)
		row.merge(summary);row["price_paid"]=price;row["first_guest"]=first_guest.event
		check(first_guest.event.get("current_and_next_ms",[]).size()==3,"记录成熟汤园首位新访客出现时的实际渲染间隔")
		check(summary.reachable_pools==30 and summary.pool_water_instances==30,"30 座池入口可走且全部独立水面进入渲染")
		check(not summary.instance_shaders.has("plaster.gdshader"),"蓝穹普通墙面不占用兼容渲染的每实例变量")
		name="full-garden" if entries.size()==Rules.MAX_ITEMS else "mature-garden"
	var file:=FileAccess.open(out.path_join(name+".json"),FileAccess.WRITE)
	if file:file.store_string(JSON.stringify(row,"  "))
	print("SPA_MATURE_PERFORMANCE " if first_guest else "SPA_OPERATING_PERFORMANCE ",JSON.stringify(row))
	check(row.p95_ms<=25. and row.max_ms<=50.,"庭院营业转镜 P95 ≤25 ms，单帧 ≤50 ms")
	if first_guest:
		game.yaw=1.04
		game.pitch=.54
		for i in 20:await RenderingServer.frame_post_draw
	await shot(name if first_guest else "operating-garden")

func long_guestbook() -> void:
	await place_player(Sites.outside(map_id))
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
	await place_player(Sites.outside(map_id))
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
	await place_player(Sites.outside(map_id))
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
	await click_control(editor.ui.find_child("SpaTab_decor",true,false))
	await click_control(editor.ui.find_child("SpaItem_stone_lantern",true,false))
	var gate:=Rules.gate(map_id)
	editor.hover(gate)
	check(editor.tint.albedo_color.r>editor.tint.albedo_color.g and editor.ui.status.text.contains("留一条"),"堵住入口的陈设在预览时显示通路提示")
	editor.click_at(gate)
	check(editor.ui.finish_button.disabled and editor.ui.status.text.contains("留一条"),"草稿保留入口提示，恢复通路前无法发布")
	editor.undo()
	check(editor.draft.size()==existing and not editor.ui.finish_button.disabled,"撤销堵路摆放后可正常发布")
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
	var world_at:=Sites.center(map_id)+Vector3(4,0,3)
	await click_point(root.get_final_transform()*game.camera.unproject_position(world_at))
	if not check(editor.draft.size()==existing+1,"通过鼠标实际在可用位置放下桧木池"):return false
	check(editor.draft[-1].water=="yuzu" and int(editor.draft[-1].rot)==1,"放置保留挑选的泉质和 R 旋转后的方位")
	check(session.state().coins==balance,"施工预览不提前扣款")
	await click_control(editor.ui.find_child("SpaUndo",true,false))
	check(editor.draft.size()==existing,"撤销从草稿移除新池")
	await click_control(editor.ui.find_child("SpaRedo",true,false))
	check(editor.draft.size()==existing+1,"重做恢复原位置、泉质和旋转")
	await shot("02-public-spa-editor")
	var reopening:Array[Dictionary]=[]
	var observe_prompt:=func():
		if editor.active or session.spa_builder(map_id)!="" or not game.hud.toast_label.text.contains("重新开放"):return
		reopening.append({"usec":Time.get_ticks_usec(),"rendered_frame":Engine.get_frames_drawn(),"prompt":game.hud.prompt.text,"toast":game.hud.toast_label.text,"cached_builder":game.spa.builder})
	RenderingServer.frame_post_draw.connect(observe_prompt)
	await click_control(editor.ui.find_child("SpaPublish",true,false))
	until=Time.get_ticks_msec()+5000
	while editor.active and Time.get_ticks_msec()<until:await process_frame
	var wait_limit:=Time.get_ticks_msec()+850
	while (reopening.is_empty() or not str(reopening[-1].prompt).contains("入园与公共建造")) and Time.get_ticks_msec()<wait_limit:await RenderingServer.frame_post_draw
	RenderingServer.frame_post_draw.disconnect(observe_prompt)
	print("SPA_REOPENED_PROMPT ",JSON.stringify(reopening))
	if not check(not editor.active,"点击确认完成后回到可步行的温泉"):return false
	if not check(session.state().coins==balance-int(Catalog.ITEMS.pool_cedar.price),"真实编辑器只按实际购买的一个池子扣费"):return false
	await place_player(Sites.outside(map_id))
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

func test_pool(row: Dictionary) -> void:
	var transform_:=Sites.from_row(map_id,row)
	var approach:=transform_*Catalog.approach(row.kind)
	await place_player(approach)
	if not check(Wardrobe.dressed(game.bunny),row.kind+" 池沿干地保持原装"):return
	game.bunny.run_enabled=true
	var foot:=transform_*Vector3(0,0,-.25)
	if not check(await walk_to(foot,190),row.kind+" 真实跑步输入可从入口进入水域"):return
	if not check(wet(),row.kind+" 三个原穿搭槽隐藏并正确出现头巾"):return
	await key(KEY_E)
	var using:=await wait_for_use(row)
	if not check(using and game.bunny.action=="spa_bathe",row.kind+" 按 E 在池内实际坐泡，呈现泡汤动作"):return
	var seated_at:Vector3=game.bunny.global_position
	var model:Node3D=game.spa.models[row.id]
	var measurements:Array[Dictionary]=[]
	for i in 24:
		await RenderingServer.frame_post_draw
		if i%6==5:measurements.append(BathCheck.waterline(game.bunny,model))
	var neck_ok:=measurements.all(BathCheck.neck_deep)
	print("SPA_SEATED_WATERLINE ",JSON.stringify({"pool":row.kind,"species":game.bunny.rig_profile.species_id,"samples":measurements}))
	check(neck_ok,row.kind+" 实际静水面在颈根8厘米范围内，胸中心在水下、双眼在水上")
	check(wet(),row.kind+" 坐下与呼吸时持续戴头巾")
	game.yaw=.45
	game.pitch=.21
	game.distance_=4.5
	for i in 15:await RenderingServer.frame_post_draw
	await shot("03-bathing-"+str(row.kind))
	await key(KEY_E)
	if not check(await wait_for_free(),row.kind+" 在座位按 E 可以站起"):return
	for i in 10:await physics_frame
	var standing:Vector3=game.bunny.global_position
	var remains_in_water:bool=game.spa.pool_at(standing)==row.id and BathCheck.horizontal(seated_at,standing)<.38
	check(remains_in_water and wet() and game.bunny.can_move,row.kind+" 原水中座位上起身，可移动，没上岸前继续戴巾")
	var dry:=transform_*(Catalog.approach(row.kind)+Vector3.BACK*.45)
	var out_of_water:=await walk_to(dry,190)
	check(out_of_water and Wardrobe.dressed(game.bunny) and not game.bunny.head.has_node("SpaTowel"),row.kind+" 从实际水面跑回干地后准确恢复原衣颜色、图案和配饰")

func test_facility(row: Dictionary) -> void:
	var station:=Sites.from_row(map_id,row)*Catalog.approach(row.kind)
	await place_player(station)
	var before:int=session.state().coins
	await key(KEY_E)
	var using:=await wait_for_use(row)
	if not check(using,row.kind+" 正面按 E 成功激活实际设施"):return
	var expected: String="spa_"+Catalog.ITEMS[row.kind].action
	check(game.bunny.action==expected,row.kind+" 呈现对应的角色动作 "+expected)
	for i in 12:await physics_frame
	var normally_wet:bool=row.kind in BathCheck.BATHING_FACILITIES
	check(wet() if normally_wet else Wardrobe.dressed(game.bunny),row.kind+" 使用时正确显示头巾或原有全套衣饰")

	if row.kind in ["tea","vending"]:
		check(game.bunny.right_arm.has_node("SpaDrink"),row.kind+" 饮品出现在角色手里")
	if row.kind=="vending":check(session.state().coins==before-3,"售货机实际消费三贝取得牛奶")
	# Look across each station so that the character and its actual working parts are both visible.
	game.yaw={"sauna":.30,"vending":1.25,"steam":1.25,"tea":1.25,"scrub":-1.32}.get(row.kind,.70)
	game.pitch=.40
	game.distance_=6.
	for i in 20:await process_frame
	await shot("04-"+str(row.kind))
	await key(KEY_E)
	check(await wait_for_free() and not game.bunny.seated,row.kind+" 能主动结束、收走道具并恢复移动")
	for i in 10:await physics_frame
	check(Wardrobe.dressed(game.bunny) and not game.bunny.head.has_node("SpaTowel"),row.kind+" 结束后原帽、围巾与自定义双色印花完整恢复")

func observe_guests(hold_for_another_tip:=false) -> void:
	await place_player(Sites.outside(map_id))
	var saw_use:=false
	var saw_travel:=false
	var photographed:=false
	var deadline:=Time.get_ticks_msec()+120000
	while Time.get_ticks_msec()<deadline:
		var live: Dictionary=session.spa_live(map_id)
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
		if saw_use and saw_travel and session.spa_site(map_id).tips>0 and session.spa_site(map_id).visits>0:break
		await process_frame
	check(saw_travel and saw_use,"来访居民实际步行至设施并使用")
	if not check(int(session.spa_site(map_id).tips)>0,"自然来访结算后入口存在随机小费"):return
	await place_player(Sites.outside(map_id))
	await key(KEY_E)
	var collect:=await menu_button("SpaCollect")
	if not check(is_instance_valid(collect),"从实际入口界面能收取小费"):return
	# The opening animation moves the card. Press only once its actual rendered hit target settles.
	for i in 15:await RenderingServer.frame_post_draw
	await verify_collection(collect,hold_for_another_tip)

func local_guest_phases() -> Dictionary:
	var originals:Dictionary={}
	for guest:Dictionary in session.local_baths.clock(map_id).guests:
		if game.targets.get(str(guest.key),{}).get("node")==guest.actor:originals[str(guest.key)]=str(guest.phase)
	return originals

func tip_state() -> Dictionary:
	var site:Dictionary=session.spa_site(map_id)
	var originals:=local_guest_phases()
	return {"wallet":int(session.state().coins),"box":int(site.tips),"visits":int(site.visits),
		"originals":originals,"physics_frame":Engine.get_physics_frames(),
		"displayed_tip_label":game.spa.tips_label.text,"notice":game.hud.toast_label.text}

func verify_collection(collect:Button,hold_for_another_tip:bool) -> void:
	var opening:=tip_state()
	var observed:={"held_for_next_visitor":hold_for_another_tip,"at_open":opening,"input_edges":{},"pressed_count":0,"wallet_events":[],"deposits":[]}
	var previous:={"wallet":opening.wallet,"box":opening.box,"visits":opening.visits,"originals":opening.originals}
	var watch:=func():
		var site:Dictionary=session.spa_site(map_id)
		var coins:int=session.state().coins
		var originals:=local_guest_phases()
		if site.tips>previous.box and coins==previous.wallet:
			var deposit:=tip_state()
			deposit["added"]=int(site.tips)-int(previous.box)
			deposit["visits_added"]=int(site.visits)-int(previous.visits)
			deposit["originals_finishing_facilities"]=originals.keys().filter(func(id:String):return originals[id]=="return" and previous.originals.get(id)=="exit")
			observed.deposits.append(deposit)
		if coins!=previous.wallet:observed.wallet_events.append(tip_state())
		previous.box=site.tips;previous.visits=site.visits;previous.wallet=coins;previous.originals=originals
	var pressed:=func():observed.pressed_count+=1
	var edge:=func(stage:String):
		observed.input_edges[stage]=tip_state()
		watch.call()
	var wait_for_deposit:=func():
		var deadline:=Time.get_ticks_msec()+150000
		var down:Dictionary=observed.input_edges.before_down
		while int(session.spa_site(map_id).tips)<=int(down.box) and Time.get_ticks_msec()<deadline:await physics_frame
	collect.pressed.connect(pressed)
	physics_frame.connect(watch);session.changed.connect(watch)
	await click_control(collect,edge,wait_for_deposit if hold_for_another_tip else Callable())
	for i in 12:await physics_frame
	if is_instance_valid(collect) and collect.pressed.is_connected(pressed):collect.pressed.disconnect(pressed)
	physics_frame.disconnect(watch);session.changed.disconnect(watch)
	var due:Dictionary=observed.input_edges.before_up
	var paid:Dictionary=observed.input_edges.after_up
	var mouse_down:Dictionary=observed.input_edges.before_down
	var still_held:Dictionary=observed.input_edges.after_down
	var receipt:="已收取 %d 贝壳币，小费箱已清空。"%int(due.box)
	observed["actual_receipt"]=paid.notice
	print("SPA_PLAYER_NATURAL_TIPS ",JSON.stringify({"before_wallet":due.wallet,"wallet_now":session.state().coins,"box_now":session.spa_site(map_id).tips,"observed":observed}))
	if hold_for_another_tip:
		var first:Dictionary=observed.input_edges.before_down
		var witnessed:bool=observed.deposits.any(func(deposit:Dictionary):return not deposit.originals_finishing_facilities.is_empty())
		check(due.box>first.box and due.visits>first.visits and due.wallet==first.wallet and witnessed,"鼠标按住收款时，同一营业窗口记录到下一位真实居民新增小费和到访，玩家钱包直到松开仍保持原值")
	var once_on_release:bool=mouse_down.wallet==still_held.wallet and due.physics_frame==paid.physics_frame and due.visits==paid.visits and observed.pressed_count==1 and observed.wallet_events.size()==1
	check(due.box>0 and paid.box==0 and paid.wallet==due.wallet+due.box and paid.notice==receipt and once_on_release,"自然产生的小费点击后当次全数进入领取者钱包并清空")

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
	return BathCheck.wet(game.bunny)

func wait_for_use(row: Dictionary) -> bool:
	var deadline:=Time.get_ticks_msec()+2000
	while Time.get_ticks_msec()<deadline:
		var use: Dictionary=session.spa_live(map_id).get("uses",{}).get(session.active_character_id,{})
		if use.get("id","")==row.id and game.bunny.action.begins_with("spa_"):return true
		await process_frame
	return false

func wait_for_free() -> bool:
	var deadline:=Time.get_ticks_msec()+2000
	while Time.get_ticks_msec()<deadline:
		if not session.spa_live(map_id).get("uses",{}).has(session.active_character_id) and not game.bunny.seated:return true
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

func click_control(control: Control, edge:=Callable(), wait_before_release:=Callable()) -> void:
	var point:Vector2=root.get_final_transform() * (control.get_global_transform_with_canvas()*(control.size*.5))
	await click_point(point,edge,wait_before_release)

func click_point(point: Vector2, edge:=Callable(), wait_before_release:=Callable()) -> void:
	var motion:=InputEventMouseMotion.new()
	motion.position=point
	Input.parse_input_event(motion)
	await process_frame
	for down in [true,false]:
		if not down and wait_before_release.is_valid():await wait_before_release.call()
		var event:=InputEventMouseButton.new()
		event.position=point
		event.global_position=point
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		var name_:="down" if down else "up"
		if edge.is_valid():edge.call("before_"+name_)
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		if edge.is_valid():edge.call("after_"+name_)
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
	if arrival_probe:arrival_probe.stop()
	close_test.call_deferred()

func close_test() -> void:
	for type_name:String in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
		for voice in root.find_children("*",type_name,true,false):
			voice.stop()
	if is_instance_valid(game):game.queue_free()
	await process_frame
	await process_frame
	if is_instance_valid(session):session.queue_free()
	# Give the audio mixer wall-clock time to release voices after a short character run.
	var drain_until:=Time.get_ticks_msec()+200
	while Time.get_ticks_msec()<drain_until:await process_frame
	print("SPA_PLAYTHROUGH_RESULT ","PASS" if failures.is_empty() else "FAIL"," passed=",passes," failures=",failures)
	quit(0 if failures.is_empty() else 1)
