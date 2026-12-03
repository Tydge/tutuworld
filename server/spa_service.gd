extends "res://scripts/spa/baths.gd"
## The game thread serializes commands and atomically saves the tip jar, purchases and claimant's wallet together.
var manager: Node
var elapsed := 0.0
var cached_motion := {}

func apply(peer_id: int, request: Dictionary, verb: String, args: Dictionary) -> Dictionary:
	var id: String = manager.peers[peer_id].character
	var a: RefCounted = manager.actors[id]
	var map_id: String = a.state.map_id
	var pawn: CharacterBody3D = manager.pawns[id]
	var token := str(request.get("id",""))
	if verb == "spa_ping":return leased(map_id,manager.spa_site(map_id),a,verb,args)
	if not token.is_empty() and a.seen_commands.has(token):return a.seen_commands[token].duplicate(true)
	if not manager.building.owned_site(id).is_empty() or manager.kart.membership.has(id):return Rules.fail("请先结束其他施工或比赛。")
	if verb in ["spa_begin","spa_use"] and (not a.job.is_empty() or not a.state.get("net_pose",{}).is_empty()):return Rules.fail("请先结束当前互动。")
	var old_coins := int(a.state.coins)
	var old_stamina := float(a.state.stamina)
	var old_site: Dictionary = manager.spa_site(map_id).duplicate(true)
	var old_uses := active_uses(map_id).duplicate(true)
	var old_leases := leases.duplicate(true)
	# Resolve an exit before releasing its seat. A second guest may have walked in front of the facility.
	var landing := {}
	if verb == "spa_leave" and old_uses.has(id):
		var use:Dictionary=old_uses[id]
		var valid_spot:=func(p:Vector3):return exit_allowed(map_id,old_site,use,p)
		if Catalog.ITEMS[use.kind].group=="pool":
			# A bather stands where their feet already are. Another reserved seat
			# beside them is valid, even inside the general-purpose spawn margin.
			landing=manager.safe_position(map_id,point(use.exit),id,pawn,valid_spot,1,pool_standing_room.bind(map_id,id,use.id))
		else:
			landing=manager.safe_position(map_id,point(use.exit),id,pawn,valid_spot)
		if landing.is_empty():return Rules.fail("身旁有些挤，请等一等再起身。")
	var result := command(manager.state().spa_sites,a,pawn.position,verb,args)
	if not result.ok:return result
	var evacuations := {}
	if verb == "spa_begin":
		evacuations = plan_evacuation(map_id)
		if not evacuations.ok:
			leases = old_leases
			return evacuations
		if evacuations.players.has(id):result.position = arr(evacuations.players[id])
	if verb == "spa_leave":result.position = arr(landing.position)
	if not token.is_empty():a.seen_commands[token] = result.duplicate(true)
	if verb in ["spa_finish","spa_collect"] or a.state.coins != old_coins or a.state.stamina != old_stamina:
		var records_before: Dictionary = manager.records.duplicate()
		if not manager.save_world():
			manager.records = records_before
			manager.state().spa_sites[map_id] = old_site
			a.state.coins = old_coins; a.state.stamina = old_stamina
			leases = old_leases; uses[map_id] = old_uses
			a.seen_commands.erase(token)
			return Rules.fail("温泉进度未能保存，本次操作没有生效。")
	if a.seen_commands.size() > 512:a.seen_commands.erase(a.seen_commands.keys()[0])
	match verb:
		"spa_begin":
			close_grounds(map_id)
			for other in evacuations.players:
				evacuate(other,evacuations.players[other])
				if other != id:
					var remote_id: int = manager.pawns[other].get_meta("peer_id",0)
					manager.send(remote_id,{"type":"event","event":{"type":"notice","ok":true,"message":"温泉正在施工，已将你送到门廊。"}})
			for npc: CharacterBody3D in evacuations.residents:
				npc.stand_up(evacuations.residents[npc]); npc.velocity=Vector3.ZERO
			pawn.can_move=false; pawn.velocity=Vector3.ZERO; pawn.reset_network_motion()
		"spa_finish", "spa_cancel":
			pawn.can_move=true; pawn.reset_network_motion()
		"spa_use":
			var anchor := Transform3D(Basis(Vector3.UP,result.yaw),point(result.position))
			if result.kind in ["sauna","massage","footbath","lounger","scrub","bench"]:pawn.sit_on_surface(anchor)
			else:pawn.sit_on(anchor)
			a.state.net_pose={"kind":"spa","target":result.id,"facility":result.kind,"slot":result.slot,"action":result.action,"exit":uses[map_id][id].exit}
			a.state.player_position=arr(pawn.position); pawn.reset_network_motion()
		"spa_leave":
			pawn.stand_up(landing.position); pawn.reset_network_motion()
			a.state.net_pose={}; a.state.player_position=result.position
	if verb in ["spa_begin", "spa_finish", "spa_cancel"]:
		sync_grounds(map_id)
	# Public results and capacities are visible before a second player acts.
	refresh(map_id,peer_id)
	return result

