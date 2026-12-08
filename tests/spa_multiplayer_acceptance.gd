extends "res://tests/two_player_world.gd"
## Two ordinary game clients build the same public bath and try to claim one box simultaneously.
const Session = preload("res://scripts/services/session.gd")
const Catalog = preload("res://scripts/spa/catalog.gd")
const Sites = preload("res://scripts/spa/sites.gd")
const Wardrobe=preload("res://tests/kart_wardrobe_fixture.gd")
const BathCheck=preload("res://tests/fixtures/spa_bathing_evidence.gd")
const ServiceRoles=preload("res://tests/fixtures/spa_service_roles.gd")
const Evidence=preload("res://tests/test_support.gd")
const MAP := "city"
var players: Array[Node] = []
var claims := {}

func run() -> void:
	if not await start_server("spa-real-clients"):
		await finish_test("SPA_MULTIPLAYER_RESULT")
		return
	for index in 2:
		if not await join_spa_player(index):
			await finish_test("SPA_MULTIPLAYER_RESULT")
			return
	if OS.get_cmdline_user_args().has("--render-peer"):
		await rendered_bathers()
	else:
		await shared_bath()
	await finish_test("SPA_MULTIPLAYER_RESULT")

func join_spa_player(index: int, species: String = "") -> bool:
	var player := Session.new()
	player.name = "Session" if index==0 else "SpaClient%d" % index
	root.add_child(player)
	players.append(player)
	player.settings.sound=false;player.settings.background_throttle=false
	player.ensure_remote()
	clients[index] = player.remote
	if not check(await player.remote.ensure_connected(endpoint),"真实温泉客户端 %d 建立本机连接" % index): return false
	server.peers[server.serial].account = "spa-acceptance-%d" % index
	player.transport_mode = "remote_authority"
	player.server_endpoint = endpoint
	var result: Dictionary = await player.create_online_character("温泉验收%d" % index,species if not species.is_empty() else ["panda","bunny"][index],"scarf_red")
	ids[index] = player.active_character_id
	return check(result.get("ok",false),"两位玩家各自带着独立的钱包进入同一世界")

func stand(index: int, point: Vector3) -> void:
	place(index,point+Vector3.UP*.04)
	var pawn: CharacterBody3D = server.pawns[ids[index]]
	pawn.reset_network_motion()
	server.actors[ids[index]].state.player_position = server.vector_array(pawn.position)

func wait_for(predicate: Callable, label_text: String) -> bool:
	var deadline := Time.get_ticks_msec()+6000
	while not predicate.call() and Time.get_ticks_msec()<deadline:
		await process_frame
	return check(bool(predicate.call()),label_text)

