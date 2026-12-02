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
		landing = manager.safe_position(map_id,point(old_uses[id].exit),id,pawn,func(p: Vector3):return Sites.within(map_id,p))
		if landing.is_empty():return Rules.fail("出口有人，请稍等一下再起身。")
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
	var observed := {}
	for id in manager.actors:
		if manager.kart.membership.has(id):continue
		var map_id: String = manager.actors[id].state.map_id
		if manager.pawns[id].position.distance_squared_to(Sites.center(map_id)) < 62.*62.:observed[map_id] = true
	for map_id in visits:
		if not observed.has(map_id) and not visits[map_id].guests.is_empty():visits[map_id].reset(); cached_motion.erase(map_id)
	for map_id in observed:
		if step(map_id,manager.spa_site(map_id),delta):manager.save_timer = 10.
		cached_motion[map_id] = visits[map_id].packed() if visits.has(map_id) else []

func snapshot(map_id: String, peer: Dictionary) -> Dictionary:
	var layout: Dictionary = manager.spa_site(map_id)
	var summary := {"revision":layout.revision, "tips":layout.tips, "visits":layout.visits}
	if peer.get("spa_map","") != map_id or int(peer.get("spa_revision",-1)) != int(layout.revision):
		summary.elements=layout.elements; summary.stock=layout.stock
		peer.spa_map=map_id; peer.spa_revision=int(layout.revision)
	return {"site":summary,"live":live(map_id)}
