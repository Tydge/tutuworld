extends "res://tests/two_player_world.gd"

func run() -> void:
	if not await start_server("server-resilience") or not await new_connection(0):
		await finish_test("SERVER_RESILIENCE")
		return
	var peer: int = server.serial
	var key: String = ids[0]
	var pawn = server.pawns[key]
	var generation: int = pawn.network_generation
	for invalid in [{"seq":1.5}, {"direction":[1e100,0,0]}, {"jump":"false"}, {"running":1}]:
		var sample := {"seq":1,"direction":[1,0,0]}
		sample.merge(invalid,true)
		server.receive(peer,{"type":"motion","generation":generation,"inputs":[sample]})
		check(pawn.network_received == 0 and pawn.network_queue.is_empty(),"Ignore unsafe input " + str(invalid.keys()))
		pawn.reset_network_motion()
		generation = pawn.network_generation
	var input := {"seq":1,"direction":[1,0,0]}
	server.receive(peer,{"type":"motion","generation":generation,"inputs":[input,{"seq":2,"direction":[]}]})
	check(pawn.network_received == 0 and pawn.network_queue.is_empty(),"Invalid batch does not partially advance the driver")
	pawn.reset_network_motion()
	server.receive(peer,{"type":"motion","generation":pawn.network_generation,"inputs":[input]})
	check(pawn.network_received == 1 and pawn.network_queue.size() == 1,"Next valid input is accepted")
	for bad_id in [null,"",123,"   "]:
		server.receive(peer,{"type":"request","id":bad_id,"verb":"join","args":{"character":key}})
		check(not server.peers[peer].has("join_request"),"Reject missing, empty or non-text request ID")
		server.peers[peer].erase("join_request")
	var before: int = server.checkpoint.generation
	var start := Time.get_ticks_usec()
	for i in 6:
		server.execute_player(peer,{"id":"end-%d"%i},"end_talk",{})
	print("TRANSIENT_ACTIONS elapsed_us=", Time.get_ticks_usec()-start," writes=",server.checkpoint.generation-before)
	check(server.checkpoint.generation == before,"Closing a conversation does not rewrite the world")
	server.peers[peer].authenticating = true
	server.receive(peer,{"type":"request","id":"blocked","verb":"join","args":{"character":key}})
	check(not server.peers[peer].has("join_request"),"Account transition cannot enqueue a late join")
	server.peers[peer].erase("join_request")
	server.peers[peer].authenticating = false
	var path: String = server.save_path
	server.save_path = path.path_join("blocked/world.json")
	var result: Dictionary = await clients[0].request("leave")
	check(not result.ok and server.actors.has(key) and server.peers[peer].character == key,"Failed leave keeps the live character")
	server.save_path = path
	if server.actors.has(key):
		result = await clients[0].request("leave")
		check(result.ok and not server.actors.has(key),"Leave succeeds when storage recovers")
		result = await clients[0].request("join",{"character":key})
		check(result.ok and server.actors.has(key),"Can rejoin after a successful retry")
	await finish_test("SERVER_RESILIENCE")
