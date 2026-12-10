extends Node
const Authority=preload("res://scripts/services/local_authority.gd")
const DB=preload("res://scripts/services/game_data.gd")
const Animals=preload("res://scripts/characters/animal_factory.gd")
const Catalog=preload("res://scripts/characters/animal_catalog.gd")
const Release=preload("res://scripts/services/release.gd")
const Codec=preload("res://scripts/services/packet_codec.gd")
const MapRoutes=preload("res://scripts/services/map_routes.gd")
const FurnitureAccess=preload("res://scripts/city/furniture_access.gd")
const Storeys=preload("res://scripts/building/storeys.gd")
const EmoteMotion=preload("res://scripts/characters/emote_motion.gd")
const LEAVE_SAVE_FAILED := "进度暂未保存成功，你仍在岛上。请稍后再试。"
var kart=preload("res://server/kart_service.gd").new()
var spa = preload("res://server/spa_service.gd").new()
var building=preload("res://server/building_service.gd").new()
var built_room: Node3D
var aegean_built_room: Node3D
var jade_built_room: Node3D
var icefield_built_room: Node3D
const Land=preload("res://scripts/building/parcels.gd")
const BuildingFactory=preload("res://scripts/building/module_factory.gd")
const BuildingSync=preload("res://scripts/building/world_sync.gd")
var world=Authority.new()
var peers: Dictionary={}
var records: Dictionary={}
var actors: Dictionary={}
var pawns: Dictionary={}
var maps: Dictionary={}
var locks: Dictionary={}
var care_history: Dictionary={}
var doors: Dictionary={}
var epoch:=0.0
var listener:=TCPServer.new()
var serial:=0
var ready_for_players:=false
var movement_timer:=0.0
var motion_slot := 0
var motion_slots := 3
var sent_join_snapshot := false
var waiting_to_join: Array[int] = []
var snapshot_timer:=0.0
var snapshot_cursor:=0
var save_timer:=0.0
var last_wall:=0.0
var save_path: String
var auth_url: String
var clock_alignment: Dictionary={}
var building_updating:=false
var finish_queue: Array[Dictionary]=[]
var publishing_views: Dictionary={}
var admin_timer:=0.0
var metrics_timer:=0.0
var metrics_frames:=0
var metrics_max_frame:=0.0
var metrics_elapsed:=0.0
var metrics_last_usec:=0
var last_frame_phases:PackedInt64Array
var slow_frame_logged_at:=0
const Checkpoint = preload("res://server/world_checkpoint.gd")
var checkpoint=Checkpoint.new()
func _exit_tree() -> void:
	if ready_for_players:
		checkpoint.finish(save_path,true)
		if (not actors.is_empty() or save_timer>=10.) and not save_world():
			push_error("Unable to save world on shutdown")
		kart.save_heats()

func state() -> Dictionary:return world.state
func spa_site(map_id: String) -> Dictionary:return world.state.spa_sites[map_id]
func spa_live(map_id: String) -> Dictionary:return spa.live(map_id)
func spa_available() -> bool:return true
func spa_builder(map_id: String) -> String:return spa.builder(map_id)
func _ready() -> void:
	var directory:=OS.get_environment("TUTU_STATE_DIR")
	if directory=="":directory="user://multiplayer-server"
	DirAccess.make_dir_recursive_absolute(directory)
	save_path=directory.path_join("world.json")
	auth_url="http://127.0.0.1:"+env("TUTU_AUTH_PORT","18892")+"/"
	building.manager=self
	spa.manager=self
	if not load_world():
		push_error("Existing world and backup failed validation. Refusing to overwrite saved progress.")
		get_tree().quit(2)
		return
	kart.restore(directory.path_join("kart-heats.json"),records)
	world.state.building_sites={}
	for id in preload("res://scripts/services/map_routes.gd").IDS:
		var viewport:=SubViewport.new();viewport.own_world_3d=true;viewport.size=Vector2i(16,16)
		viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED;add_child(viewport)
		var host=load("res://server/"+id+"_host.gd").new()
		host.map_id=id;host.manager=self;viewport.add_child(host);maps[id]=host
	await get_tree().physics_frame
	await get_tree().physics_frame
	for map_id in ["city","icefield","jade","aegean"]:
		BuildingSync.apply(maps[map_id],Land.layout_for(world.state,map_id),building_room(map_id),false)
	apply_door_states()
	if epoch<=0:epoch=Time.get_unix_time_from_system();world.state.time=0
	var now:=Time.get_unix_time_from_system()
	world.tick(maxf(0,now-epoch-float(world.state.time)))
	last_wall=now
	if not save_world():push_error("World storage is not writable");get_tree().quit(2);return
	# Complete the five navigation builds before the first players can enter.
	while maps.values().any(func(host):return not host.navigation.ready_for_paths):
		await get_tree().process_frame
	var error:=listener.listen(int(env("TUTU_GAME_PORT","18891")),"127.0.0.1")
	if error!=OK:push_error("Game socket failed");get_tree().quit(3);return
	ready_for_players=true
	print("TUTU_SERVER_READY version=",Release.VERSION," build=",Release.BUILD)
func env(key: String,fallback: String) -> String:
	var value:=OS.get_environment(key)
	return fallback if value=="" else value
func load_world() -> bool:
	var found := false
	var data: Dictionary={}
	for path in [save_path,save_path+".bak"]:
		if not FileAccess.file_exists(path):continue
		found = true
		var raw=JSON.parse_string(FileAccess.get_file_as_string(path))
		if Checkpoint.valid_save(raw):
			data=raw
			if path!=save_path:push_warning("Recovering world from the previous verified backup.")
			break
	if data.is_empty():return not found
	epoch=float(data.epoch);records=data.get("characters",{});care_history=data.get("care_history",{});doors=data.get("doors",{})
	clock_alignment=data.get("clock_alignment",{})
	var resources: Dictionary=world.state.resources
	var default_plots: Dictionary=world.state.plots
	world.state.merge(data.world,true)
	world.state.spa_sites=preload("res://scripts/spa/rules.gd").normalize(data.world.get("spa_sites",{}))
	default_plots.merge(world.state.plots,true);world.state.plots=default_plots
	resources.merge(world.state.resources,true)
	world.state.resources=resources
	world.state.build_layout=preload("res://scripts/building/layout.gd").normalize(data.world.get("build_layout",{}),"city")
	world.state.aegean_build_layout=preload("res://scripts/building/layout.gd").normalize(data.world.get("aegean_build_layout",{}),"aegean")
	world.state.jade_build_layout=preload("res://scripts/building/layout.gd").normalize(data.world.get("jade_build_layout",{}),"jade")
	world.state.icefield_build_layout=preload("res://scripts/building/layout.gd").normalize(data.world.get("icefield_build_layout",{}),"icefield")
	world.state.land_parcels=preload("res://scripts/building/parcels.gd").normalize(data.world.get("land_parcels",{}))
	for record in records.values():
		for key in ["build_layout","icefield_build_layout","jade_build_layout","aegean_build_layout","land_parcels","building_sites","building_revision","winter_outfits","spa_sites"]:record.erase(key)
		for token in record.get("seen",{}).keys():
			if record.seen[token].has("lease"):record.seen.erase(token)
		record.rest_mode="";record.rest_bed="";record.net_pose={}
		migrate_valley_record(record)
	return true
func migrate_valley_record(record: Dictionary) -> void:
	var valley=preload("res://scripts/valley/valley_layout.gd")
	if int(record.get("valley_landscape_revision",1))>=valley.REVISION:return
	if record.get("map_id","city")=="valley":
		var old: Array=record.get("player_position",valley.arrival("valley"))
		var point:=valley.legacy_position(vector_from(old))
		record.player_position=vector_array(point) if valley.valid_saved_position("valley",point) else valley.arrival("valley")
	# City residents must also be marked, so their next visit is not scaled again.
	record.valley_landscape_revision=valley.REVISION
func apply_door_states() -> void:
	for map_id in maps:
		var host=maps[map_id]
		for id in host.targets:
			var row: Dictionary=host.targets[id]
			if row.kind not in ["door","home_door"] or not row.has("node"): continue
			var key: String=map_id if id=="home_door" else map_id+":"+id
			# New doors start in the model's declared state on both peers. Missing
			# history must not silently close an otherwise visibly open doorway.
			if not doors.has(key):doors[key]={"open":row.node.door_open,"target":row.node.door_target}
			var value: Dictionary=doors[key]
			row.node.door_open=value.get("open",false);row.node.door_target=float(value.get("target",0));row.node.door_tweening=true
func character_record(id: String) -> Dictionary:
	var a=actors[id]
	var record: Dictionary=a.state.duplicate()
	for key in ["plots","resources","world_id","time","net_pose","build_layout","icefield_build_layout","jade_build_layout","aegean_build_layout","land_parcels","building_sites","building_revision","winter_outfits","spa_sites"]:record.erase(key)
	record=record.duplicate(true)
	record.stamina=minf(a.stamina_max(),float(record.stamina)+a.reserved_work_stamina(a.job))
	record.rest_mode="";record.rest_bed=""
	if pawns.has(id):record.player_position=standing_exit(id)
	record.saved_at=Time.get_unix_time_from_system()
	record.seen=a.seen_commands.duplicate(true)
	for token in record.seen.keys():
		if record.seen[token].has("lease"):record.seen.erase(token)
	return record
func checkpoint_data() -> Dictionary:
	for id in actors:records[id]=character_record(id)
	return {"schema":1,"epoch":epoch,"clock_alignment":clock_alignment,"world":{"spa_sites":world.state.spa_sites,"jade_court_dismissed_day":world.state.get("jade_court_dismissed_day",-1),"winter_outfits":world.state.get("winter_outfits",{}),"time":world.state.time,"plots":world.state.plots,"resources":world.state.resources,"build_layout":world.state.build_layout,"icefield_build_layout":world.state.icefield_build_layout,"aegean_build_layout":world.state.aegean_build_layout,"jade_build_layout":world.state.jade_build_layout,"land_parcels":world.state.land_parcels,"building_revision":world.state.get("building_revision",0)},"characters":records,"care_history":care_history,"doors":doors}