func pool_standing_room(at:Vector3,map_id:String,id:String,pool:String) -> bool:
	var pawn:CharacterBody3D=manager.pawns[id]
	var neighbors:Array=manager.maps[map_id].npcs.duplicate()
	for other_id:String in manager.pawns:
		if other_id==id or manager.kart.membership.has(other_id) or manager.actors[other_id].state.map_id!=map_id:continue
		if active_uses(map_id).get(other_id,{}).get("id","")==pool:continue
		neighbors.append(manager.pawns[other_id])
	for neighbor:CharacterBody3D in neighbors:
		if not neighbor.visible or neighbor.sleeping or absf(at.y-neighbor.position.y)>2.6:continue
		if neighbor.has_meta("spa_visit") and neighbor.seated and clock(map_id).guests.any(func(g:Dictionary):return g.actor==neighbor and g.id==pool and g.phase=="use"):continue
		var width:float=pawn.rig_profile.head_radii.x+neighbor.rig_profile.head_radii.x+.035
		if Vector2(at.x-neighbor.position.x,at.z-neighbor.position.z).length_squared()<width*width:return false
	return true

func sync_grounds(map_id: String) -> void:
	var grounds: Node3D = manager.maps[map_id].spa
	grounds.refresh_layout()
	grounds.sync_closure(builder(map_id))

func evacuate(id: String, position_: Vector3) -> void:
	var a: RefCounted = manager.actors[id]
	var pawn: CharacterBody3D = manager.pawns[id]
	a.execute({"verb":"cancel"}); manager.release_all(id)
	manager.clear_home_bed(a.state.map_id,pawn)
	pawn.stand_up(position_); pawn.work_align_active=false; pawn.reset_network_motion()
	a.sleeping=false; a.state.net_pose={}; a.state.rest_mode=""; a.state.rest_bed=""; a.state.player_position=arr(position_)

func outside(map_id: String, id: String, pawn: CharacterBody3D, reserved: Array) -> Dictionary:
	var accept := func(p: Vector3):
		return Sites.on_deck(map_id,p) and not Sites.within(map_id,p,.65) and reserved.all(func(other: Vector3):return other.distance_to(p)>1.85)
	for i in range(20):
		var found: Dictionary = manager.safe_position(map_id,Sites.outside(map_id,i),id,pawn,accept,4)
		if not found.is_empty():return found
	return {}

func plan_evacuation(map_id: String) -> Dictionary:
	var players := {}
	var residents := {}
	var reserved := []
	for id: String in manager.pawns:
		var pawn: CharacterBody3D = manager.pawns[id]
		if manager.actors[id].state.map_id != map_id or not Sites.within(map_id,pawn.position,.55):continue
		var found := outside(map_id,id,pawn,reserved)
		if found.is_empty():return Rules.fail("门廊暂时没有足够的空位，请稍等片刻再开工。")
		players[id] = found.position; reserved.append(found.position)
	for npc: CharacterBody3D in manager.maps[map_id].npcs:
		if not Sites.within(map_id,npc.position,.55):continue
		var found := outside(map_id,str(npc.name),npc,reserved)
		if found.is_empty():return Rules.fail("有位居民还在园内，门廊暂时没有落脚点。")
		residents[npc] = found.position; reserved.append(found.position)
	return {"ok":true,"players":players,"residents":residents}

func refresh(map_id: String, except_peer := -1) -> void:
	cached_motion.erase(map_id)
	for peer_id in manager.peers:
		var id: String = manager.peers[peer_id].character
		if peer_id != except_peer and manager.actors.has(id) and manager.actors[id].state.map_id == map_id:manager.send_snapshot(peer_id)

func update(delta: float) -> void:
	elapsed += delta
	if elapsed < .1:return
	delta = minf(elapsed,.35); elapsed = 0.
	for map_id in leases.keys():
		if Time.get_ticks_msec() <= int(leases[map_id].expires):continue
		var id: String = leases[map_id].owner
		release(id)
		sync_grounds(map_id)
		if manager.pawns.has(id):manager.pawns[id].can_move=true; manager.pawns[id].reset_network_motion()
		refresh(map_id)
	var occupied := {}
	for id in manager.actors:
		if not manager.kart.membership.has(id):
			occupied[manager.actors[id].state.map_id] = true
	# Empty maps retain the trip and the original NPC. Both resume in the same
	# positions when someone returns, as ordinary street life already does.
	for map_id: String in occupied:
		if step(map_id,manager.spa_site(map_id),delta):manager.save_timer = 10.
		cached_motion[map_id] = visits[map_id].packed()

func snapshot(map_id: String, peer: Dictionary) -> Dictionary:
	var layout: Dictionary = manager.spa_site(map_id)
	var summary := {"revision":layout.revision, "tips":layout.tips, "visits":layout.visits}
	if peer.get("spa_map","") != map_id or int(peer.get("spa_revision",-1)) != int(layout.revision):
		summary.elements=layout.elements; summary.stock=layout.stock
		peer.spa_map=map_id; peer.spa_revision=int(layout.revision)
	return {"site":summary,"live":live(map_id)}