func shared_bath() -> void:
	var entrance: Vector3 = Sites.entrance(MAP)
	stand(0,entrance+Vector3.LEFT*.75)
	stand(1,Sites.center(MAP)+Vector3(2,0,1))
	var native:Node3D=server.maps[MAP]
	var roles:=ServiceRoles.split(native)
	var resident:CharacterBody3D=native.targets[roles.residents[0]].node
	var farm_counter:Vector3=native.targets.Merchant_farm.position
	resident.position = Sites.center(MAP)+Vector3.LEFT*2+Vector3.UP*.1
	resident.reset_physics_interpolation()
	var opened: Dictionary = await players[0].spa_request("spa_begin")
	if not check(opened.get("ok",false),"没有私人地皮的玩家可从公共温泉门厅开始施工 "+str(opened)): return
	check(not Sites.within(MAP,server.pawns[ids[1]].position),"施工立刻移出场内另一位玩家")
	check(not Sites.within(MAP,resident.position),"施工立刻移出范围内的原地图居民")
	await wait_for(func(): return not str(players[1].spa_live(MAP).get("builder","")).is_empty(),"第二位客户端收到公共封场状态")
	stand(1,entrance+Vector3.RIGHT*.75)
	var busy: Dictionary = await players[1].spa_request("spa_begin")
	check(not busy.get("ok",false),"同一片温泉同时只有一位施工者")
	var already: Array = players[0].spa_site(MAP).elements.duplicate(true)
	var kind := ""
	for id: String in Catalog.ITEMS:
		if Catalog.ITEMS[id].group=="decor":
			kind=id
			break
	if not check(not kind.is_empty(),"发现可购买的温泉专用庭院陈设"): return
	var proposed := already.duplicate(true)
	var new_piece := {"id":"qa_lantern","kind":kind,"x":15.,"z":15.,"rot":1}
	proposed.append(new_piece)
	var before: int = server.actors[ids[0]].state.coins
	var result: Dictionary = await players[0].spa_request("spa_finish",{"lease":opened.lease,"revision":opened.revision,"elements":proposed})
	if not check(result.get("ok",false),"首位玩家确认购买并发布陈设 "+str(result)): return
	await wait_for(func(): return players[1].spa_site(MAP).get("elements",[]).any(func(row):return row.id==new_piece.id),"旁观客户端在场地重新开放后看到购买的陈设")
	check(server.actors[ids[0]].state.coins==before-int(Catalog.ITEMS[kind].price),"购买金额精确扣入首位玩家的钱包")
	stand(1,entrance+Vector3.RIGHT*.75)
	opened=await players[1].spa_request("spa_begin")
	if not check(opened.get("ok",false),"另一个玩家也可以改建同一座温泉"): return
	var second_before: int = server.actors[ids[1]].state.coins
	var changed: Array = players[1].spa_site(MAP).elements.duplicate(true)
	for row: Dictionary in changed:
		if row.id==new_piece.id:
			row.x=13.
			row.rot=2
	result=await players[1].spa_request("spa_finish",{"lease":opened.lease,"revision":opened.revision,"elements":changed})
	check(result.get("ok",false) and server.actors[ids[1]].state.coins==second_before,"第二位玩家可免费移动、旋转已经购入的公用陈设")
	await wait_for(func(): return players[0].spa_site(MAP).get("elements",[]).any(func(row):return row.id==new_piece.id and row.rot==2),"第一次施工的玩家收到第二人的重新布局")
	# Seed a known box balance; the single-player world test earns tips from actual guests.
	server.state().spa_sites[MAP].tips=100
	var balances := [int(server.actors[ids[0]].state.coins),int(server.actors[ids[1]].state.coins)]
	for index in 2:
		stand(index,entrance+Vector3.RIGHT*(index*1.5-.75))
	for peer in server.peers:
		server.send_snapshot(peer)
	if not await wait_for(func(): return players.all(func(p):return p.spa_site(MAP).get("tips",0)==100),"两个客户端看到同一个待领余额 100"): return
	for index in 2:
		claim(index)
	if not await wait_for(func(): return claims.size()==2,"同时领取的两个真实网络请求均得到答复"): return
	var increments := [int(server.actors[ids[0]].state.coins)-balances[0],int(server.actors[ids[1]].state.coins)-balances[1]]
	increments.sort()
	check(increments==[0,100],"同时收取时只有一人获得完整 100 贝，另一个钱包不变")
	await wait_for(func(): return players.all(func(p):return p.spa_site(MAP).get("tips",-1)==0),"双方界面的公共余额同时归零")
	for shopper in 2:
		stand(shopper,farm_counter+Vector3.BACK*1.2+Vector3.RIGHT*(shopper*.6-.3))
		var buyer:RefCounted=server.actors[ids[shopper]]
		var count_:int=buyer.count("seed_carrot")
		var balance:int=buyer.state.coins
		var greeting:Dictionary=await players[shopper].request_online("greet",{"target":"Merchant_farm"})
		var sale:Dictionary=await players[shopper].request_online("buy",{"shop":"farm","item":"seed_carrot","count":1})
		check(greeting.get("ok",false) and sale.get("ok",false) and buyer.count("seed_carrot")==count_+1 and buyer.state.coins<balance,"两位在线玩家分别在原柜台找到春芽、问候、实际买到种子和支付")
	check(native.targets.Merchant_farm.node.position.distance_to(farm_counter)<.12 and not native.targets.Merchant_farm.node.has_meta("spa_visit"),"联机商店经营及第二次购买后，原店主始终守着同一个柜台")
	for index in 2:
		var expected: int = server.actors[ids[index]].state.coins
		check(players[index].state().coins==expected,"领取后客户端 %s 的个人钱包与服务器一致"%index)
	stand(1,entrance)
	opened=await players[1].spa_request("spa_begin")
	if check(opened.get("ok",false),"再次施工可正常开始"):
		clients[1].close()
		await wait_for(func():return str(players[0].spa_live(MAP).get("builder",""))=="","施工者断线后其他玩家收到重新开放状态")
		stand(0,entrance)
		opened=await players[0].spa_request("spa_begin")
		if check(opened.get("ok",false),"掉线后另一玩家可以接续施工"):
			result=await players[0].spa_request("spa_cancel",{"lease":opened.lease})
			check(result.get("ok",false),"放弃草稿重新开放场地")