func save_world() -> bool:
	return checkpoint.write(save_path,checkpoint_data())

func _process(delta: float) -> void:
	if not ready_for_players:return
	var now_usec := Time.get_ticks_usec()
	if metrics_last_usec != 0:
		var wall_delta := (now_usec - metrics_last_usec) / 1000000.0
		metrics_timer += wall_delta
		metrics_elapsed += wall_delta
		metrics_frames += 1
		metrics_max_frame = maxf(metrics_max_frame, wall_delta * 1000.0)
		if wall_delta>.05 and not actors.is_empty() and now_usec-slow_frame_logged_at>1000000 and last_frame_phases.size()==5:
			slow_frame_logged_at=now_usec
			print("NET_SLOW_FRAME gap_us=",now_usec-metrics_last_usec," sockets_us=",last_frame_phases[0],
				" activities_us=",last_frame_phases[1]," simulation_us=",last_frame_phases[2],
				" replication_us=",last_frame_phases[3]," checkpoint_us=",last_frame_phases[4])
	metrics_last_usec = now_usec
	if metrics_timer>=30:
		if not actors.is_empty():
			var queued:=0
			for pawn in pawns.values():queued+=pawn.network_queue.size()
			print("NET_SERVER players=",actors.size()," queued_inputs=",queued," frame_ms_avg=",snappedf(metrics_elapsed*1000/maxi(1,metrics_frames),.1)," frame_ms_max=",snappedf(metrics_max_frame,.1))
		metrics_timer=0;metrics_elapsed=0;metrics_frames=0;metrics_max_frame=0
	# A reconnect storm must leave time for the simulation and existing players.
	for attempt in 8:
		if not listener.is_connection_available():break
		var tcp:=listener.take_connection()
		if peers.size()>=32:tcp.disconnect_from_host();continue
		var socket:=WebSocketPeer.new();socket.inbound_buffer_size=Codec.MAX_BYTES;socket.outbound_buffer_size=Codec.MAX_BYTES
		socket.heartbeat_interval=10
		if socket.accept_stream(tcp)!=OK:continue
		serial+=1
		peers[serial]={"socket":socket,"account":"","character":"","hello":false,"authenticating":false,"last":Time.get_ticks_msec(),"chat_at":0,"burst":0,"burst_at":Time.get_ticks_msec()}
	for peer_id in peers.keys():
		if not peers.has(peer_id):continue
		var peer: Dictionary=peers[peer_id];var socket: WebSocketPeer=peer.socket
		socket.poll()
		if socket.get_ready_state()==WebSocketPeer.STATE_CLOSED:disconnect_peer(peer_id);continue
		var consumed:=0
		var requests:=0
		while socket.get_available_packet_count()>0 and consumed<64 and requests<2:
			consumed+=1;peer.last=Time.get_ticks_msec()
			if peer.last-int(peer.burst_at)>2000:peer.burst_at=peer.last;peer.burst=0
			peer.burst+=1
			if peer.burst>(150 if kart.membership.has(peer.character) else 100):socket.close(1008,"Too many requests");break
			var data:=Codec.decode(socket.get_packet())
			if data.get("type")=="request":requests+=1
			if not data.is_empty():receive(peer_id,data)
			if socket.get_ready_state()!=WebSocketPeer.STATE_OPEN:break
		# A peer which never completes the close handshake must still free its slot.
		var now_ms:=Time.get_ticks_msec()
		if socket.get_ready_state()==WebSocketPeer.STATE_CLOSING:
			if not peer.has("closing_at"):peer.closing_at=now_ms
			if now_ms-int(peer.closing_at)>2000:disconnect_peer(peer_id)
		elif now_ms-int(peer.last)>(45000 if peer.hello else 15000):
			socket.close(1001,"Connection timed out")
			disconnect_peer(peer_id)
	admit_one_player()
	var sockets_done:=Time.get_ticks_usec()
	kart.update(self,delta)
	spa.update(delta)
	var activities_done:=Time.get_ticks_usec()
	var now:=Time.get_unix_time_from_system()
	var elapsed:=maxf(0,now-last_wall);last_wall=maxf(last_wall,now)
	world.tick(elapsed)
	for id in actors.keys():tick_actor(id,elapsed)
	refresh_occupancy(delta)
	building.expire()
	var simulation_done:=Time.get_ticks_usec()
	snapshot_timer+=delta;save_timer+=delta
	send_due_motion(delta)
	send_periodic_snapshots()
	var replication_done:=Time.get_ticks_usec()
	checkpoint.finish(save_path)
	if save_timer>=10 and checkpoint.is_idle():
		save_timer=0
		checkpoint.begin(save_path,checkpoint_data())
	last_frame_phases=PackedInt64Array([sockets_done-now_usec,activities_done-sockets_done,
		simulation_done-activities_done,replication_done-simulation_done,Time.get_ticks_usec()-replication_done])
	admin_timer+=delta
	if admin_timer>=1:
		admin_timer=0
		var request:=save_path.get_base_dir().path_join("align-hour.request")
		if FileAccess.file_exists(request):
			if not clock_alignment.is_empty() or align_clock_to_hours():DirAccess.remove_absolute(request)
func admit_one_player() -> void:
	while not waiting_to_join.is_empty():
		var peer_id:int=waiting_to_join.pop_front()
		if not peers.has(peer_id):continue
		var peer:Dictionary=peers[peer_id]
		var request:Dictionary=peer.get("join_request",{})
		peer.erase("join_request")
		if request.is_empty() or peer.socket.get_ready_state()!=WebSocketPeer.STATE_OPEN:continue
		if request.account!=peer.account:
			answer(peer_id,request,fail("登录已变化，请重新选择角色。"))
		else:
			answer(peer_id,request,join_world(peer_id,request.character))
		# Spawn collision checks and a full first snapshot are kept apart.
		return

func send_due_motion(delta: float) -> void:
	# Each island keeps a 10 Hz broadcast. At 60 Hz, at most one island
	# needs packing in any frame. A late frame carries current poses only.
	var slot_seconds:=.1/float(motion_slots)
	movement_timer=minf(movement_timer+delta,slot_seconds*2.0)
	if movement_timer<slot_seconds-.000001:return
	movement_timer=maxf(0.,movement_timer-slot_seconds)
	var islands:Array[String]=[]
	for index in range(motion_slot,MapRoutes.IDS.size(),motion_slots):
		islands.append(MapRoutes.IDS[index])
	motion_slot=(motion_slot+1)%motion_slots
	if not islands.is_empty():broadcast_motion(islands)

func send_periodic_snapshots() -> void:
	# Joining already sends a full, immediate snapshot. Keep the periodic
	# timer and cursor due for the next frame instead of encoding two now.
	if sent_join_snapshot:
		sent_join_snapshot = false
		return
	const PERIOD := .75
	const SERVER_FRAMES_PER_SECOND := 30.0
	var eligible: Array[int] = []
	for peer_id: int in peers:
		var character: String = peers[peer_id].character
		if not character.is_empty() and not kart.membership.has(character) and building.owned_site(character).is_empty():
			eligible.append(peer_id)
	if eligible.is_empty():
		snapshot_timer = 0.0
		snapshot_cursor = 0
		return
	# Spread full-state compression over the cycle. Each player keeps the same
	# refresh rate, including when more clients are online than frames per cycle.
	var spacing := PERIOD / eligible.size()
	snapshot_timer = minf(snapshot_timer, PERIOD)
	var max_per_frame := ceili(eligible.size() / (PERIOD * SERVER_FRAMES_PER_SECOND))
	var due := mini(floori(snapshot_timer / spacing), max_per_frame)
	snapshot_timer -= due * spacing
	for index in due:
		snapshot_cursor %= eligible.size()
		send_snapshot(eligible[snapshot_cursor])
		snapshot_cursor += 1

func align_clock_to_hours() -> bool:
	if not clock_alignment.is_empty():return false
	var old_time: float=world.state.time
	var now:=Time.get_unix_time_from_system()
	var phase:=fposmod(now,3600)
	var day:=int(floor(old_time/3600))
	if day*3600+phase<old_time:day+=1
	var new_epoch: float=floorf(now/3600)*3600-day*3600
	var new_time: float=now-new_epoch
	var shift: float=new_time-old_time
	var previous:={"epoch":epoch,"world":world.state.duplicate(true),"records":records.duplicate(true),"actors":{}}
	for id in actors:previous.actors[id]={"time":actors[id].state.time,"food_effect":actors[id].state.food_effect.duplicate(true),"hearth_ready_at":actors[id].state.hearth_ready_at}
	for resource in world.state.resources.values():
		if not resource.available:resource.respawn_at=float(resource.respawn_at)+shift
	for id in records:
		if actors.has(id):continue
		if float(records[id].get("hearth_ready_at",0.))>old_time:records[id].hearth_ready_at=float(records[id].hearth_ready_at)+shift
		var effect: Dictionary=records[id].get("food_effect",{})
		if not effect.is_empty():effect.expires_at=float(effect.expires_at)+shift
	for a in actors.values():
		if float(a.state.hearth_ready_at)>old_time:a.state.hearth_ready_at=float(a.state.hearth_ready_at)+shift
		if not a.state.food_effect.is_empty():a.state.food_effect.expires_at=float(a.state.food_effect.expires_at)+shift
		a.state.time=new_time
	world.state.time=new_time;epoch=new_epoch
	clock_alignment={"version":1,"aligned_at":now,"shift":shift,"real_hour_game_hour":0,"real_half_hour_game_hour":12}
	if not save_world():
		epoch=previous.epoch;world.state=previous.world;records=previous.records;clock_alignment={}
		for id in actors:
			actors[id].state.time=previous.actors[id].time;actors[id].state.food_effect=previous.actors[id].food_effect;actors[id].state.hearth_ready_at=previous.actors[id].hearth_ready_at
			actors[id].state.plots=world.state.plots;actors[id].state.resources=world.state.resources
		return false
	print("TUTU_CLOCK_ALIGNED hour=00 half_hour=12")
	for peer_id in peers:
		if peers[peer_id].character!="":send_snapshot(peer_id)
	return true
