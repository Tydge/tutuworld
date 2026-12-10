extends "res://tests/two_player_world.gd"
## Start the isolated loopback account fixture first, as for multiplayer_rules.
const Session=preload("res://scripts/services/session.gd")

func run() -> void:
	if not await start_server("reconnect"):
		await finish_test("RECONNECT_RESULT")
		return
	var session:=Session.new()
	session.name="Session"
	root.add_child(session)
	var suffix:=Crypto.new().generate_random_bytes(6).hex_encode()
	var result:=await session.login_online("register",{"username":"net_"+suffix,"password":"private-loopback"},endpoint)
	if not check(result.get("ok",false),"Register against isolated account service"):
		await finish_test("RECONNECT_RESULT")
		return
	var remote=session.remote
	remote.close()
	check(not session.reconnecting,"Loss at character selection does not start an empty join loop")
	result=await session.create_online_character("山谷归客","bunny","bow_rose")
	if not check(result.get("ok",false),"Restore account before creating and joining"):
		await finish_test("RECONNECT_RESULT")
		return
	var id:=session.active_character_id
	var first_peer:int=server.serial
	var first_socket=remote.socket
	var token:=session.online_token
	result=await remote.request("logout",{"token":"not-this-session"})
	check(not result.ok and server.actors.has(id),"A foreign token cannot log out this character")
	# Leave the TCP socket open but remove all downlink data, then advance only
	# the client's silence timer. The normal reconnect itself runs in real time.
	server.set_process(false)
	await create_timer(.25).timeout
	remote.last_received_ms=Time.get_ticks_msec()-remote.SILENCE_MS-100
	await process_frame
	await process_frame
	check(not remote.connected and session.reconnecting,"Detect a silent half-open link")
	server.set_process(true)
	var deadline:=Time.get_ticks_msec()+15000
	while not session.online_joined and Time.get_ticks_msec()<deadline:await process_frame
	check(session.online_joined and not session.reconnecting and remote.socket!=first_socket,"Resume with a new transport")
	check(server.actors.size()==1 and server.actors.has(id) and not server.peers.has(first_peer),"The prior session releases the actor exactly once")
	check(session.active_character_id==id and session.state().coins==500,"Keep character identity and balance")
	check(remote.link_stale(16000,15999,1000) and not remote.link_stale(16000,15999,15500),"Downlink traffic cannot conceal a failed uplink")
	var path: String=server.save_path
	server.save_path=path.path_join("missing/world.json")
	check(not await session.leave_online() and session.online_joined and server.actors.has(id),"Client remains online when the server cannot save")
	server.save_path=path
	result=await session.logout_online()
	check(result.ok and not session.is_online() and not server.actors.has(id),"Saved logout restores local play")
	var probe:=Transport.new()
	root.add_child(probe)
	await probe.ensure_connected(endpoint)
	result=await probe.request("resume",{"token":token})
	check(not result.ok,"Logout invalidates the old token")
	probe.close()
	probe.queue_free()
	await finish_test("RECONNECT_RESULT")
