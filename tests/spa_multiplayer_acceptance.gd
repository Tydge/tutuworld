extends "res://tests/two_player_world.gd"
## Two ordinary game clients build the same public bath and try to claim one box simultaneously.
const Session = preload("res://scripts/services/session.gd")
const Catalog = preload("res://scripts/spa/catalog.gd")
const Sites = preload("res://scripts/spa/sites.gd")
const Wardrobe=preload("res://tests/kart_wardrobe_fixture.gd")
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
		if is_instance_valid(current_scene):
			current_scene.queue_free()
			await process_frame
			await process_frame
	else:
		await shared_bath()
	await finish_test("SPA_MULTIPLAYER_RESULT")

func join_spa_player(index: int) -> bool:
	var player := Session.new()
	player.name = "Session" if index==0 else "SpaClient%d" % index
	root.add_child(player)
	players.append(player)
	player.ensure_remote()
	clients[index] = player.remote
	if not check(await player.remote.ensure_connected(endpoint),"真实温泉客户端 %d 建立本机连接" % index): return false
	server.peers[server.serial].account = "spa-acceptance-%d" % index
	player.transport_mode = "remote_authority"
	player.server_endpoint = endpoint
	var result: Dictionary = await player.create_online_character("温泉验收%d" % index,["panda","bunny"][index],"scarf_red")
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
	var resident: CharacterBody3D = server.maps[MAP].npcs[0]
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
	for index in 2:
		var expected: int = server.actors[ids[index]].state.coins
		check(players[index].state().coins==expected,"领取后客户端 %s 的个人钱包与服务器一致"%index)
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
	stand(1,pose*Vector3(0,.09,0))
	if not await wait_for(func():return other.head.has_node("SpaTowel") and not Wardrobe.dressed(other),"局域网客户端能看见另一玩家光走进水域时脱装、出现头巾"):return
	var joined:Dictionary=await players[1].spa_request("spa_use",{"id":spring.id})
	if not check(joined.get("ok",false),"第二人通过正常网络指令坐泡"):return
	if not await wait_for(func():return other.action=="spa_bathe" and other.head.has_node("SpaTowel"),"旁观端播放另一位玩家的真实泡汤动作"):return
	await scene.spa.use(spring.id)
	if not await wait_for(func():return not scene.spa.local_use.is_empty() and scene.bunny.action=="spa_bathe","持有控制权的客户端也能同时坐在池内"):return
	check(scene.spa.local_use.slot!=joined.slot,"两人共用一池时分到不同位置")
	scene.hud.toggle_photo()
	var camera:=Camera3D.new();scene.add_child(camera);camera.current=true
	camera.position=pose*Vector3(3.8,3.7,6.5)
	camera.look_at(pose*Vector3(0,1.0,-.4));camera.fov=47.
	for i in 16:await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(Evidence.output_dir().path_join("two-online-bathers.png"))==OK,"留存局域网双人同池无 HUD 实机截图")
	var left:Dictionary=await players[1].spa_request("spa_leave")
	check(left.get("ok",false),"第二名玩家可主动退出共享温泉")
	await wait_for(func():return not other.head.has_node("SpaTowel") and Wardrobe.dressed(other),"远端衣帽和原染印在离池后同步完整恢复")
	await scene.spa.leave()
	await wait_for(func():return not scene.bunny.seated and scene.spa.local_use.is_empty(),"本地玩家也可以正常起身")
	if not await wait_for(func():return not scene.spa.guests.is_empty(),"公共居民也会出现在联网客户端的温泉"):return
	var visitor:Dictionary=scene.spa.guests.values()[0]
	var first:Vector3=visitor.actor.position
	await wait_for(func():return is_instance_valid(visitor.actor) and first.distance_to(visitor.actor.position)>.48,"联网客户端可见公共访客从入口步行进园")
	await walking_replica(scene,other)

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
	var pending_reconnect:=false
	for player:Node in players:
		if is_instance_valid(player):
			pending_reconnect=pending_reconnect or player.reconnecting
			await player.leave_online()
	# Reconnect uses a two-second SceneTreeTimer. An intentional disconnect
	# in the lease test must let the cancelled coroutine resume before exit.
	if pending_reconnect:await create_timer(2.1).timeout
	await super.finish_test(label_text)