func send(peer_id: int,data: Dictionary) -> void:
	if peers.has(peer_id) and peers[peer_id].socket.get_ready_state()==WebSocketPeer.STATE_OPEN:
		var socket: WebSocketPeer=peers[peer_id].socket
		if socket.put_packet(Codec.encode(data))!=OK:
			# Never silently lose a snapshot that advanced the layout cursor or a
			# transaction result. Rejoining requests a complete authoritative state.
			socket.close(1011,"Resync required")
func answer(peer_id: int,request: Dictionary,result: Dictionary) -> void:
	if peers.has(peer_id) and peers[peer_id].character!="" and (request.get("verb","") not in ["build_ping","spa_ping"] or not result.get("ok",false)):
		send_snapshot(peer_id)
		if request.get("verb","") == "join" and result.get("ok",false):sent_join_snapshot = true
	send(peer_id,{"type":"result","id":str(request.get("id","")),"result":result})
func receive(peer_id: int,data: Dictionary) -> void:
	var peer: Dictionary=peers[peer_id]
	var kind: String=str(data.get("type",""))
	if kind=="hello":
		var required:=required_release()
		if data.get("build")!=Release.BUILD or data.get("protocol")!=Release.PROTOCOL or data.get("build")!=int(required.build):
			send(peer_id,{"type":"update_required","build":required.build,"version":required.version});return
		peer.hello=true;send(peer_id,{"type":"welcome","build":Release.BUILD,"version":Release.VERSION});return
	if not peer.hello:return
	if kind=="ping":send(peer_id,{"type":"pong"});return
	if kind=="kart_loading":
		kart.loading_progress(peer.character,data);return
	if kind=="kart_input":
		kart.input(peer.character,data);return
	if kind=="motion":
		if kart.membership.has(peer.character):return
		if peer.character=="" or not pawns.has(peer.character):return
		receive_motion(peer_id,data)
		return
	var request_id:Variant=data.get("id")
	if kind!="request" or not request_id is String or request_id.length()>128 or request_id.strip_edges().is_empty():return
	if not data.get("verb") is String or data.verb.length()>64:return
	var verb:String=data.verb
	var args:Variant=data.get("args",{})
	if not args is Dictionary:return
	if peer.get("authenticating",false):
		answer(peer_id,data,fail("正在切换账号，请稍后再试。"));return
	for key in ["item","recipe","target","shop","parcel_id","lease","character","destination","username","password","token","species","starter","name","text"]:
		if args.has(key) and not args[key] is String:
			answer(peer_id,data,fail("请求格式不正确。"));return
	if verb=="equip" and not args.get("slot","") is String:
		answer(peer_id,data,fail("请求格式不正确。"));return
	if args.has("quantity"):
		var value=args.quantity
		if not (value is int or value is float) or not is_finite(float(value)) or float(value)!=floor(float(value)) or absf(float(value))>99999:answer(peer_id,data,fail("数量不正确。"));return
	if verb in ["register","login","resume"]:
		peer.erase("join_request")
		peer.authenticating=true
		authenticate(peer_id,data,verb,args);return
	if peer.account=="":answer(peer_id,data,fail("先登录，再去岛上看看吧。"));return
	if verb=="characters":answer(peer_id,data,{"ok":true,"characters":roster(peer.account)});return
	if verb=="logout":
		peer.erase("join_request")
		peer.authenticating=true
		logout_account(peer_id,data,args);return
	if verb=="create_character":answer(peer_id,data,create_character(peer.account,args));return
	if verb=="join":
		if peer.has("join_request"):
			answer(peer_id,data,fail("正在进入小岛，请稍等。"));return
		peer.join_request={"id":data.get("id",""),"verb":verb,"account":peer.account,"character":str(args.get("character",""))}
		waiting_to_join.append(peer_id)
		return
	if verb=="leave":
		peer.erase("join_request")
		var saved := leave_world(peer_id)
		answer(peer_id,data,{"ok":true} if saved else fail(LEAVE_SAVE_FAILED));return
	if peer.character=="":answer(peer_id,data,fail("请选择角色。"));return
	if verb=="chat":chat(peer_id,data,str(args.get("text","")));return
	if verb.begins_with("kart_"):
		if actors.has(peer.character) and (spa.builder(actors[peer.character].state.map_id) == peer.character or actors[peer.character].state.get("net_pose",{}).get("kind","") == "spa"):
			answer(peer_id,data,fail("请先结束温泉活动。"));return
		answer(peer_id,data,kart.command(self,peer.character,verb,args));return
	if kart.membership.has(peer.character):answer(peer_id,data,fail("请先离开比赛，再进行这项操作。"));return
	if verb=="emote":answer(peer_id,data,perform_emote(peer.character,args));return
	if verb=="build_finish":finish_building_request(peer_id,data,args);return
	answer(peer_id,data,execute_player(peer_id,data,verb,args))
func receive_motion(peer_id:int,data:Dictionary) -> void:
	var peer:Dictionary=peers[peer_id]
	var pawn=pawns[peer.character]
	var inputs:Variant=data.get("inputs")
	var generation:Variant=data.get("generation")
	if not (generation is float or generation is int) or generation!=pawn.network_generation or not inputs is Array or inputs.is_empty() or inputs.size()>12:return
	# Validate the complete batch before advancing a sequence or mutating the queue.
	# Godot JSON numbers are doubles, but Vector3 components are single precision.
	var batch: Array=[]
	var last:int=pawn.network_received
	for input in inputs:
		if not input is Dictionary:return
		var direction:Variant=input.get("direction")
		if not direction is Array or direction.size()!=3:return
		for n in direction:
			if not (n is float or n is int) or not is_finite(n) or absf(n)>1e6:return
		var seq:Variant=input.get("seq")
		if not (seq is float or seq is int) or not is_finite(seq) or seq<1 or seq>2147483647 or seq!=floorf(seq):return
		if not input.get("running",false) is bool or not input.get("jump",false) is bool:return
		if seq<=last:continue
		if seq!=last+1 or pawn.network_queue.size()+batch.size()>=120:
			pawn.reset_network_motion();send_snapshot(peer_id);return
		var limited:=Vector3(direction[0],0,direction[2]).limit_length(1)
		last=int(seq)
		batch.append({"seq":last,"direction":[limited.x,0,limited.z],"running":input.get("running",false),"jump":input.get("jump",false)})
	pawn.network_queue.append_array(batch)
	pawn.network_received=last
	if not batch.is_empty():peer.motion_at=Time.get_ticks_msec()

func perform_emote(id: String, args: Dictionary) -> Dictionary:
	var gesture: Variant = args.get("id", "")
	if not gesture is String or not EmoteMotion.is_known(gesture):
		return fail("这个动作暂时不能使用。")
	var actor = actors[id]
	var lessons := preload("res://scripts/jade/dance_lessons.gd")
	if not lessons.may_perform(actor.state,gesture):return fail(lessons.LOCKED)
	var pawn = pawns[id]
	if not pawn.can_emote() or not actor.job.is_empty() or not actor.state.get("net_pose", {}).is_empty():
		return fail("站稳并结束当前互动后再做动作。")
	pawn.trigger_emote(gesture)
	return {"ok": true}

func authenticate(peer_id: int,request: Dictionary,action: String,args: Dictionary) -> void:
	var http:=HTTPRequest.new();http.timeout=12;http.use_threads=true;add_child(http)
	var error:=http.request(auth_url+action,PackedStringArray(["Content-Type: application/json"]),HTTPClient.METHOD_POST,JSON.stringify(args))
	var result: Dictionary=fail("暂时联系不到登录服务，请稍后再试。")
	result.retryable=true
	if error==OK:
		var response: Array=await http.request_completed
		if int(response[0])==HTTPRequest.RESULT_SUCCESS and int(response[1])==200:
			var value=JSON.parse_string(response[3].get_string_from_utf8())
			if value is Dictionary:result=value
	http.queue_free()
	if not peers.has(peer_id):return
	peers[peer_id].authenticating=false
	if result.get("ok",false):
		if not leave_world(peer_id):
			answer(peer_id,request,fail(LEAVE_SAVE_FAILED));return
		peers[peer_id].account=str(result.account_id);result.erase("account_id")
		peers[peer_id].session_digest=str(result.token).sha256_text()
		result.characters=roster(peers[peer_id].account)
	answer(peer_id,request,result)
func roster(account: String) -> Array:
	var out: Array=[]
	for id in records:
		if records[id].get("account_id","")==account:
			var record: Dictionary=records[id]
			out.append({"id":id,"character_name":record.character_name,"species":record.species,"equipment":record.equipment,"clothing_designs":preload("res://scripts/appearance/clothing_designs.gd").worn(record.equipment,record.get("clothing_designs",{})),"experience":record.experience})
	return out
func logout_account(peer_id: int,request: Dictionary,args: Dictionary) -> void:
	var peer: Dictionary=peers[peer_id]
	var token:=str(args.get("token",""))
	if token.is_empty() or token.sha256_text()!=peer.get("session_digest",""):
		peer.authenticating=false
		answer(peer_id,request,fail("登录已过期，请重新登录。"));return
	if not leave_world(peer_id):
		peer.authenticating=false
		answer(peer_id,request,fail(LEAVE_SAVE_FAILED));return
	var http:=HTTPRequest.new();http.timeout=10;http.use_threads=true;add_child(http)
	var revoked:=false
	if http.request(auth_url+"logout",PackedStringArray(["Content-Type: application/json"]),HTTPClient.METHOD_POST,JSON.stringify({"token":token}))==OK:
		var response:Array=await http.request_completed
		if response[0]==HTTPRequest.RESULT_SUCCESS and response[1]==200:
			var result:Variant=JSON.parse_string(response[3].get_string_from_utf8())
			revoked=result is Dictionary and result.get("ok")==true
	http.queue_free()
	if not peers.has(peer_id):return
	peer.authenticating=false
	if not revoked:
		answer(peer_id,request,fail("暂时无法退出账号，请稍后再试。"));return
	peer.account=""
	peer.erase("session_digest")
	answer(peer_id,request,{"ok":true})
