extends SceneTree
## Two independent WebSocket clients, a loopback-only five-island server and
## a disposable auth database. Packed runs pass TUTU_QA_AUTH_SCRIPT explicitly.
const Server := preload("res://server/world_server.gd")
const Transport := preload("res://scripts/services/remote_transport.gd")
const Lessons := preload("res://scripts/jade/dance_lessons.gd")
const Animals := preload("res://scripts/characters/animal_factory.gd")
const Evidence := preload("res://tests/test_support.gd")
const Routes := preload("res://scripts/services/map_routes.gd")
var server: Node
var clients: Array[Node] = []
var ids: Array[String] = []
var seen: Dictionary = {}
var snapshot: Dictionary = {}
var own_motion: Dictionary = {}
var auth_pid := -1
var checks := 0
var failures: Array[String] = []
var endpoint := ""
var observer_actor: CharacterBody3D

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> bool:
	checks+=1
	if not ok:failures.append(message)
	print("PASS " if ok else "FAIL ",message)
	return ok

func until(ready: Callable, ms := 6000) -> bool:
	var deadline:=Time.get_ticks_msec()+ms
	while not ready.call() and Time.get_ticks_msec()<deadline:await process_frame
	return ready.call()

func free_port() -> int:
	var socket:=TCPServer.new()
	if socket.listen(0,"127.0.0.1")!=OK:return 0
	var port:=socket.get_local_port()
	socket.stop()
	return port

func request(i: int, verb: String, args := {}) -> Dictionary:
	return await clients[i].request(verb,args)

func place(i: int, pos: Vector3) -> void:
	var pawn: CharacterBody3D=server.pawns[ids[i]]
	pawn.global_position=pos;pawn.velocity=Vector3.ZERO;pawn.network_direction=Vector3.ZERO
	pawn.reset_physics_interpolation();pawn.reset_network_motion()

func reset_observer_scene() -> void:
	var holder := observer_actor.get_parent()
	observer_actor.free()
	observer_actor=Animals.create("bunny");holder.add_child(observer_actor)
	observer_actor.set_physics_process(false);observer_actor.network_replica=true
	seen.clear()

func finish() -> void:
	for c in clients:c.close();c.queue_free()
	if is_instance_valid(server):
		server.queue_free()
		await process_frame;await process_frame
	if is_instance_valid(observer_actor):observer_actor.free()
	if auth_pid>0:OS.kill(auth_pid)
	var report:=FileAccess.open(Evidence.output_dir().path_join("dance-pair.json"),FileAccess.WRITE)
	report.store_string(JSON.stringify({"checks":checks,"failures":failures,"characters":ids.size(),"dances":Lessons.COURSES.keys()}, "  "))
	report.close()
	print("YUJING_DANCE_PAIR_RESULT checks=",checks," failures=",failures)
	quit(int(not failures.is_empty()))

func observe(message: Dictionary) -> void:
	for row: Dictionary in message.get("actors",[]):
		if not ids.is_empty() and row.get("id","")==ids[0]:
			seen=row.duplicate()
			observer_actor.sync_emote(row)
			observer_actor.animate_pose(1./60.)

