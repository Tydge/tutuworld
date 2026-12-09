extends SceneTree
## Run with two returning QA characters on the same island. No purchases or gifts.
const Session := preload("res://scripts/services/session.gd")
const Login := preload("res://tests/fixtures/public_login.gd")
const Motion := preload("res://scripts/characters/emote_motion.gd")
var observer: Node
var dancer: Node
var game: Node
var friend_view := {}
var own_motion := {}
var generation := -1
var sequence := 0
var batch := []
var checks := 0
var failures: Array[String] = []
var shown: Array[String] = []
var endpoint := ""

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> bool:
	checks += 1
	if not ok:
		failures.append(what)
		printerr("FAIL ",what)
		if is_instance_valid(game) and is_instance_valid(game.bunny):
			print("PAIR_STATE floor=",game.bunny.is_on_floor()," emote=",game.bunny.emote," paused=",game.paused," notice=",game.hud.toast_label.text)
	return ok

func until(condition: Callable, timeout_ms := 5000) -> bool:
	var deadline := Time.get_ticks_msec()+timeout_ms
	while not condition.call() and Time.get_ticks_msec()<deadline:
		await process_frame
	return condition.call()

func join(player: Node, credentials: Dictionary) -> bool:
	var reply := await Login.sign_in(player,credentials,endpoint)
	if not check(reply.get("ok",false) and not reply.get("characters",[]).is_empty(),"Returning character signs in"):
		return false
	var result: Dictionary = await player.select_online_character(reply.characters[0].id)
	return check(result.get("ok",false),"Character enters world")

func run() -> void:
	endpoint = OS.get_environment("TUTU_SPA_ACCEPTANCE_ENDPOINT")
	var path := OS.get_environment("TUTU_SPA_ACCEPTANCE_LOGINS")
	if endpoint.is_empty() or not FileAccess.file_exists(path) or not OS.get_cmdline_user_args().has("--test"):
		quit(2)
		return
	var logins: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
	observer = Session.new()
	observer.name = "Session"
	root.add_child(observer)
	observer.settings.background_throttle = false
	dancer = Session.new()
	root.add_child(dancer)
	dancer.online_message.connect(func(message: Dictionary):
		for row: Dictionary in message.get("actors",[]):
			if row.get("id","")==observer.active_character_id and row.has("emote_revision"):
				friend_view.assign(row)
			if row.get("id","")==dancer.active_character_id and row.has("generation"):
				own_motion.assign(row)
				if generation!=int(row.generation):
					generation=int(row.generation)
					sequence=int(row.ack)
					batch.clear())
	physics_frame.connect(stand_still)
	if await join(observer,logins[0]):
		await perform(logins[1])
	if is_instance_valid(game):
		game.queue_free()
		await process_frame
	for player in [dancer,observer]:
		if player.is_online(): await player.leave_online()
		player.queue_free()
	await process_frame
	print("BALLROOM_ONLINE_PAIR_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"peer_rendered":shown}))
	quit(0 if failures.is_empty() else 1)

func perform(login: Dictionary) -> void:
	var map_id: String = observer.state().map_id
	if not check(map_id=="city","Returning observer on the city island"): return
	change_scene_to_file("res://scenes/city.tscn")
	await scene_changed
	game = current_scene
	if not check(await until(func():return not game.preparing and is_instance_valid(game.online_view),45000),"City network view ready"): return
	if not check(await until(func():return game.bunny.can_emote() and not game.paused),"Local character is standing after joining"): return
	await key(KEY_L)
	if not check(await until(func():return game.bunny.emote==Motion.Score.WALTZ and game.bunny.dance_rig!=null),"L starts waltz through live input"): return
	await create_timer(1.2).timeout
	if not await join(dancer,login): return
	if not check(dancer.state().map_id==map_id,"Both characters on same island"): return
	if not check(await until(func():return friend_view.get("emote","")==Motion.Score.WALTZ and float(friend_view.get("emote_age",0.))>1.),"Late join sees elapsed waltz"): return
	await key(KEY_L)
	if not check(await until(func():return friend_view.get("emote","?")==""),"Repeat key stops dance for both players"): return
	var peer_id: String = dancer.active_character_id
	if not check(await until(func():return game.online_view.replicas.has(peer_id)),"Peer avatar present"): return
	if not check(await until(func():return own_motion.get("grounded",false) and not own_motion.get("walking",true)),"Dancer finishes landing on the authority"): return
	var peer = game.online_view.replicas[peer_id].actor
	for id: String in Motion.ENCORES+Motion.BALLROOM_KEYS.values():
		var reply: Dictionary = await dancer.request_online("emote",{"id":id})
		if not check(reply.get("ok",false),"Server accepts "+id+" "+str(reply.get("message",""))): return
		var dance := Motion.is_dance(id)
		if not check(await until(func():return peer.emote==id and peer.emote_age>.28 and ((peer.dance_rig!=null) if dance else (peer.emote_effects!=null and peer.emote_effects.visible))),"Peer renders "+id): return
		shown.append(id)
		if id==Motion.ENCORES.back():
			if not check(await until(func():return peer.emote.is_empty() and peer.mouth.visible and peer.eyes.visible),"Peer short gesture restores its face"): return
	var stop: Dictionary = await dancer.request_online("emote",{"id":Motion.Score.WALTZ})
	check(stop.get("ok",false) and await until(func():return peer.emote=="" and peer.dance_rig==null),"Peer releases final dance rig")

	if not check(await until(func():return game.bunny.can_emote()),"Observer ready to walk"): return
	await key(KEY_K)
	if not check(await until(func():return friend_view.get("emote","")==Motion.Score.SAMBA),"Second player sees observer's samba"): return
	for code in [KEY_D,KEY_A,KEY_W,KEY_S]:
		var before: Vector3 = game.bunny.global_position
		await key(code,18)
		if game.bunny.global_position.distance_to(before)>.08: break
	check(await until(func():return game.bunny.emote.is_empty() and friend_view.get("emote","?")=="" and game.bunny.dance_rig==null),"Walking interrupts live dance on both clients")

func stand_still() -> void:
	if generation<0 or not is_instance_valid(dancer) or not dancer.online_joined or dancer.leaving_online: return
	sequence+=1
	batch.append({"seq":sequence,"direction":[0.,0.,0.],"running":false,"jump":false})
	if batch.size()==3:
		dancer.remote.send({"type":"motion","generation":generation,"inputs":batch})
		batch=[]

func key(code: Key, hold_frames := 1) -> void:
	for pressed in [true,false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		for i in (hold_frames if pressed else 1): await physics_frame