func create_character(account: String,args: Dictionary) -> Dictionary:
	var display_name: String=str(args.get("name","")).strip_edges()
	if display_name.length()<1 or display_name.length()>12:return fail("名字要有1～12个字哦。")
	for c in display_name:
		if c.unicode_at(0)<32 or c.unicode_at(0)==127:return fail("名字不能包含换行或控制字符。")
	for record in records.values():
		if str(record.character_name).nocasecmp_to(display_name)==0:return fail("岛上已经有这个名字啦。")
	var species: String=str(args.get("species","bunny"));var starter: String=str(args.get("starter",""))
	if not Catalog.supports(species) or starter not in DB.starter_clothes():return fail("请选择角色和一件初始服饰。")
	var a=Authority.new();var id:="char_"+Crypto.new().generate_random_bytes(12).hex_encode()
	a.state.merge({"player_id":id,"account_id":account,"character_name":display_name,"species":species,"coins":500,"inventory":{starter:1},"saved_at":Time.get_unix_time_from_system(),"valley_landscape_revision":preload("res://scripts/valley/valley_layout.gd").REVISION},true)
	a.state.equipment[DB.item(starter).slot]=starter
	var record: Dictionary=a.state.duplicate()
	for key in ["plots","resources","time","world_id","build_layout","icefield_build_layout","jade_build_layout","aegean_build_layout","land_parcels","building_sites","building_revision","winter_outfits","spa_sites"]:record.erase(key)
	records[id]=record
	if not save_world():records.erase(id);return fail("角色还没有保存成功，请稍后再试。")
	return {"ok":true,"character":id,"characters":roster(account)}
func join_world(peer_id: int,id: String) -> Dictionary:
	var peer: Dictionary=peers[peer_id]
	if not records.has(id) or records[id].get("account_id","")!=peer.account:return fail("找不到这位角色。")
	if peer.character!="":return fail("你已经在岛上啦。")
	for other in peers.values():
		if other.account==peer.account and other.character!="":return fail("这个账号已经在另一处进入岛上了。")
	var record: Dictionary=records[id];var a=Authority.new();a.state.merge(record,true);a.normalize_production_state()
	a.state.plots=world.state.plots;a.state.resources=world.state.resources;a.state.time=world.state.time;a.state.net_pose={}
	a.state.build_layout=world.state.build_layout;a.state.icefield_build_layout=world.state.icefield_build_layout;a.state.aegean_build_layout=world.state.aegean_build_layout;a.state.jade_build_layout=world.state.jade_build_layout;a.state.land_parcels=world.state.land_parcels;a.state.building_sites=world.state.building_sites
	peers[peer_id].building_revision_sent=-1
	peers[peer_id].spa_revision=-1
	a.revision=int(a.state.get("revision",0))
	a.seen_commands=record.get("seen",{}).duplicate(true)
	a.tick_stamina(maxf(0,Time.get_unix_time_from_system()-float(record.get("saved_at",Time.get_unix_time_from_system()))))
	var map_id: String=str(a.state.get("map_id","city"))
	if not maps.has(map_id):map_id="city";a.state.map_id=map_id
	var pawn=Animals.create(a.state.species);pawn.name=id;pawn.network_controlled=true;pawn.network_sequenced=true;pawn.world=maps[map_id]
	maps[map_id].add_child(pawn)
	var old: Array=a.state.player_position
	var desired:=Vector3(float(old[0]),float(old[1]),float(old[2]))
	var point:=safe_position(map_id,desired,id,pawn)
	if point.is_empty():point=safe_position(map_id,maps[map_id].respawn_position(),id,pawn)
	if point.is_empty():pawn.queue_free();return fail("落脚的地方有点挤，稍等一下再进来吧。")
	pawn.position=point.position;pawn.reset_physics_interpolation()
	actors[id]=a;pawns[id]=pawn;peer.character=id
	pawn.set_meta("peer_id",peer_id)
	a.state.player_position=vector_array(pawn.position)
	a.activity_access=func(target: String,kind: String) -> bool:
		var current_map: String=pawn.world.map_id
		return not maps[current_map].construction_at(pawn.position) and maps[current_map].activity_reachable(pawn,target,kind)
	var joined:={"ok":true,"character":id}
	var reservation:Dictionary=kart.resume(self,id,pawn)
	if not reservation.is_empty():joined.kart_ticket=reservation
	return joined
func key_for(map_id: String,target: String) -> String:return map_id+":"+target
func lock_reason(map_id: String,target: String,id: String) -> String:
	var key:=key_for(map_id,target)
	if locks.has(key) and locks[key].owner!=id:return str(locks[key].name)+"正在使用，稍等一下吧。"
	return ""
func occupy(map_id: String,target: String,id: String,kind: String) -> void:
	locks[key_for(map_id,target)]={"owner":id,"name":actors[id].actor_name(),"kind":kind,"target":target,"map":map_id}
func release_all(id: String) -> void:
	for key in locks.keys():
		if locks[key].owner==id:
			var row: Dictionary=locks[key]
			if row.kind=="talk" and maps[row.map].talking_npc==row.target:maps[row.map].talking_npc=""
			locks.erase(key)
func standing_exit(id: String) -> Array:
	var a=actors[id];var pawn=pawns[id];var pose: Dictionary=a.state.get("net_pose",{})
	if pose.has("exit"):return pose.exit
	return vector_array(pawn.position)
# Keep only a digest of the command. Drafts and private lease tokens must not
# become part of the persisted receipt, and JSON field order is immaterial.
func command_digest(verb: String,args: Dictionary) -> String:
	return JSON.stringify([verb,args],"",true,true).sha256_text()

func remember_player_result(id: String,token: String,verb: String,args: Dictionary,result: Dictionary) -> void:
	if token.is_empty():return
	var seen: Dictionary=actors[id].seen_commands
	var receipt:=result.duplicate(true)
	receipt._request_hash=command_digest(verb,args)
	seen[token]=receipt
	if seen.size()>512:seen.erase(seen.keys()[0])

func replay_player_result(id: String,token: String,verb: String,args: Dictionary) -> Dictionary:
	var receipt: Dictionary=actors[id].seen_commands[token].duplicate(true)
	# Pre-upgrade receipts have no identity proof. Never run that mutation again.
	if receipt.get("_request_hash","")!=command_digest(verb,args):
		return fail("请求编号已经使用，请核对当前进度。")
	receipt.erase("_request_hash")
	if receipt.has("lease"):
		var lease: Dictionary=building.leases.get(args.get("parcel_id",""),{}) if verb=="build_begin" else spa.leases.get(actors[id].state.map_id,{})
		if lease.get("owner","")!=id or lease.token!=receipt.lease or lease.get("publishing",false) or Time.get_ticks_msec()>lease.expires:
			return fail("这次施工已经结束，请重新进入建造。")
	return receipt

func execute_player(peer_id: int,request: Dictionary,verb: String,args: Dictionary,defer_building: bool=false) -> Dictionary:
	var id: String=peers[peer_id].character
	var token:=str(request.get("id",""))
	# A replay must bypass the entire transaction, including saves, dialogue,
	# geometry publication and lease release.
	if not token.is_empty() and actors[id].seen_commands.has(token):
		return replay_player_result(id,token,verb,args)
	if verb.begins_with("spa_"):return spa.apply(peer_id,request,verb,args)
	var spa_map_id: String = actors[id].state.map_id
	if spa.builder(spa_map_id) == id or actors[id].state.get("net_pose",{}).get("kind","") == "spa":return fail("请先结束温泉施工或设施互动。")
	# Renewals only extend a private, in-memory deadline.
	if verb=="build_ping":return building.apply(id,verb,args)
	# These commands only read data or change a temporary pose or lock.
	# They do not need a copy of every island, player and house or a disk commit.
	var durable:=verb not in ["history","greet","talk","end_talk"]
	var backup:=runtime_checkpoint(id) if durable else {}
	var old_leases: Dictionary=building.leases.duplicate(true) if durable else {}
	var others: Dictionary={}
	if verb=="build_begin":
		for other in actors:
			if other!=id:others[other]=runtime_checkpoint(other)
	var result:=apply_player(peer_id,verb,args)
	if result.get("ok",false) and verb not in ["history","greet","talk"]:
		remember_player_result(id,token,verb,args,result)
	if result.get("ok",false) and durable and not save_world():
		building.leases=old_leases;building.notices.clear()
		restore_runtime(id,backup)
		for other in others:restore_runtime(other,others[other])
		building.sync_state()
		for other in pawns:pawns[other].can_move=building.owned_site(other)=="" and actors[other].state.get("net_pose",{}).is_empty() and actors[other].job.is_empty()
		return fail("进度暂未保存成功，本次操作没有生效，请稍后再试。")
	if result.get("ok",false) and verb in ["talk","greet"]:
		var pawn: CharacterBody3D=pawns[id]
		var host: Node3D=maps[actors[id].state.map_id]
		var target:=str(args.target)
		var resident: CharacterBody3D=host.targets[target].node
		var memory: Dictionary=pawn.get_meta("dialogues",{})
		var now:=Time.get_ticks_msec()
		# Two shoppers arriving together hear the greeting already being delivered.
		if verb=="greet" and now<int(resident.get_meta("greeting_until",0)):
			result.line=resident.get_meta("greeting_line")
		else:
			result.line=host.choose_line(target,actors[id].state,memory)
			resident.play_dialogue_gesture(host.dialogue_gesture(target,result.line))
			if verb=="greet" and result.line in preload("res://scripts/city/npc_profiles.gd").available_lines(target,fposmod(float(world.state.time)/150.,24.)):
				resident.set_meta("greeting_until",now+2000)
				resident.set_meta("greeting_line",result.line)
		memory[target]=result.line
		pawn.set_meta("dialogues",memory)
		if verb=="talk":
			actors[id].state.net_pose.line=result.line
			remember_player_result(id,token,verb,args,result)
	if result.get("ok",false) and verb=="dress_resident":
		maps.icefield.apply_resident_outfits(world.state.get("winter_outfits",{}))
	if result.get("ok",false) and verb in ["buy_land","build_begin","build_finish","build_cancel"]:
		building.sync_state()
		if verb=="build_finish" and defer_building:return result
		if verb=="build_finish":
			var map_id: String=actors[id].state.map_id
			var room:=building_room(map_id)
			BuildingSync.apply(maps[map_id],Land.layout_for(world.state,map_id),room,false)
			refresh_building_navigation(map_id,room)
		if verb=="build_finish":building.release(id,true)
		building.refresh()
	return result