func claim(index: int) -> void:
	claims[index]=await players[index].spa_request("spa_collect")

func rendered_bathers() -> void:
	if not check(DisplayServer.get_name()!="headless","用真实图形客户端观察网上的第二个角色"):return
	root.size=Vector2i(1280,800)
	# Set the disposable world clock before sending snapshots so the portrait is lit.
	server.world.state.time=server.world.DAY_SECONDS*(15.25/24.)
	server.epoch=Time.get_unix_time_from_system()-server.world.state.time
	if not await prepare_observer_garden():return
	var spring:Dictionary=players[0].spa_site(MAP).elements[0]
	var pose:=Sites.from_row(MAP,spring)
	var door:Vector3=pose*Catalog.approach(spring.kind)
	for i in 2:
		stand(i,door+pose.basis.x*(i*.8-.4))
		Wardrobe.wear(server.actors[ids[i]].state)
	for peer in server.peers:server.send_snapshot(peer)
	change_scene_to_file("res://scenes/city.tscn")
	await scene_changed
	var scene:=current_scene
	while scene.preparing or not is_instance_valid(scene.online_view):await process_frame
	if not await wait_for(func():return scene.online_view.replicas.has(ids[1]),"实际场景创建远端角色模型"):return
	var other:CharacterBody3D=scene.online_view.replicas[ids[1]].actor
	if not await wait_for(func():return Wardrobe.dressed(other),"另一位玩家站在岸边时可看清其帽、衣、围巾和染色印花"):return
	var walking_packet:Dictionary=scene.online_view.motion[ids[1]].duplicate(true)
	var on_shore:Vector3=server.pawns[ids[1]].global_position
	if not await walk_remote_to(pose*Vector3(0,.09,0)):return
	if not await wait_for(func():return BathCheck.wet(other),"另一玩家由正常网络步行输入走过池阶时，观察者看到脱装和头巾"):return
	print("SPA_REMOTE_ENTRY ",JSON.stringify({"shore":str(on_shore),"in_water":str(other.global_position),"horizontal_walk_m":BathCheck.horizontal(on_shore,other.global_position)}))
	var joined:Dictionary=await players[1].spa_request("spa_use",{"id":spring.id})
	if not check(joined.get("ok",false),"第二人通过正常网络指令坐泡"):return
	if not await wait_for(func():return other.action=="spa_bathe" and other.head.has_node("SpaTowel"),"旁观端播放另一位玩家的真实泡汤动作"):
		print("SPA_REMOTE_POOL_STATE ",JSON.stringify(remote_facility_view_state(scene,other)))
		return
	await scene.spa.use(spring.id)
	if not await wait_for(func():return not scene.spa.local_use.is_empty() and scene.bunny.action=="spa_bathe","持有控制权的客户端也能同时坐在池内"):return
	check(scene.spa.local_use.slot!=joined.slot,"两人共用一池时分到不同位置")
	for frame in 24:await RenderingServer.frame_post_draw
	var model:Node3D=scene.spa.models[spring.id]
	check(BathCheck.neck_deep(BathCheck.waterline(other,model)) and BathCheck.neck_deep(BathCheck.waterline(scene.bunny,model)),"同一观察画面里两名不同体型玩家坐在不同席位时都颈根及水")
	var seated_at:Vector3=other.global_position
	var seated_packet:Dictionary=scene.online_view.motion[ids[1]].duplicate(true)
	scene.online_view.apply_actor(other,walking_packet,1./60.)
	check(other.action=="spa_bathe" and other.seated and other.position.distance_to(seated_at)<.005,"真实旧岸边移动包迟到时，观察者仍看见原席位的坐泡动作")
	var real_uses:Dictionary=players[0].spa_live(MAP).uses.duplicate(true)
	if real_uses.has(ids[0]) and real_uses.has(ids[1]):
		# A low-frame-rate observer can skip the leave/reoccupy snapshot. Replay the
		# two distinct, truly occupied seats from this pool using the same identity.
		var swapped:Dictionary=real_uses.duplicate(true)
		swapped[ids[1]].slot=real_uses[ids[0]].slot
		scene.spa.sync_remote(swapped)
		check(BathCheck.horizontal(other.global_position,scene.bunny.global_position)<.03,"同一池保留原设施ID而席位发生变化时，旁观模型移动到实际的另一席")
		scene.spa.sync_remote(real_uses)
		check(BathCheck.horizontal(other.global_position,seated_at)<.03,"恢复两人真实席位快照后，旁观模型回到原来的席位")

	scene.hud.toggle_photo()
	var camera:=Camera3D.new();scene.add_child(camera);camera.current=true
	camera.position=pose*Vector3(3.8,3.7,6.5)
	camera.look_at(pose*Vector3(0,1.0,-.4));camera.fov=47.
	for i in 16:await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(Evidence.output_dir().path_join("two-online-bathers.png"))==OK,"留存局域网双人同池无 HUD 实机截图")
	var seated_authority:Vector3=server.pawns[ids[1]].global_position
	var left:Dictionary=await players[1].spa_request("spa_leave")
	check(left.get("ok",false),"第二名玩家可主动退出共享温泉")
	if not await wait_for(func():return not other.seated and BathCheck.wet(other) and scene.spa.pool_at(other.global_position)==spring.id,"观察者看见另一人在池中起身后继续戴巾"):return
	var authoritative_result:Array=left.get("position",[])
	var remote_stand:={"seat":str(seated_at),"server_seat":str(seated_authority),"server_return":authoritative_result,"client_standing":str(other.global_position),"horizontal_delta_m":BathCheck.horizontal(seated_at,other.global_position)}
	print("SPA_REMOTE_STAND ",JSON.stringify(remote_stand))
	check(BathCheck.horizontal(seated_at,other.global_position)<.38,"远端玩家在刚坐过的池内原位起身")
	if not await walk_remote_to(pose*Vector3(0,.1,.15)):return
	if not await walk_remote_to(pose*(Catalog.approach(spring.kind)+Vector3.BACK*.45)):return
	await wait_for(func():return not other.head.has_node("SpaTowel") and Wardrobe.dressed(other),"远端玩家正常步行上岸后，同一观察画面恢复衣帽与双色染印")
	var dry_position:=other.position
	scene.online_view.apply_actor(other,seated_packet,1./60.)
	check(not other.seated and not other.action.begins_with("spa_") and Wardrobe.dressed(other) and other.position.distance_to(dry_position)<.005,"已经走上岸后迟到的旧坐泡运动包不会把远端玩家拉回水中")
	await scene.spa.leave()
	await wait_for(func():return not scene.bunny.seated and scene.spa.local_use.is_empty(),"本地玩家也可以正常起身")
	await check_remote_facilities(scene,other)
	if not await wait_for(func():return not scene.spa.guests.is_empty(),"公共居民也会出现在联网客户端的温泉"):return
	var protected:Dictionary=ServiceRoles.split(scene).protected
	for view:Node in players:
		check(view.spa_live(MAP).guests.all(func(g:Dictionary):return not protected.has(str(g.resident_id))),"双方收到的实时温泉客簿均无商人、导师或赛事工作人员")
	for id:String in protected:
		check(not scene.targets[id].node.has_meta("spa_visit") and not server.maps[MAP].targets[id].node.has_meta("spa_visit"),id+" 在客户端与专服仍保有原来的服务角色")
	var visitor:Dictionary=scene.spa.guests.values()[0]
	var resident_id:=str(visitor.row.get("resident_id",""))
	check(scene.npcs.has(visitor.actor) and str(visitor.actor.name)==resident_id,"联网玩家看到的汤客就是原地图已存在的同一个稳定ID、同一个可见角色")
	check(server.maps[MAP].npcs.any(func(n:CharacterBody3D):return str(n.name)==resident_id),"同个居民ID在实际专服地图名册中存在")
	var first:Vector3=visitor.actor.position
	await wait_for(func():return is_instance_valid(visitor.actor) and first.distance_to(visitor.actor.position)>.48,"联网客户端可见公共访客从入口步行进园")
	await walking_replica(scene,other)
	await temperature_after_reconnect(scene)
	await reconnect_while_bathing(scene)
	await check_original_resident_pose(scene)