func test_previous_server_repertoire(post: Vector3) -> void:
	var old := ["jade_peacock","jade_fish_lantern"]
	var replacement := [Lessons.PARASOL,Lessons.LION]
	for i in 2:
		if not check((await request(i,"leave")).ok,"Leave before opening a build-35 checkpoint"):return
		var record: Dictionary=server.records[ids[i]]
		record.learned_dances=[old[i]]
		record.coins=171+i
		record.map_id="jade"
		record.player_position=[post.x,post.y+.15,post.z+1.]
	check(server.save_world(),"Write isolated server checkpoint with both legacy character records")
	server.load_world()
	for i in 2:
		if not check((await request(i,"join",{"character":ids[i]})).ok,"Join with legacy-only server repertoire"):return
		place(i,post+Vector3(.65 if i==0 else -.7,.09,.98))
		if not check(await until(func():return server.pawns[ids[i]].can_emote()),"Migrated dancer is ready at the teacher"):return
		var state: Dictionary=server.actors[ids[i]].state
		var coins: int=state.coins
		check((await request(i,"emote",{"id":replacement[i]})).ok,"Legacy owner may perform "+replacement[i])
		check((await request(i,"emote",{"id":replacement[i]})).ok,"Legacy owner may stop "+replacement[i])
		check(not (await request(i,"emote",{"id":replacement[1-i]})).ok,"The other legacy lesson stays locked")
		check(not (await request(i,"learn_dance",{"dance":replacement[i]})).ok and state.coins==coins,"Legacy owner cannot be charged for the same course")
		check(not (await request(i,"emote",{"id":old[i]})).ok,"Retired dance ID cannot be broadcast")
		check((await request(i,"learn_dance",{"dance":Lessons.YANGGE})).ok and state.coins==coins-58,"Purchasing another course charges only that course")
		check(replacement[i] in state.learned_dances and old[i] not in state.learned_dances,"New write preserves the inherited entitlement")