func finish_building_request(peer_id: int,request: Dictionary,args: Dictionary) -> void:
	if not peers.has(peer_id) or peers[peer_id].character=="":return
	finish_queue.append({"peer":peer_id,"owner":peers[peer_id].character,"request":request,"args":args})
	if building_updating:return
	building_updating=true
	while not finish_queue.is_empty():
		# Requests from neighboring owners can arrive in different network polls.
		await get_tree().create_timer(.12).timeout
		var batch:=finish_queue
		finish_queue=[]
		var completed: Array[Dictionary]=[]
		for item in batch:
			if not peers.has(item.peer) or peers[item.peer].character!=item.owner:continue
			var map_id: String=actors[item.owner].state.map_id
			var before:=Land.layout_for(world.state,map_id)
			var revision: int=world.state.get("building_revision",0)
			var saved:=execute_player(item.peer,item.request,"build_finish",item.args,true)
			if not saved.get("ok",false):
				answer(item.peer,item.request,saved)
				continue
			item.result=saved
			completed.append(item)
			if not is_same(before,Land.layout_for(world.state,map_id)) and not publishing_views.has(map_id):
				publishing_views[map_id]={"layout":before,"revision":revision}
			await get_tree().process_frame
		for map_id in publishing_views:
			var room:=building_room(map_id)
			var layout:=Land.layout_for(world.state,map_id)
			await BuildingFactory.sync_incremental(room,layout,maps[map_id])
			print("BUILDING_SERVER_UPDATE ",JSON.stringify(room.last_sync))
			BuildingSync.register(maps[map_id],layout,room,false)
			refresh_building_navigation(map_id,room)
		var published:=not publishing_views.is_empty()
		publishing_views.clear()
		for item in completed:
			var lease: Dictionary=building.leases.get(item.args.get("parcel_id",""),{})
			if lease.get("publishing",false) and lease.owner==item.owner and lease.token==item.args.get("lease",""):
				building.release(item.owner,true)
		if published:building.refresh()
		for item in completed:
			if peers.has(item.peer) and peers[item.peer].character==item.owner:
				send(item.peer,{"type":"result","id":item.request.id,"result":item.result})
	building_updating=false

func building_room(map_id: String) -> Node3D:
	var room:=aegean_built_room if map_id=="aegean" else jade_built_room if map_id=="jade" else icefield_built_room if map_id=="icefield" else built_room
	if is_instance_valid(room):return room
	room=BuildingFactory.shell(maps[map_id])
	room.set_meta("skip_mesh_baking",true)
	if map_id=="aegean":aegean_built_room=room
	elif map_id=="jade":jade_built_room=room
	elif map_id=="icefield":icefield_built_room=room
	else:built_room=room
	return room
func built_seat(map_id: String,seat_id: String) -> Node3D:
	# Paired chairs are registered on their dining table, not as interaction targets.
	var room:=aegean_built_room if map_id=="aegean" else jade_built_room if map_id=="jade" else icefield_built_room if map_id=="icefield" else built_room
	if seat_id=="" or not is_instance_valid(room):return null
	return room.render_cache.get(seat_id,{}).get("node")
func refresh_building_navigation(map_id: String,room: Node3D) -> void:
	apply_door_states()
	if room.pending_navigation.size==Vector2.ZERO:return
	var region: Rect2=room.pending_navigation.grow(.6)
	maps[map_id].navigation.refresh_region(AABB(Vector3(region.position.x,-1,region.position.y),Vector3(region.size.x,29,region.size.y)))
	room.pending_navigation=Rect2()
func clear_home_bed(map_id: String,pawn: Node3D) -> void:
	var home: Node3D=maps[map_id].home
	if is_instance_valid(home) and home.bed_occupant==pawn:home.bed_occupant=null
func runtime_checkpoint(id: String) -> Dictionary:
	return {"world":world.state.duplicate(true),"records":records.duplicate(true),"locks":locks.duplicate(true),"history":care_history.duplicate(true),"doors":doors.duplicate(true),"state":actors[id].state.duplicate(true),"job":actors[id].job.duplicate(true),"seen":actors[id].seen_commands.duplicate(true),"revision":actors[id].revision,"random":actors[id].reward_random.state,"position":pawns[id].position}
func restore_runtime(id: String,backup: Dictionary) -> void:
	world.state=backup.world;records=backup.records;locks=backup.locks;care_history=backup.history;doors=backup.doors
	apply_door_states()
	var a=actors[id];a.state=backup.state;a.job=backup.job;a.seen_commands=backup.seen;a.revision=backup.revision
	a.reward_random.state=backup.random
	for other in actors.values():other.state.plots=world.state.plots;other.state.resources=world.state.resources
	building.sync_state()
	var pawn=pawns[id];var host=maps[a.state.map_id]
	if pawn.get_parent()!=host:pawn.reparent(host,false);pawn.world=host
	pawn.stand_up(backup.position);pawn.work_align_active=false
	var pose: Dictionary=a.state.get("net_pose",{})
	if pose.get("kind","")=="sleep":
		var bed: Node3D=host.targets.get(pose.get("target","home_bed"),{}).get("node")
		if is_instance_valid(bed):pawn.lie_in_bed(bed)
		if is_instance_valid(host.home) and bed==host.home.get_node("Furnishing/bed"):host.home.bed_occupant=pawn
	elif pose.get("kind","") in ["sit","eat","waiting_exit"]:
		var chair: Node3D=built_seat(a.state.map_id,str(pose.get("seat","")))
		if chair==null:chair=host.targets.get(pose.get("target",""),{}).get("node")
		if is_instance_valid(chair) and chair.has_node("SeatAnchor"):
			pawn.sit_on_surface(preload("res://scripts/city/seating.gd").seat(chair,int(pose.get("slot",0))))
		elif pose.get("target","")=="dining" and host.scenery.has_node("DiningTable/SeatAnchor"):
			pawn.sit_on_surface(host.scenery.get_node("DiningTable/SeatAnchor").global_transform)
		else:
			pawn.sit_on(Transform3D(Basis(Vector3.UP,pawn.visual_heading()),backup.position))
		var rest: String=chair.get_meta("rest_action","nap") if is_instance_valid(chair) else "nap"
		pawn.play_action("eat" if pose.kind=="eat" else rest,INF)
	elif not a.job.is_empty():begin_job_pose(id)
	pawn.position=backup.position;pawn.reset_network_motion()