func check_original_resident_pose(scene:Node3D) -> void:
	var walking:Dictionary={}
	var deadline:=Time.get_ticks_msec()+90000
	while Time.get_ticks_msec()<deadline:
		for id:String in scene.spa.guests:
			var state:Dictionary=scene.spa.guests[id]
			var packet:Dictionary=scene.online_view.motion.get(id,{})
			if packet.is_empty():continue
			if state.use=="":
				if state.row.phase in ["approach","walk"] and packet.get("spa_action","")=="":walking[id]=packet.duplicate()
				continue
			if not walking.has(id) or state.row.phase!="use":continue
			var actor:CharacterBody3D=state.actor
			var wanted:="spa_"+str(state.row.action)
			var before:bool=actor.seated
			var original:Dictionary=scene.targets[id]
			if not check(original.node==actor and actor.action==wanted,"原居民走到真实设施后，观察者看到同一个角色和正确使用动作"):return
			# Retain the prior movement's pose fields while checking the same interpolated
			# position. The original resident's network coordinates still govern its walk.
			var late:Dictionary=walking[id];late.position=packet.position
			scene.online_view.apply_actor(actor,late,1./60.)
			var missed:=0
			for i in 32:
				await RenderingServer.frame_post_draw
				if actor.action!=wanted or actor.seated!=before:missed+=1
			print("SPA_ORIGINAL_RESIDENT_OBSERVER ",JSON.stringify({"id":id,"facility":state.row.kind,"action":wanted,"seated":before,"frames":32,"lost_frames":missed}))
			check(missed==0,"原居民使用设施时迟到的真实街道运动样本不抹去落座或动作")
			return
		await process_frame
	check(false,"观察到具备入座前运动样本的原居民完成实际设施使用")

