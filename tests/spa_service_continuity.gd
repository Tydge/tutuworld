extends "res://tests/spa_resident_journey.gd"
## Exercise the town's real capabilities while its ordinary neighbours visit the baths.
const Access=preload("res://scripts/city/conversation_access.gd")
const DB=preload("res://scripts/services/game_data.gd")
const Solutions=preload("res://tests/jade_game_solutions.gd")
const ExpectedOrdinary={"city":5,"valley":2,"icefield":5,"jade":26,"aegean":22}

func result_name() -> String:return "SPA_SERVICE_CONTINUITY_RESULT"

func watch_island(map_id:String) -> void:
	# Tools and garments are permanent purchases. Give each island its own new shopper
	# so a tool bought in another town cannot turn the last two local offers into "owned".
	if not check(session.create_character("柜台访客"+str(Maps.IDS.find(map_id)+1),"bunny","scarf_red").ok,map_id+" 新访客以独立随身物品逛原有商店"):return
	session.state().map_id=map_id;session.set_testing_time(14,10);session.state().coins=60000
	var gate:=Sites.outside(map_id);session.set_player_position(gate)
	change_scene_to_file(Maps.scene(map_id));await scene_changed
	var world:Node3D=current_scene
	while world.preparing or not world.navigation.ready_for_paths:await physics_frame
	var roles:=ServiceRoles.split(world);var desks:Dictionary={};var originals:Dictionary={}
	for actor:CharacterBody3D in world.npcs:
		var id:=str(actor.name);originals[id]=actor
		if roles.protected.get(id,"").begins_with("shop/") or id=="SnowBaker":desks[id]=actor.position
	if not check(roles.residents.size()==ExpectedOrdinary[map_id],map_id+" 实际登记的无服务岗位居民有 "+str(roles.residents.size())+" 位"):return
	var forbidden:Dictionary={};var departures:Dictionary={};var alternate:Dictionary={};var farthest:=0.
	var largest_desk_drift:=0.;var used:Dictionary={};var receipts:Array=[];var official_positions:Dictionary={}
	for tick in 2700:
		await physics_frame
		if tick%12!=0:continue
		for visit:Dictionary in session.spa_live(map_id).get("guests",[]):
			var id:=str(visit.get("resident_id",""))
			if roles.protected.has(id) or not originals.has(id):forbidden[id]=roles.protected.get(id,"unknown");continue
			if str(visit.get("key",""))!=id or (world.spa.guests.has(id) and world.spa.guests[id].actor!=originals[id]):alternate[id]=true
			if not departures.has(id):departures[id]=originals[id].position
			farthest=maxf(farthest,BathCheck.horizontal(departures[id],originals[id].position))
		for id:String in roles.protected:
			var actor:CharacterBody3D=originals[id]
			if world.targets[id].node!=actor or actor.has_meta("spa_visit") or actor.action.begins_with("spa_") or actor.head.has_node("SpaTowel"):forbidden[id]=roles.protected[id]
		for id:String in desks:largest_desk_drift=maxf(largest_desk_drift,BathCheck.horizontal(desks[id],originals[id].position))
		if tick in [360,2400] and forbidden.is_empty():
			for id:String in desks:
				if world.targets[id].kind!="shop":continue
				var purchase:Dictionary=await shop_at_original_counter(world,id,desks[id]);receipts.append(purchase)
				if purchase.get("ok",false):used[id]=int(used.get(id,0))+1
			if map_id=="jade":await hear_workshop_followup(world)
			if tick==360:await check_race_and_transport(world,official_positions)
			world.bunny.position=gate;world.bunny.velocity=Vector3.ZERO;world.bunny.reset_physics_interpolation();session.set_player_position(gate)
	var shops:=0
	for id:String in desks:
		if world.targets[id].kind=="shop":shops+=1
	check(forbidden.is_empty(),map_id+" 各工作岗位、特殊剧情与赛事人员始终留在自己的日程："+str(forbidden))
	check(largest_desk_drift<.12,map_id+" 原商铺柜台与面包师在营业期最大水平偏移 %.3f 米"%largest_desk_drift)
	check(not departures.is_empty() and farthest>3.,map_id+" 同期普通居民真正启程，实走最远 %.2f 米"%farthest)
	check(alternate.is_empty() and world.npcs.size()==originals.size(),map_id+" 同一原居民进入汤客名册，既有人口与角色节点未被替换")
	check(used.size()==shops and used.values().all(func(n):return n==2),map_id+" 在原柜台完成两次独立对话、购买、扣贝并收货，商家数 "+str(shops))
	results[map_id]={"ordinary":roles.residents,"protected":roles.protected,"observed_ordinary":departures.keys(),"departed_or_duplicate_services":forbidden,"unused_or_replaced_actors":alternate,"longest_ordinary_walk_m":farthest,"maximum_fixed_counter_drift_m":largest_desk_drift,"purchases":receipts,"station_locations":official_positions}