func apply_player(peer_id: int,verb: String,args: Dictionary) -> Dictionary:
	var id: String=peers[peer_id].character;var a=actors[id];var pawn=pawns[id]
	var map_id: String=a.state.map_id;var host=maps[map_id]
	preload("res://scripts/city/production_facilities.gd").refresh(host,a)
	a.state.player_position=vector_array(pawn.position);a.state.time=world.state.time
	var target: String=str(args.get("target",""))
	building.sync_state()
	if verb in ["build_begin","build_ping","build_finish","build_cancel"]:
		return building.apply(id,verb,args)
	if verb=="make_furniture":
		var site_id: String=building.owned_site(id)
		if site_id=="" or site_id!=args.get("parcel_id","") or building.leases[site_id].get("publishing",false):return fail("请先进入自己的地皮施工。")
		return a.execute(command_for(id,verb,args))
	if building.owned_site(id)!="":return fail("请先确认完成或放弃本次施工。")
	if verb=="learn_dance":
		var lessons := preload("res://scripts/jade/dance_lessons.gd")
		if not lessons.at_teacher(host,pawn):return fail(lessons.COME_CLOSER)
		return a.execute(command_for(id,verb,args))
	if verb=="buy_land":
		if not a.state.get("net_pose",{}).is_empty():return fail("请先结束当前互动。")
		return a.execute(command_for(id,verb,args))
	if target.begins_with("build:") and host.targets.has(target) and preload("res://scripts/building/construction_sites.gd").at(world.state.building_sites,host.targets[target].position,.55,map_id)!="":return fail(preload("res://scripts/building/construction_sites.gd").MESSAGE)
	if verb=="history":return {"ok":true,"history":care_history.get(target,{})}
	if verb=="unstuck":return relocate(id,vector_from(standing_exit(id)),true)
	if verb in ["stand","wake"]:return relocate(id,vector_from(standing_exit(id)),false)
	if verb=="end_talk":
		var pose: Dictionary=a.state.get("net_pose",{})
		if pose.get("kind","")=="talk" and (target.is_empty() or pose.target==target):
			release_all(id)
			a.state.net_pose={}
		return {"ok":true,"message":""}
	if verb=="door":
		var door_id: String=target if target!="" else "home_door"
		if not host.targets.has(door_id) or host.targets[door_id].kind not in ["door","home_door"] or pawn.position.distance_to(host.targets[door_id].position)>4.8:return fail("先来到门边吧。")
		var house: Node3D=host.targets[door_id].get("node",host.home)
		var result: Dictionary=house.toggle_door(pawn)
		if result.ok: doors[map_id if door_id=="home_door" else map_id+":"+door_id]={"open":house.door_open,"target":house.door_target}
		return result
	if verb=="greet":
		var shop: Dictionary=host.targets.get(target,{})
		if shop.get("kind","")!="shop" or not a.job.is_empty() or not a.state.get("net_pose",{}).is_empty() or not preload("res://scripts/city/conversation_access.gd").can_talk(host,pawn,shop):return fail("请走进店里，来到商人面前。")
		return {"ok":true,"message":""}
	if verb in ["sit","talk"]:
		if not a.job.is_empty() or not a.state.get("net_pose",{}).is_empty():return fail("先结束手上的事情吧。")
		if not host.targets.has(target):return fail("这里暂时不能互动。")
		var object_: Dictionary=host.targets[target]
		if verb=="sit":
			if object_.kind!="bench" or not preload("res://scripts/city/furniture_access.gd").reachable(host,object_.node,pawn,2.0):return fail("再靠近座位一点吧。")
		elif pawn.position.distance_to(object_.position)>4:return fail("再靠近一点吧。")
		var reason:=lock_reason(map_id,target,id)
		if reason!="" and verb=="talk":return fail(reason)
		if verb=="talk":
			if object_.kind!="npc" or not object_.node.get_meta("interaction_available",true) or object_.node.sleeping:return fail("现在先别打扰它吧。")
			if not preload("res://scripts/city/conversation_access.gd").can_talk(host,pawn,object_):return fail("请来到面前，隔着墙听不清哦。")
			occupy(map_id,target,id,"talk");host.talking_npc=target;host.bunny=pawn
			a.state.net_pose={"kind":"talk","target":target}
		else:
			if object_.kind!="bench":return fail("这里不是座位。")
			var seat: Node3D=object_.node
			if seat.has_meta("resident_occupant"):return fail("景昭正在御座上听朝。")
			var seating=preload("res://scripts/city/seating.gd");var slot:=-1
			for index in range(seating.capacity(seat)):
				if lock_reason(map_id,seating.lock_target(target,index),id)!="":continue
				if seat_clear(map_id,seating.seat(seat,index).origin,id,target):slot=index;break
			if slot<0:return fail("座位已坐满，或旁边有人，稍等一下吧。")
			var exit_: Array=vector_array(pawn.position)
			pawn.sit_on_surface(seating.seat(seat,slot));pawn.play_action(seat.get_meta("rest_action","nap"),INF)
			a.state.net_pose={"kind":"sit","target":target,"slot":slot,"exit":exit_}
			occupy(map_id,seating.lock_target(target,slot),id,"sit");pawn.reset_network_motion()
		return {"ok":true,"message":""}
	if verb=="cancel":
		var result: Dictionary=a.execute(command_for(id,verb,args))
		release_all(id);finish_pose(id);return result
	if verb=="travel":
		if not a.job.is_empty() or not a.state.get("net_pose",{}).is_empty():return fail("先结束当前动作吧。")
		var destination: String=str(args.get("destination",""))
		if not preload("res://scripts/services/map_routes.gd").allowed(map_id,destination):return fail("航线不正确。")
		var arrival: Array=preload("res://scripts/services/map_routes.gd").arrival(destination)
		var point:=safe_position(destination,vector_from(arrival),id,pawn)
		if point.is_empty():return fail("码头有点挤，稍等一下再出发吧。")
		var result: Dictionary=a.execute(command_for(id,verb,args))
		if result.ok:
			release_all(id);pawn.reparent(maps[destination],false);pawn.world=maps[destination];pawn.position=point.position;pawn.velocity=Vector3.ZERO
			a.state.player_position=vector_array(pawn.position);pawn.reset_network_motion();pawn.stop_emote()
		return result
	if verb in ["tailor","stamp","claim_trail","jade_visit"]:
		if not a.state.get("net_pose",{}).is_empty():return fail("先结束当前互动吧。")
		return a.execute(command_for(id,verb,args))
	if verb=="dress_resident":
		if map_id!="icefield" or not preload("res://scripts/city/conversation_access.gd").can_trade(host,pawn,"clothes"):return fail("请到绒雪裁缝店找绒绒搭配。")
		a.state.winter_outfits=world.state.get("winter_outfits",{}).duplicate(true)
		var result: Dictionary=a.execute(command_for(id,verb,args))
		if result.ok:world.state.winter_outfits=a.state.winter_outfits
		a.state.erase("winter_outfits")
		return result
	if verb not in ["buy","sell","equip","plant","water","weed","harvest","gather","craft","refill","eat","snack","rest","bake","brew_tea","warm"]:return fail("这项操作暂时不能使用。")
	if verb in ["buy","sell"] and not preload("res://scripts/city/conversation_access.gd").can_trade(host,pawn,str(args.get("shop",""))):return fail("请走进店里，来到商人面前再交易。")
	host.bunny=pawn
	a.facility_access=func(t):host.bunny=pawn;return host.facility_access(t)
	var selected_chair: Node3D
	if verb=="eat" and target.begins_with("build:"):
		var dining=preload("res://scripts/city/dining_service.gd");var seats=preload("res://scripts/city/seating.gd")
		for chair in dining.candidates(host,target):
			if not dining.accessible(host,target,str(chair.name)) or not seat_clear(map_id,seats.seat(chair).origin,id,target):continue
			if not preload("res://scripts/city/furniture_access.gd").landing(host,chair,pawn,pawn.position).is_empty():selected_chair=chair;break
		if selected_chair==null:return fail("餐桌旁需要一张未被占用、通道畅通的餐椅。")
		args=args.duplicate(true);args.seat=str(selected_chair.name)
	var needs_lock:=verb in ["plant","water","weed","harvest","gather","craft","refill","eat","rest","bake","brew_tea","warm"]
	var rest_exit: Dictionary={}
	if not a.state.get("net_pose",{}).is_empty():return fail("先起身或结束交谈吧。")
	if needs_lock:
		if not host.targets.has(target):return fail("请来到对应地点。")
		if verb=="rest":
			if host.targets[target].kind!="bed" or not FurnitureAccess.reachable(host,host.targets[target].node,pawn,2.0):return fail("再靠近床边一点吧。")
		elif pawn.position.distance_to(host.targets[target].position)>4:return fail("再靠近一点吧。")
		var reason:=lock_reason(map_id,target,id)
		if reason!="":return fail(reason)
		if host.targets[target].kind=="workshop" and host.targets[target].has("building") and not host.targets[target].building.contains_position(pawn.global_position): return fail("先走进工坊，再使用工作台吧。")
		if verb in ["craft","refill","eat","rest"]:
			var anchor: Vector3
			if host.targets[target].has("work_anchor"): anchor=host.targets[target].work_anchor.global_position
			elif verb=="eat" and target.begins_with("build:"):anchor=preload("res://scripts/city/seating.gd").seat(selected_chair).origin
			elif verb=="rest":anchor=host.targets[target].node.global_position
			else: anchor=host.scenery.get_node("Kitchen/CookAnchor").global_position if verb=="craft" else host.scenery.get_node("DiningTable/SeatAnchor").global_position
			if not body_clear(map_id,anchor,id):return fail("操作的位置有人，稍等一下吧。")
		if verb=="rest":
			rest_exit=sleep_landing(id,host.targets[target].node,pawn.position)
			if rest_exit.is_empty():return fail("暂时找不到安全的起身位置，请稍后再试。")
	var result: Dictionary=a.execute(command_for(id,verb,args))
	if result.ok:
		if needs_lock:occupy(map_id,target,id,"sleep" if verb=="rest" else "job")
		if verb=="rest":
			var bed: Node3D=host.targets[target].node
			var exit_: Array=vector_array(rest_exit.position)
			pawn.lie_in_bed(bed)
			if is_instance_valid(host.home) and bed==host.home.get_node("Furnishing/bed"):host.home.bed_occupant=pawn
			a.state.net_pose={"kind":"sleep","target":target,"exit":exit_};pawn.reset_network_motion()
		elif not a.job.is_empty():begin_job_pose(id)
	return result
func command_for(id: String,verb: String,args: Dictionary) -> Dictionary:
	var out:=args.duplicate(true)
	# The server owns the receipt for the whole transaction. Only planting
	# selects an item. Other crop work must never inherit a mining XP tier.
	out.erase("id")
	if verb in ["water","weed","harvest"]:out.erase("item")
	out.merge({"player_id":id,"protocol":1,"verb":verb},true)
	return out
func begin_job_pose(id: String) -> void:
	var a=actors[id];var pawn=pawns[id];var host=maps[a.state.map_id];var j: Dictionary=a.job
	pawn.can_move=false;pawn.velocity=Vector3.ZERO
	var animation: String=preload("res://scripts/icefield/winter_activities.gd").JOBS.get(j.verb,{}).get("animation",j.verb)
	if j.verb=="craft":
		pawn.position=host.targets[j.target].work_anchor.global_position if host.targets[j.target].has("work_anchor") else host.scenery.get_node("Kitchen/CookAnchor").global_position
		animation="gather_stone" if j.get("station","")=="workshop" else "cook"
		pawn.visual.rotation.y=host.targets[j.target].work_anchor.global_rotation.y+PI if host.targets[j.target].has("work_anchor") else PI
	elif j.verb=="refill": pawn.position=host.targets[j.target].work_anchor.global_position
	elif j.verb=="eat":
		var exit_: Array=vector_array(pawn.position)
		if str(j.target).begins_with("build:"):
			var chair: Node3D=built_seat(a.state.map_id,j.seat)
			pawn.sit_on_surface(preload("res://scripts/city/seating.gd").seat(chair))
			a.state.net_pose={"kind":"eat","target":j.target,"seat":j.seat,"exit":exit_,"meal_position":vector_array(preload("res://scripts/city/dining_service.gd").meal_position(host,j.target,chair))}
		else:
			pawn.sit_on_surface(host.scenery.get_node("DiningTable/SeatAnchor").global_transform)
			a.state.net_pose={"kind":"eat","target":"dining","exit":exit_}

	elif j.verb=="gather":animation={"limestone":"gather_stone","copper":"gather_copper","branch":"gather_branch","orange":"harvest_tree","apple":"harvest_tree","cedar":"gather_wood","nephrite":"gather_stone","silver_ore":"gather_copper","birch":"gather_wood","iron":"gather_copper","sandstone":"gather_stone"}.get(j.item,"gather_branch")
	if host.targets.has(j.target):
		var point: Vector3=host.targets[j.target].position
		if j.verb not in ["craft","eat"]:pawn.visual.rotation.y=atan2(point.x-pawn.position.x,point.z-pawn.position.z)
		if j.verb=="water":preload("res://scripts/city/watering_pose.gd").approach(pawn,point)
		elif j.verb in ["weed","gather"] and animation!="harvest_tree":pawn.align_work(point,1.30 if j.verb=="gather" else 1.45)
	pawn.play_action(animation,INF);a.state.player_position=vector_array(pawn.position);pawn.reset_network_motion()