func prepare_observer_garden() -> bool:
	stand(0,Sites.entrance(MAP));server.actors[ids[0]].state.coins=4000
	var opened:Dictionary=await players[0].spa_request("spa_begin")
	if not check(opened.get("ok",false),"局域网可购置湿设施和并排冷热池"):return false
	var old:Dictionary=players[0].spa_site(MAP).elements[0].duplicate(true);old.x=-5.;old.z=-8.;old.rot=0;old.temperature="hot"
	var second:=old.duplicate();second.id="cold_pair";second.x=5.;second.temperature="cold"
	var rows:Array=[old,second];var kinds:Array=BathCheck.BATHING_FACILITIES+["bench","vending"]
	for i in kinds.size():rows.append({"kind":kinds[i],"id":kinds[i],"x":-13.+6.5*(i%5),"z":4.+9.*floori(i/5.),"rot":0})
	var saved:Dictionary=await players[0].spa_request("spa_finish",{"revision":opened.revision,"lease":opened.lease,"elements":rows})
	if not check(saved.get("ok",false),"实际付费发布双池和远端观察用的设施"):return false
	return await wait_for(func():return players[1].spa_site(MAP).elements.size()==rows.size(),"第二名玩家实时收到带冷热的营业布局")

func walk_remote_to(target:Vector3) -> bool:
	var pawn:CharacterBody3D=server.pawns[ids[1]];var seq:int=pawn.network_received
	for i in 160:
		var delta:=target-pawn.global_position;delta.y=0
		var arrived:=delta.length()<.25
		if i%3==0 or arrived:
			var frames:=[]
			var direction:=Vector3.ZERO if arrived else delta.normalized()
			for j in 3:
				seq+=1;frames.append({"seq":seq,"direction":[direction.x,0.,direction.z],"running":false,"jump":false})
			clients[1].send({"type":"motion","generation":pawn.network_generation,"inputs":frames})
		if arrived:return true
		await physics_frame
	return check(false,"第二个客户端常规步行输入未到达池内或上岸目标 "+str(target))

