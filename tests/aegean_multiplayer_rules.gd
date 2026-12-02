extends SceneTree
## Two local WebSocket peers board, shop and build in the same saved town.
const Server = preload("res://server/world_server.gd")
const Transport = preload("res://scripts/services/remote_transport.gd")
const Routes = preload("res://scripts/services/map_routes.gd")
const Land = preload("res://scripts/building/parcels.gd")
const Layout = preload("res://scripts/building/layout.gd")
const Plans = preload("res://scripts/building/templates.gd")
const PORT := "18979"
var server: Node
var clients: Array[Node] = []
var ids: Array[String] = []
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, why: String) -> bool:
	if not ok:failures.append(why)
	print("PASS " if ok else "FAIL ",why)
	return ok

func place(i: int, pos: Vector3) -> void:
	var pawn: CharacterBody3D = server.pawns[ids[i]]
	pawn.position = pos
	pawn.velocity = Vector3.ZERO
	pawn.reset_network_motion()
	pawn.reset_physics_interpolation()

func join(i: int) -> bool:
	var client: Node = clients[i]
	if not await client.ensure_connected("ws://127.0.0.1:"+PORT):return false
	server.peers[server.serial].account = "caldera-"+str(i)
	var result: Dictionary = await client.request("join",{"character":ids[i]})
	return result.ok

func run() -> void:
	OS.set_environment("TUTU_GAME_PORT",PORT)
	OS.set_environment("TUTU_STATE_DIR",ProjectSettings.globalize_path("res://.qa-artifacts/aegean-peers-"+str(Time.get_ticks_usec())))
	Engine.max_fps = 60
	server = Server.new()
	root.add_child(server)
	while not server.ready_for_players:await process_frame
	for i in 2:
		var account := "caldera-"+str(i)
		var record: Dictionary = server.create_character(account,{"name":"蓝穹访客"+str(i),"species":["bunny","panda"][i],"starter":"bow_rose"})
		ids.append(record.character)
		clients.append(Transport.new())
		root.add_child(clients[i])
		if not check(await join(i),"Join isolated account "+str(i)):await finish();return
		var dock := Routes.dock("city")
		place(i,Vector3(dock.x,.1,dock.y))
		var old_coins: int = server.actors[ids[i]].state.coins
		var result: Dictionary = await clients[i].request("travel",{"destination":"aegean"})
		if not check(result.ok and server.actors[ids[i]].state.map_id=="aegean" and server.actors[ids[i]].state.coins==old_coins-10,"Both travellers reach Blue Caldera for one fare each"):await finish();return
	var town: Node3D = server.maps.aegean
	# A bystander receives both the gesture and its cancellation on the neutral reply.
	var speaker: Node3D = town.targets.CalderaCitizen0.node
	var seen := {}
	clients[1].message_received.connect(func(message: Dictionary):
		if message.get("type")!="motion":return
		for actor: Dictionary in message.actors:
			if actor.id==speaker.name:seen.merge(actor,true))
	for expected: String in ["point",""]:
		place(0,speaker.position+Vector3.BACK*.9)
		var talk: Dictionary = await clients[0].request("talk",{"target":str(speaker.name)})
		if not check(talk.ok and not str(talk.get("line","")).is_empty(),"Talk to the harbour pilot"):break
		check(speaker.emote==expected,"The pilot gestures only when describing the tide mark")
		var revision: int = speaker.emote_revision
		server.broadcast_motion()
		var until := Time.get_ticks_msec()+2500
		while int(seen.get("emote_revision",-1))<revision and Time.get_ticks_msec()<until:await process_frame
		check(seen.get("emote_revision",-1)==revision and seen.get("emote") == expected,"Second traveller sees the same gesture state")
		await clients[0].request("end_talk",{"target":str(speaker.name)})
	var tailor: Node3D = town.targets.CalderaSeller_clothes.node
	var garments := ["aegean_laurel","aegean_fillet","aegean_chiton","aegean_peplos","aegean_coin","aegean_beads"]
	for i in garments.size():
		var traveller := i % 2
		place(traveller,tailor.position+Vector3(0,.05,1.0))
		var buy: Dictionary = await clients[traveller].request("buy",{"shop":"clothes","item":garments[i]})
		check(buy.ok and server.actors[ids[traveller]].count(garments[i])==1,"Buy "+garments[i]+" at the weaver's counter: "+str(buy.get("message","")))
		var wear: Dictionary = await clients[traveller].request("equip",{"slot":["head","head","body","body","neck","neck"][i],"item":garments[i]})
		check(wear.ok and garments[i] in server.actor_packet(ids[traveller]).equipment.values(),"Wear "+garments[i]+" in the public character state")
	var plots: Array = Land.ids_for("aegean")
	check(plots.size()==4,"Four residential parcels")
	for i in plots.size():
		var who := i%2
		var plot: String = plots[i]
		place(who,Land.sign_position(plot)+Vector3(0,.04,1.1))
		var purchase: Dictionary = await clients[who].request("buy_land",{"parcel_id":plot})
		check(purchase.ok and Land.owner(server.state(),plot)==ids[who],"Buy "+plot+" on the island: "+str(purchase.get("message","")))
		if i >= 3 or not purchase.ok:continue
		var opened: Dictionary = await clients[who].request("build_begin",{"parcel_id":plot})
		if not check(opened.ok,"Start building "+plot):continue
		var plan: String = ["aegean_terrace","aegean_vault","aegean_dome"][i]
		var draft := Layout.merge_template(Layout.empty("aegean"),Plans.player_sample(plan),Land.bounds(plot).get_center(),90. if i==1 else 0.)
		var built: Dictionary = await clients[who].request("build_finish",{"parcel_id":plot,"lease":opened.lease,"expected_revision":0,"elements":draft.elements})
		check(built.ok,"Publish editable "+plan+" over WebSocket: "+str(built.get("message","")))
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(server.save_path))
	check(saved.world.aegean_build_layout.elements.size()>0 and saved.world.build_layout.elements.is_empty(),"The world file keeps the island buildings on their own map")
	check(saved.world.land_parcels.plots.size()==4,"Four purchased lots persist")
	clients[0].close()
	var deadline := Time.get_ticks_msec()+4000
	while server.actors.has(ids[0]) and Time.get_ticks_msec()<deadline:await process_frame
	if check(await join(0),"Reconnect the same builder"):
		check(server.actors[ids[0]].state.map_id=="aegean" and server.actors[ids[0]].count(garments[0])==1 and Land.owner(server.state(),plots[0])==ids[0],"Reconnect preserves island, garment and land")
	var arrival := Routes.arrival("aegean")
	place(1,Vector3(arrival[0],arrival[1],arrival[2]))
	var balance: int = server.actors[ids[1]].state.coins
	var home: Dictionary = await clients[1].request("travel",{"destination":"city"})
	check(home.ok and server.actors[ids[1]].state.map_id=="city" and server.actors[ids[1]].state.coins==balance,"Return to the island city by the free ferry")
	await finish()

func finish() -> void:
	for client in clients:client.close()
	await process_frame
	server.listener.stop()
	server.queue_free()
	await process_frame
	print("AEGEAN_MULTIPLAYER_RESULT failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