func finish_pose(id: String) -> void:
	var a=actors[id];var pawn=pawns[id]
	var point:=pose_landing(id,vector_from(standing_exit(id)))
	if point.is_empty() and (pawn.seated or pawn.sleeping):
		var pose: Dictionary=a.state.get("net_pose",{})
		pose.kind="sleep" if pawn.sleeping else "waiting_exit";a.state.net_pose=pose
		occupy(a.state.map_id,str(pose.get("target","dining")),id,"sleep" if pawn.sleeping else "seat")
		if pawn.seated:pawn.play_action("nap",INF)
		return
	if pawn.sleeping:clear_home_bed(a.state.map_id,pawn)
	pawn.stand_up(point.position if not point.is_empty() else pawn.position)
	pawn.work_align_active=false;pawn.network_direction=Vector3.ZERO;a.state.net_pose={};a.state.rest_mode="";a.sleeping=false;pawn.reset_network_motion()
	a.state.player_position=vector_array(pawn.position)
func relocate(id: String,desired: Vector3,unstuck: bool) -> Dictionary:
	var a=actors[id];var pawn=pawns[id]
	var point:=safe_position(a.state.map_id,desired,id,pawn) if unstuck else pose_landing(id,desired)
	if point.is_empty() and unstuck:point=safe_position(a.state.map_id,maps[a.state.map_id].respawn_position(),id,pawn)
	if point.is_empty():
		if pawn.sleeping:return fail("暂时找不到安全的起身位置，请稍后再试。")
		return fail("附近有点挤，稍等一下再试吧。")
	a.execute({"verb":"cancel"});release_all(id)
	if pawn.sleeping:clear_home_bed(a.state.map_id,pawn)
	pawn.stand_up(point.position);pawn.work_align_active=false;pawn.network_direction=Vector3.ZERO
	a.state.net_pose={};a.state.rest_mode="";a.state.rest_bed="";a.sleeping=false;a.state.player_position=vector_array(pawn.position);pawn.reset_network_motion()
	return {"ok":true,"message":"找到可以落脚的地方啦。" if unstuck else ""}
func pose_landing(id: String,desired: Vector3) -> Dictionary:
	var a=actors[id];var host=maps[a.state.map_id];var pose: Dictionary=a.state.get("net_pose",{});var target: Dictionary=host.targets.get(str(pose.get("target","")),{})
	var chair:=built_seat(a.state.map_id,str(pose.get("seat","")))
	if is_instance_valid(chair):target={"kind":"bench","node":chair}
	if pose.get("kind","")=="sleep":
		return sleep_landing(id,target.get("node"),desired)
	if pose.get("kind","") in ["sit","eat","waiting_exit"] and target.get("kind","") in ["bed","bench"] and is_instance_valid(target.get("node")):
		return FurnitureAccess.landing(host,target.node,pawns[id],desired,func(point):return body_clear(a.state.map_id,point,id))
	return safe_position(a.state.map_id,desired,id,pawns[id])

func sleep_landing(id: String,bed: Node3D,preferred: Vector3) -> Dictionary:
	var map_id: String=actors[id].state.map_id
	var host: Node3D=maps[map_id]
	var pawn: CharacterBody3D=pawns[id]
	if is_instance_valid(bed):
		var point:=FurnitureAccess.landing(host,bed,pawn,preferred,func(p):return body_clear(map_id,p,id))
		if not point.is_empty():
			return point
		# A player can start on the mattress. Search around the bed's floor level.
		var origin:=bed.global_position
		var base:=float(bed.get_meta("storey_base",0.))
		var level:=Storeys.at_height(origin.y-base)
		var same_floor_room:=func(p: Vector3) -> bool:
			return Storeys.at_height(p.y-base)==level and FurnitureAccess.same_room(host,bed,p)
		point=safe_position(map_id,origin,id,pawn,same_floor_room,18)
		if not point.is_empty():
			return point
	return safe_position(map_id,host.respawn_position(),id,pawn)
func tick_actor(id: String,delta: float) -> void:
	var a=actors[id];var pawn=pawns[id]
	var peer: Dictionary=peers.get(int(pawn.get_meta("peer_id",0)),{})
	if Time.get_ticks_msec()-int(peer.get("motion_at",0))>1000:pawn.network_direction=Vector3.ZERO;pawn.network_jump=false
	a.state.time=world.state.time;a.state.plots=world.state.plots;a.state.resources=world.state.resources
	a.state.build_layout=world.state.build_layout;a.state.icefield_build_layout=world.state.icefield_build_layout;a.state.aegean_build_layout=world.state.aegean_build_layout;a.state.jade_build_layout=world.state.jade_build_layout;a.state.land_parcels=world.state.land_parcels;a.state.building_sites=world.state.building_sites
	a.state.player_position=vector_array(pawn.position);a.running=pawn.is_running;a.sleeping=pawn.sleeping
	pawn.speed_multiplier=a.multiplier("move");pawn.run_speed_multiplier=a.multiplier("run_speed");pawn.stamina_fraction=float(a.state.stamina)/a.stamina_max()
	a.tick_stamina(delta)
	if not a.state.food_effect.is_empty() and float(a.state.food_effect.expires_at)<=float(world.state.time):a.state.food_effect={};a.state.stamina=minf(a.stamina_max(),a.state.stamina)
	if a.job.is_empty():
		if a.state.get("net_pose",{}).get("kind","")=="waiting_exit":
			var point:=safe_position(a.state.map_id,vector_from(standing_exit(id)),id,pawn)
			if not point.is_empty():release_all(id);finish_pose(id)
		return
	a.job.elapsed+=delta
	if float(a.job.elapsed)<float(a.job.duration):return
	var backup:=runtime_checkpoint(id)
	var job: Dictionary=a.job.duplicate(true);a.job.clear()
	var crop: String=str(world.state.plots.get(job.target,{}).get("crop",""))
	preload("res://scripts/city/production_facilities.gd").refresh(maps[a.state.map_id],a)
	var event: Dictionary=a.complete(job)
	if event.type=="completed" and job.verb in ["plant","water","weed","harvest"]:
		if job.verb=="plant":crop=DB.item(job.item).crop
		record_care(id,job,event,crop)
	release_all(id);finish_pose(id)
	if not save_world():restore_runtime(id,backup);return
	for peer_id in peers:
		if peers[peer_id].character==id:send_snapshot(peer_id);send(peer_id,{"type":"event","event":event})
func record_care(id: String,job: Dictionary,event: Dictionary,crop: String) -> void:
	var history: Dictionary=care_history.get(job.target,{"current":[],"previous":[]})
	if job.verb=="plant":history.previous=history.current;history.current=[]
	history.current.append({"player":id,"name":actors[id].actor_name(),"time":world.state.time,"verb":job.verb,"crop":crop,"quality":event.get("quality_increased",false),"amount":event.get("amount",0)})
	care_history[job.target]=history
func refresh_occupancy(delta:float) -> void:
	for key in locks.keys():
		if not locks.has(key):continue
		var row: Dictionary=locks[key];var id: String=row.owner
		if not actors.has(id):locks.erase(key);continue
		if row.kind=="talk":
			var target: Dictionary=maps[row.map].targets.get(row.target,{})
			if target.is_empty() or pawns[id].position.distance_to(target.position)>4 or not target.node.get_meta("interaction_available",true) or not preload("res://scripts/city/conversation_access.gd").can_talk(maps[row.map],pawns[id],target):
				release_all(id);actors[id].state.net_pose={}
			else:
				preload("res://scripts/city/conversation_access.gd").face_listener(target.node,pawns[id],delta)
func seat_clear(map_id: String,point: Vector3,ignore: String,target: String) -> bool:
	for id in pawns:
		if id==ignore or kart.membership.has(id) or actors[id].state.map_id!=map_id:continue
		var other: Vector3=pawns[id].position;var pose: Dictionary=actors[id].state.get("net_pose",{})
		var radius: float=pawns[ignore].rig_profile.head_radii.x+pawns[id].rig_profile.head_radii.x+.06 if pose.get("kind","")=="sit" and pose.get("target","")==target else 1.85
		if absf(other.y-point.y)<2.6 and Vector2(other.x-point.x,other.z-point.z).length()<radius:return false
	for npc in maps[map_id].npcs:
		if npc.visible and not npc.sleeping and absf(npc.position.y-point.y)<2.6 and Vector2(npc.position.x-point.x,npc.position.z-point.z).length()<1.85:return false
	return true
func body_clear(map_id: String,point: Vector3,ignore: String) -> bool:
	for id in pawns:
		if id==ignore or kart.membership.has(id) or actors[id].state.map_id!=map_id:continue
		var other: Vector3=pawns[id].position
		if absf(other.y-point.y)<2.6 and Vector2(other.x-point.x,other.z-point.z).length()<1.85:return false
	for npc in maps[map_id].npcs:
		if not npc.visible or npc.sleeping:continue
		var other: Vector3=npc.position
		if absf(other.y-point.y)<2.6 and Vector2(other.x-point.x,other.z-point.z).length()<1.85:return false
	return true