func check_remote_facilities(scene:Node3D,other:CharacterBody3D) -> void:
	for kind:String in BathCheck.BATHING_FACILITIES+["bench","vending"]:
		var row:Dictionary=scene.spa.rows[kind];stand(1,Sites.from_row(MAP,row)*Catalog.approach(kind))
		var used:Dictionary=await players[1].spa_request("spa_use",{"id":row.id})
		if not check(used.get("ok",false),"远端用户经真实WS使用 "+kind):continue
		var wet_expected:bool=kind in BathCheck.BATHING_FACILITIES
		var expected: String="spa_"+Catalog.ITEMS[kind].action
		var visible:=func():return other.action==expected and (BathCheck.wet(other) if wet_expected else Wardrobe.dressed(other)) and (kind!="vending" or other.right_arm.has_node("SpaDrink"))
		var arrived:=await wait_for(visible,"观察者看到 "+kind+" 的实际动作与正确干湿衣着")
		var missed:=0;var switches:Array=[];var previous:Dictionary={}
		for i in (66 if arrived else 1):
			await RenderingServer.frame_post_draw
			if not visible.call():missed+=1
			var view_state:=remote_facility_view_state(scene,other)
			if previous!=view_state:switches.append({"frame":i,"state":view_state});previous=view_state
		print("SPA_FACILITY_OBSERVER ",JSON.stringify({"kind":kind,"arrived":arrived,"missing_after_visible_frames":missed,"transitions":switches}))
		check(arrived and missed==0,kind+" 抵达后的连续66个实际画面内保持正确的使用动作、衣着和手持物")
		var left:Dictionary=await players[1].spa_request("spa_leave")
		check(left.get("ok",false),"远端能结束 "+kind)
		await wait_for(func():return not other.seated and not other.head.has_node("SpaTowel") and Wardrobe.dressed(other),kind+" 结束后观察画面完整还原染印、帽与围巾")

func remote_facility_view_state(scene:Node3D,other:CharacterBody3D) -> Dictionary:
	var last_packet:Dictionary=scene.online_view.motion.get(ids[1],{})
	return {"visible_action":other.action,"observed_use":scene.spa.remote_uses.get(ids[1],""),"observer_state":players[0].spa_live(MAP).get("uses",{}).get(ids[1],{}).get("id",""),"wire_pose":last_packet.get("pose",{}).get("target",""),"wire_action":last_packet.get("action",""),"server_use":server.actors[ids[1]].state.net_pose.get("target",""),"towel":other.head.has_node("SpaTowel"),"dressed":Wardrobe.dressed(other),"prop":other.right_arm.has_node("SpaDrink")}

func temperature_after_reconnect(scene:Node3D) -> void:
	var stream:Node=players[1]
	var thermal:Callable=func():return stream.spa_site(MAP).elements.any(func(row:Dictionary):return row.id=="cold_pair" and row.get("temperature","")=="cold") and stream.spa_site(MAP).elements.any(func(row:Dictionary):return row.id=="spring" and row.get("temperature","")=="hot")
	check(thermal.call() and not BathCheck.steam_meshes(scene.spa.models.spring).is_empty() and BathCheck.steam_meshes(scene.spa.models.cold_pair).is_empty(),"网络观察端同水质热池有蒸汽、冷池无蒸汽，温度分开同步")
	await stream.leave_online();stream.ensure_remote()
	if not check(await stream.remote.ensure_connected(endpoint),"第二名玩家断开连接后重新连接隔离专服"):return
	server.peers[server.serial].account="spa-acceptance-1";stream.transport_mode="remote_authority";stream.server_endpoint=endpoint
	var joined:Dictionary=await stream.select_online_character(ids[1]);clients[1]=stream.remote
	if check(joined.get("ok",false),"使用原角色重新进入同一地图"):await wait_for(thermal,"断线重进后原角色仍收到两池的相反温度")