func key_e() -> void:
	for down in [true,false]:
		var event:=InputEventKey.new();event.keycode=KEY_E;event.physical_keycode=KEY_E;event.pressed=down
		Input.parse_input_event(event);Input.flush_buffered_events();await physics_frame

func move_to_target(world:Node3D,id:String,origin:Vector3) -> bool:
	var target:Dictionary=world.targets[id]
	for displacement:Vector3 in [Vector3(0,0,1.2),Vector3(0,0,-1.2),Vector3(1.2,0,0),Vector3(-1.2,0,0),Vector3(.7,0,.75),Vector3(-.7,0,.75),Vector3.ZERO]:
		var point:=origin+displacement+Vector3.UP*.04
		world.bunny.position=point;world.bunny.velocity=Vector3.ZERO;world.bunny.reset_physics_interpolation();session.set_player_position(point)
		await physics_frame;world.update_target()
		if world.current_target==id and (not target.kind in ["npc","shop"] or Access.can_talk(world,world.bunny,target)):return true
	return false

func shop_at_original_counter(world:Node3D,id:String,original:Vector3) -> Dictionary:
	var result:={"id":id,"ok":false};var hud:CanvasLayer=world.hud
	if not check(await move_to_target(world,id,original),id+" 玩家从原有柜台正面能找到同一店主"):return result
	await key_e()
	if not check(world.talking_npc==id,id+" 按 E 可找本人说话"):return result
	await key_e()
	if not check(hud.mode=="shop" and hud.shop==world.targets[id].shop and hud.overlay.visible,id+" 再次按 E 打开本店真实货架"):return result
	var item:="";var button:Button
	for sku:String in hud.shop_rows:
		var buy:Button=hud.shop_rows[sku].get("buy")
		if is_instance_valid(buy) and not buy.disabled:item=sku;button=buy;break
	if not check(not item.is_empty(),id+" 营业货架有可购买商品"):hud.close_panel();return result
	var coins:int=session.state().coins;var count_:int=session.authority.count(item)
	button.pressed.emit();await physics_frame
	var paid:int=coins-int(session.state().coins)
	var gained:int=session.authority.count(item)-count_
	result={"id":id,"item":item,"paid":paid,"received":gained,"ok":paid==int(DB.item(item).price) and gained==1}
	check(result.ok,id+" 从原店主货架实际付费与收货 "+str(item));hud.close_panel();await physics_frame
	return result

func hear_workshop_followup(world:Node3D) -> void:
	var station:="jade:weave:Trade"
	if not check(await move_to_target(world,station,world.targets[station].position),"来到原织坊工位可继续领既有工作"):return
	var base_round:int=session.state().jade_visits.rounds.get("weave",0)
	await key_e()
	if not check(world.hud.mode=="jade_game","从织坊工位进入实际任务"):return
	var table:Node=world.hud.content.get_child(-1)
	for move in Solutions.solution(table.board):table.press(int(move))
	await physics_frame
	check(table.received and int(session.state().jade_visits.rounds.get("weave",0))==base_round+1 and "weave" in session.state().jade_visits.marks,"实际完成织坊委托并取得本轮回执，温泉营业不中断")
	world.hud.close_panel();await physics_frame
	# Let the last weaving motion complete as it would on the walk to the craftswoman.
	for tick in 90:
		if world.bunny.action.is_empty():break
		await physics_frame
	var id:="JadeCitizen_2";var actor:CharacterBody3D=world.targets[id].node
	if not check(await move_to_target(world,id,actor.position),"玉京织工在原有街坊日程上仍可被找到"):return
	await key_e()
	check(world.talking_npc==id and not str(world.dialogue_text).is_empty(),"正在经营温泉时同一位工坊剧情居民可以重复交谈")
	if base_round==0:check(world.dialogue_text==ServiceRoles.JadePeople.AFTER_WORK[id][1],"织工青梭本人回应刚刚在实际工位完成的委托")
	world.end_dialogue();await physics_frame

func check_race_and_transport(world:Node3D,positions:Dictionary) -> void:
	var marshal:Dictionary=world.targets["kart_marshal"];var dock:Dictionary=world.targets["boat"]
	positions["marshal"]=str(marshal.node.global_position);positions["ferry"]=str(dock.position)
	check(marshal.node==world.scenery.get_node("KartMarshal") and marshal.node.global_position.distance_to(marshal.position)<.05 and dock.kind=="boat",world.map_id+" 原发车员与渡船入口都保有固定位点")
	if not check(await move_to_target(world,"kart_marshal",marshal.position),world.map_id+" 在原来旗站仍可找到发车员"):return
	await key_e();check(world.hud.overlay.visible and world.hud.mode=="kart",world.map_id+" 温泉有普通住客时可从原发车员打开报名")
	world.hud.close_panel();await physics_frame