func safe_position(map_id: String,desired: Vector3,ignore: String,pawn: CharacterBody3D,accept: Callable=Callable(),max_rings: int=10,clearance: Callable=Callable()) -> Dictionary:
	if not desired.is_finite():return {}
	var host=maps[map_id];var space: PhysicsDirectSpaceState3D=host.get_world_3d().direct_space_state
	var floor_query:=PhysicsRayQueryParameters3D.new();floor_query.collision_mask=8
	var query:=PhysicsShapeQueryParameters3D.new();query.collision_mask=5;query.collide_with_areas=false;query.exclude=[pawn.get_rid()]
	var capsule:=CylinderShape3D.new();capsule.radius=.36;capsule.height=1.0
	var sphere:=SphereShape3D.new();sphere.radius=maxf(pawn.rig_profile.head_collision_radius,pawn.rig_profile.head_radii.x+.03)
	capsule.radius=maxf(.36,pawn.rig_profile.body_radii.x+.04)
	var component: int=-1
	var filtered:=accept.is_valid()
	if not filtered and host.navigation.sampling_ready:
		component=host.navigation.component_of.get(host.navigation.closest_free(desired),-1)
	for ring in range(max_rings):
		var samples:=maxi(16,ring*6) if filtered else 16
		var count_:=1 if ring==0 else samples
		for i in range(count_):
			var angle:=float(i)*TAU/count_
			var p:=desired+Vector3(cos(angle),0,sin(angle))*ring*.85
			if not host.can_walk(p):continue
			if component>=0 and host.navigation.component_of.get(host.navigation.closest_free(p),-1)!=component:continue
			floor_query.from=p+Vector3(0,1.1,0);floor_query.to=p-Vector3(0,1.6,0)
			var floor_hit:=preload("res://scripts/city/local_landing.gd").floor_hit(space,floor_query)
			if floor_hit.is_empty() or floor_hit.normal.y<.7:continue
			p.y=float(floor_hit.position.y)+.025
			if map_id=="jade" and not preload("res://scripts/spa/sites.gd").on_deck(map_id,p) and not preload("res://scripts/jade/layout.gd").dry_footing(p):continue
			if absf(p.y-desired.y)>1.2 or (filtered and not accept.call(p)):continue
			if clearance.is_valid():
				if not clearance.call(p):continue
			elif not body_clear(map_id,p,ignore):continue
			query.shape=capsule;query.transform=Transform3D(Basis.IDENTITY,p+Vector3(0,.65,0))
			if not space.intersect_shape(query,1).is_empty():continue
			query.shape=sphere;query.transform=Transform3D(Basis.IDENTITY,p+pawn.rig_profile.head_center)
			if not space.intersect_shape(query,1).is_empty():continue
			return {"position":p}
	return {}
func actor_packet(id: String) -> Dictionary:
	var a=actors[id];var pawn=pawns[id]
	return {"generation":pawn.network_generation,"ack":pawn.network_ack,"id":id,"name":a.actor_name(),"species":a.state.species,"map":a.state.map_id,"position":vector_array(pawn.position),"velocity":vector_array(pawn.velocity),"yaw":pawn.visual.rotation.y,"equipment":a.state.equipment,"clothing_designs":preload("res://scripts/appearance/clothing_designs.gd").worn(a.state.equipment,a.state.clothing_designs),"watering_can":a.watering_can_id(),"action":pawn.action,"walking":pawn.walking,"animation_speed":pawn.animation_speed,"ice_inertia":pawn.ice_inertia,"grounded":pawn.is_on_floor(),"pose":a.state.get("net_pose",{}),"job":a.job,"emote":pawn.emote,"emote_revision":pawn.emote_revision,"emote_age":pawn.emote_age}
func broadcast_motion(islands: Array[String] = []) -> void:
	var batches: Dictionary={}
	for id in actors:
		if kart.membership.has(id):continue
		var map_id: String = actors[id].state.map_id
		if not islands.is_empty() and map_id not in islands:continue
		if not batches.has(map_id):
			batches[map_id] = []
		batches[map_id].append(actor_packet(id))
	# Builders see other players in the street. Their editor has paused resident rigs.
	var player_packets: Dictionary = {}
	var street_packets: Dictionary = {}
	var guests_by_map: Dictionary = {}
	var tick := Engine.get_physics_frames()
	for peer in peers.values():
		var id: String = peer.character
		var socket: WebSocketPeer = peer.socket
		if not actors.has(id) or kart.membership.has(id) or socket.get_ready_state()!=WebSocketPeer.STATE_OPEN:continue
		var map_id: String = actors[id].state.map_id
		if not batches.has(map_id):continue
		# Old movement is replaceable. Reserve queue space for reliable state.
		if socket.get_current_outbound_buffered_amount()>Codec.MAX_BYTES/8:continue
		var editing: bool = building.owned_site(id)!=""
		var packets := player_packets if editing else street_packets
		if not packets.has(map_id):
			var rows: Array = batches[map_id].duplicate()
			if not editing:
				for npc in maps[map_id].npcs:
					var resident: Dictionary={"id":str(npc.name),"npc":true,"position":vector_array(npc.position),"velocity":vector_array(npc.velocity),"yaw":npc.visual.rotation.y,"walking":npc.walking,"grounded":npc.is_on_floor(),"action":npc.action,"sleeping":npc.sleeping,"presence":npc.get_meta("presence",1.0),"equipment":npc.get_meta("equipment",{})}
					if npc.has_meta("spa_visit"):
						resident.spa_seated = npc.seated
						resident.grounded = true
						resident.spa_action = npc.get_meta("spa_action","")
					if npc.emote_revision>0:
						resident.emote=npc.emote
						resident.emote_revision=npc.emote_revision
						resident.emote_age=npc.emote_age
					if npc.name=="JadeEmperor":
						resident.court_stage=npc.get_meta("court_stage",0)
						resident.court_seq=npc.get_meta("court_seq",0)
						resident.court_request=npc.get_meta("court_request","")
						if npc.seated and not npc.has_meta("spa_visit"):resident.pose={"kind":"sit","target":preload("res://scripts/jade/imperial_court.gd").THRONE}
					rows.append(resident)
			if not guests_by_map.has(map_id):
				guests_by_map[map_id] = spa.motion(map_id)
			packets[map_id] = Codec.encode({"type":"motion","tick":tick,"actors":rows,"spa_map":map_id,"spa_guests":guests_by_map[map_id]})
		socket.put_packet(packets[map_id])
func send_snapshot(peer_id: int) -> void:
	if not peers.has(peer_id):return
	var id: String=peers[peer_id].character
	if not actors.has(id):return
	var a=actors[id];var snapshot: Dictionary=a.state.duplicate()
	snapshot.erase("spa_sites");snapshot.erase("account_id");snapshot.erase("seen");snapshot.time=world.state.time
	snapshot.erase("build_layout");snapshot.erase("icefield_build_layout");snapshot.erase("jade_build_layout");snapshot.erase("aegean_build_layout")
	snapshot.land_parcels=world.state.land_parcels;snapshot.building_sites=world.state.building_sites
	var map_id: String=a.state.map_id
	var pending: Dictionary=publishing_views.get(map_id,{})
	var revision: int=pending.get("revision",world.state.get("building_revision",0))
	if map_id in ["city","icefield","jade","aegean"] and (int(peers[peer_id].get("building_revision_sent",-1))!=revision or peers[peer_id].get("building_map_sent","")!=map_id):
		var key:=Land.layout_key(map_id);snapshot[key]=pending.get("layout",world.state[key])
		peers[peer_id].building_revision_sent=revision;peers[peer_id].building_map_sent=map_id
	snapshot.building_revision=revision
	send(peer_id,{"type":"snapshot","spa_protocol":1,"spa":spa.snapshot(map_id,peers[peer_id]),"map_ids":preload("res://scripts/services/map_routes.gd").IDS,"kart_layouts":true,"kart_racing":true,"kart_courses":preload("res://scripts/kart/courses.gd").IDS,"building_protocol":1,"winter_building":true,"state":snapshot,"job":a.job,"locks":locks,"care_history":care_history,"doors":doors,"epoch":epoch,"movement":actor_packet(id)})
func chat(peer_id: int,request: Dictionary,text: String) -> void:
	var peer: Dictionary=peers[peer_id]
	text=text.strip_edges()
	if text=="" or text.length()>120:
		answer(peer_id,request,fail("消息需要 1～120 个字。"));return
	if Time.get_ticks_msec()-int(peer.chat_at)<700:answer(peer_id,request,fail("慢一点说，大家才听得清。"));return
	for c in text:
		if c.unicode_at(0)<32 or c in ["\u0085","\u2028","\u2029"]:
			answer(peer_id,request,fail("请把消息写在一段里。"));return
	peer.chat_at=Time.get_ticks_msec()
	var id: String=peer.character;var map_id: String=actors[id].state.map_id
	for receiver in peers:
		var other: String=peers[receiver].character
		if actors.has(other):send(receiver,{"type":"chat","id":id,"name":actors[id].actor_name(),"map":map_id,"text":text})
	answer(peer_id,request,{"ok":true})
func leave_world(peer_id: int,disconnected:bool=false) -> bool:
	if not peers.has(peer_id):return true
	var id: String=peers[peer_id].character
	if not actors.has(id):return true
	# The checkpoint already records the standing exit and refunds reserved work
	# stamina. Commit it before removing a player who is still connected.
	if not disconnected and not save_world():return false
	var actor=actors[id]
	var map_id: String=actor.state.map_id
	var was_spa_builder: bool=spa.builder(map_id)==id
	var shared_activity: bool=was_spa_builder or not actor.state.get("net_pose",{}).is_empty() or not actor.job.is_empty()
	var construction: String=building.owned_site(id)
	spa.release(id)
	if was_spa_builder:spa.sync_grounds(map_id)
	if disconnected:kart.disconnect_driver(self,id)
	else:kart.leave(self,id)
	if not construction.is_empty():building.release(id)
	actor.execute({"verb":"cancel"});release_all(id)
	if disconnected:
		# The socket cannot receive a confirmation. Retain the latest record for
		# immediate rejoin and write it in the next available background checkpoint.
		records[id]=character_record(id)
		save_timer=10.
	if pawns[id].sleeping:clear_home_bed(map_id,pawns[id])
	pawns[id].collision_layer=0;pawns[id].queue_free();pawns.erase(id);actors.erase(id);peers[peer_id].character=""
	if not construction.is_empty() and not building.leases.has(construction):building.refresh()
	elif shared_activity:spa.refresh(map_id)
	return true
func disconnect_peer(peer_id: int) -> void:leave_world(peer_id,true);peers.erase(peer_id)
func fail(message: String) -> Dictionary:return {"ok":false,"message":message}
func required_release() -> Dictionary:
	var path:=OS.get_environment("TUTU_RELEASE_MANIFEST")
	if path!="" and FileAccess.file_exists(path):
		var envelope=JSON.parse_string(FileAccess.get_file_as_string(path))
		var verified:=preload("res://scripts/services/update_client.gd").verify_envelope(envelope)
		if not verified.is_empty():return {"build":verified.build,"version":verified.version}
	return {"build":Release.BUILD,"version":Release.VERSION}
func vector_array(p: Vector3) -> Array:return [p.x,p.y,p.z]
func vector_from(p: Array) -> Vector3:return Vector3(float(p[0]),float(p[1]),float(p[2]))