func reconnect_while_bathing(scene:Node3D) -> void:
	var viewer:Node=players[0]
	var row:Dictionary=scene.spa.rows.spring
	stand(0,Sites.from_row(MAP,row).origin)
	await scene.spa.use(row.id)
	if not check(scene.bunny.seated and scene.bunny.has_node("BathRipples"),"本地玩家坐泡后同时拥有动作和水纹"):return
	viewer.remote.close()
	viewer.reconnecting=false
	if not await wait_for(func():return not server.actors.has(ids[0]),"掉线后服务端释放原角色及席位"):return
	if not check(await viewer.remote.ensure_connected(endpoint),"同一客户端重新建立连接"):return
	server.peers[server.serial].account="spa-acceptance-0"
	var joined:Dictionary=await viewer.select_online_character(ids[0])
	if not check(joined.ok,"原客户端重连到同一角色"):return
	check(scene.spa.local_use.is_empty() and not scene.bunny.seated and not scene.bunny.has_node("BathRipples"),
		"重连后清除旧席位、水纹和起身操作")
	var escape:=InputEventKey.new()
	escape.keycode=KEY_ESCAPE
	escape.physical_keycode=KEY_ESCAPE
	escape.pressed=true
	Input.parse_input_event(escape)
	Input.flush_buffered_events()
	await process_frame
	check(scene.hud.overlay.visible and scene.hud.mode=="settings","重连后 Esc 可以打开设置")
	escape.pressed=false
	Input.parse_input_event(escape)
	Input.flush_buffered_events()
	scene.hud.close_panel()

func walking_replica(scene:Node3D, other:CharacterBody3D) -> void:
	var origin:=Sites.center(MAP)+Vector3(-7,0,8)
	stand(1,origin)
	if not await wait_for(func():return other.position.distance_to(origin)<.5,"实际第二客户端的角色到达空旷步行测试起点"):return
	var stream:Array=[];var pictures:Array=[]
	var packet_listener:=func(message:Dictionary):
		if message.get("type","")=="motion":stream.append(Time.get_ticks_usec())
	var frame_listener:=func():pictures.append([Time.get_ticks_usec(),other.position.x])
	players[0].online_message.connect(packet_listener)
	RenderingServer.frame_post_draw.connect(frame_listener)
	var pawn:CharacterBody3D=server.pawns[ids[1]]
	var seq:int=pawn.network_received
	var generation:int=pawn.network_generation
	for frame in 180:
		seq+=1
		if frame%3==2:
			var inputs:=[]
			for offset in range(-2,1):inputs.append({"seq":seq+offset,"direction":[1,0,0],"jump":false,"running":false})
			clients[1].send({"type":"motion","generation":generation,"inputs":inputs})
		await physics_frame
	players[0].online_message.disconnect(packet_listener)
	RenderingServer.frame_post_draw.disconnect(frame_listener)
	if not check(stream.size()>=12 and pictures.size()>=30,"移动过程取得真实网络广播和观察客户端的渲染帧"):return
	var gaps:Array[float]=[];var max_forward:=0.;var max_backward:=0.
	for i in range(1,stream.size()):gaps.append((stream[i]-stream[i-1])/1000.)
	gaps.sort()
	for i in range(1,pictures.size()):
		var step:float=pictures[i][1]-pictures[i-1][1];max_forward=maxf(max_forward,step);max_backward=maxf(max_backward,-step)
	var moved:float=other.position.x-origin.x
	print("SPA_REMOTE_WALK ",JSON.stringify({"meters":moved,"rendered_frames":pictures.size(),"wire_intervals":gaps.size(),"wire_p95_ms":gaps[ceili(.95*gaps.size())-1],"wire_max_ms":gaps[-1],"largest_step_m":max_forward,"max_backward_m":max_backward,"viewer_prediction_hard_corrections":scene.online_view.prediction.hard_corrections}))
	check(moved>5. and max_backward<.12 and max_forward<.8,"网络同伴连续步行无明显倒退或整格瞬移")

func finish_test(label_text:String) -> void:
	for type_name:String in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
		for voice:Node in root.find_children("*",type_name,true,false):voice.stop()
	if is_instance_valid(current_scene):current_scene.queue_free()
	var pending_reconnect:=false
	for player:Node in players:
		if is_instance_valid(player):
			pending_reconnect=pending_reconnect or player.reconnecting
			await player.leave_online()
	# A deliberate disconnect can leave the two-second retry asleep. Keep the
	# session alive until it observes cancellation on the same engine clock.
	if pending_reconnect:
		await create_timer(2.1).timeout
	for player:Node in players:
		if is_instance_valid(player):player.queue_free()
	await process_frame
	await process_frame
	# The audio mixer releases the last voice buffer after the scene is freed.
	var drain_until:=Time.get_ticks_msec()+230
	while Time.get_ticks_msec()<drain_until:await process_frame
	await super.finish_test(label_text)