func run() -> void:
	if not OS.get_cmdline_user_args().has("--test"):quit(2);return
	var auth_path:=OS.get_environment("TUTU_QA_AUTH_SCRIPT")
	if auth_path=="":auth_path=ProjectSettings.globalize_path("res://server/auth_service.py")
	if not FileAccess.file_exists(auth_path):
		check(false,"Set TUTU_QA_AUTH_SCRIPT to the matching server/auth_service.py");await finish();return
	var port:=free_port()
	var auth_port:=free_port()
	while auth_port==port:auth_port=free_port()
	endpoint="ws://127.0.0.1:%d"%port
	OS.set_environment("TUTU_GAME_PORT",str(port))
	OS.set_environment("TUTU_AUTH_PORT",str(auth_port))
	OS.set_environment("TUTU_STATE_DIR",Evidence.output_dir().path_join("qa-world"))
	auth_pid=OS.create_process("python", [auth_path]) if OS.has_feature("windows") else OS.create_process("/usr/bin/env",["python3",auth_path])
	server=Server.new();root.add_child(server)
	if not check(await until(func():return server.ready_for_players,120000),"Isolated five-island authority ready"):await finish();return
	var world_dir: Node3D=Node3D.new()
	root.add_child(world_dir)
	observer_actor=Animals.create("bunny");world_dir.add_child(observer_actor)
	observer_actor.set_physics_process(false);observer_actor.network_replica=true
	var nonce:=Crypto.new().generate_random_bytes(5).hex_encode()
	for i in 2:
		var client:=Transport.new();root.add_child(client);clients.append(client)
		if not check(await client.ensure_connected(endpoint),"Client connects through loopback WebSocket"):await finish();return
		var register:=await request(i,"register",{"username":"dance"+nonce+str(i),"password":"test-only-riverside"})
		if not check(register.get("ok",false),"Register isolated account"):await finish();return
		var char_ := await request(i,"create_character",{"name":"舞步"+nonce.left(4)+str(i),"species":"bunny" if i==0 else "panda","starter":"bow_rose"})
		if not check(char_.get("ok",false),"Create independent character"):await finish();return
		ids.append(char_.character)
		if i==0:
			client.snapshot_received.connect(func(packet):snapshot=packet.get("state",{}))
			client.message_received.connect(func(msg):
				for entry: Dictionary in msg.get("actors",[]):
					if entry.get("id","")==ids[0]:own_motion=entry.duplicate())
		else:client.message_received.connect(observe)
		if not check((await request(i,"join",{"character":ids[i]})).get("ok",false),"Join on fresh character"):await finish();return
		check(not (await request(i,"learn_dance",{"dance":Lessons.SLEEVE})).ok,"City cannot sell a Yujing lesson")
		place(i,Vector3(13,.2,41.5))
		if not check((await request(i,"travel",{"destination":"jade"})).get("ok",false),"Travel to Yujing via server ferry"):await finish();return
		check(not (await request(i,"learn_dance",{"dance":Lessons.DRUM})).ok,"Yujing ferry dock is too far from the teacher")
	var post: Vector3=server.maps.jade.targets[Lessons.TEACHER].node.position
	place(0,post+Vector3(.55,.08,.95))
	place(1,post+Vector3(-.9,.08,1.35))
	await create_timer(.65).timeout
	var first: Dictionary=server.actors[ids[0]].state
	var second: Dictionary=server.actors[ids[1]].state
	var balance: int=first.coins
	for id: String in Lessons.COURSES:
		check(not (await request(0,"emote",{"id":id})).ok,"Server blocks unlearned "+id)
	var sample: String=Lessons.COURSES.keys()[0]
	check(not (await request(0,"learn_dance",{"dance":"unknown choreography"})).ok and first.coins==balance,"Invalid course preserves wallet and repertoire")
	first.coins=1
	check(not (await request(0,"learn_dance",{"dance":sample})).ok and first.coins==1,"Insufficient balance rejected without a charge")
	first.coins=balance
	for id: String in Lessons.COURSES:
		var result:=await request(0,"learn_dance",{"dance":id})
		balance-=int(Lessons.COURSES[id][1])
		if not check(result.ok and first.coins==balance and id in snapshot.get("learned_dances",[]),"Purchase committed and snapshotted "+id):await finish();return
		check(not (await request(0,"learn_dance",{"dance":id})).ok and first.coins==balance,"Duplicate course leaves wallet intact "+id)
		check(not (await request(1,"emote",{"id":id})).ok and not Lessons.may_perform(second,id),"Second client cannot play the first client's lesson "+id)
		var dance:=await request(0,"emote",{"id":id})
		check(dance.ok and await until(func():return observer_actor.emote==id and observer_actor.dance_rig!=null),"Observer's character rig receives "+id)
		if id==Lessons.PIPA:
			await create_timer(.45).timeout
			await request(1,"leave")
			reset_observer_scene()
			check((await request(1,"join",{"character":ids[1]})).ok and await until(func():return seen.get("emote","")==id and seen.get("emote_age",0.)>.40 and observer_actor.emote==id),"Observer rejoins mid-phrase on the current beat")
		check((await request(0,"emote",{"id":id})).ok and await until(func():return observer_actor.emote=="" and observer_actor.dance_rig==null),"Spectator releases the rig after stop "+id)
	var saved: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(server.save_path))
	check(saved.characters[ids[0]].learned_dances.size()==6 and saved.characters[ids[0]].coins==balance,"Server persisted all six lessons and final wallet")
	check(saved.characters[ids[1]].get("learned_dances",[]).is_empty(),"Server saved the observer separately")
	await request(0,"leave");snapshot.clear()
	check((await request(0,"join",{"character":ids[0]})).ok and snapshot.get("learned_dances",[]).size()==6 and int(snapshot.get("coins",-1))==balance,"Dancer reconnects with six lessons and same wallet")
	for i in 2:
		var dock := Routes.arrival("jade")
		place(i,Vector3(dock[0],dock[1],dock[2]))
		check((await request(i,"travel",{"destination":"city"})).ok,"Free ferry home")
	place(0,Vector3(0,.14,9));place(1,Vector3(1.5,.14,10));reset_observer_scene()
	if not check(await until(func():return server.pawns[ids[0]].can_emote()),"Dancer has landed after ferry travel"):await finish();return
	var city_dance:=await request(0,"emote",{"id":Lessons.LION})
	if not check(city_dance.ok,"A Yujing lesson starts on Island City"):await finish();return
	check(await until(func():return observer_actor.emote==Lessons.LION and observer_actor.dance_rig!=null),"Second client sees the Chinese dance on Island City")
	var steps: Array=[]
	for k in range(1,5):
		steps.append({"seq":int(own_motion.ack)+k,"direction":[1.,0.,0.],"running":false,"jump":false})
	clients[0].send({"type":"motion","generation":own_motion.generation,"inputs":steps})
	check(await until(func():return observer_actor.emote.is_empty() and observer_actor.dance_rig==null),"Motion input stops the dancer on the observing client")
	await test_previous_server_repertoire(post)
	await finish()
