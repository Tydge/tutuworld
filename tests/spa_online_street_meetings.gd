extends "res://tests/spa_multiplayer_acceptance.gd"
## Two real clients visiting the ridge. The resident must make room for the oncoming player and the person beside them.
const DoubleMeeting=preload("res://tests/fixtures/spa_two_residents.gd")
const Meeting=preload("res://tests/fixtures/spa_street_meeting.gd")
const Maps=preload("res://scripts/services/map_routes.gd")
const View=preload("res://tests/fixtures/spa_street_view.gd")
var sequence:=0

func street_frame_context() -> Dictionary:
	var guests:Dictionary={}
	for visit:Dictionary in server.spa_live("icefield").get("guests",[]):
		guests[visit.resident_id]={"phase":visit.phase,"position":visit.position}
	return {"originals":guests,"snapshot_timer":server.snapshot_timer,"save_timer":server.save_timer,"next_motion_slot":server.motion_slot}

func run() -> void:
	if not await start_server("spa-street-traffic"):
		await finish_test("SPA_ONLINE_STREET_MEETINGS_RESULT");return
	var paired:=OS.get_cmdline_user_args().has("--two-residents")
	var map_id:="icefield" if paired else "valley"
	var graphical:=OS.get_cmdline_user_args().has("--road-view")
	var observer:=graphical and OS.get_cmdline_user_args().has("--observe-from-side")
	var walker_index:=1 if observer else 0
	if graphical:root.size=Vector2i(1280,800)
	server.world.state.time=server.world.DAY_SECONDS*14.25/24.
	server.epoch=Time.get_unix_time_from_system()-server.world.state.time
	for i in 2:
		var species: String=["bunny","panda"][i] if observer else ""
		var logged:=await join_spa_player(i,species) if graphical else await new_connection(i)
		if not logged:
			await finish_test("SPA_ONLINE_STREET_MEETINGS_RESULT");return
		if graphical:
			clients[i].message_received.connect(func(message:Dictionary):
				if message.get("type","")=="motion":
					for row:Dictionary in message.actors:received[i][row.id]=row)
			players[i].settings.background_throttle=false;players[i].settings.sound=false
		var dock:=Maps.dock("city");place(i,Vector3(dock.x,.08,dock.y))
		var travel:Dictionary=await clients[i].request("travel",{"destination":map_id})
		if not check(travel.get("ok",false),"真实客户端分别从原轮渡入岛 "+map_id+" "+str(i)):
			await finish_test("SPA_ONLINE_STREET_MEETINGS_RESULT");return
	var world:Node3D=server.maps[map_id]
	while not world.navigation.ready_for_paths:await process_frame
	var walker:CharacterBody3D=server.pawns[ids[walker_index]]
	var beside:CharacterBody3D=server.pawns[ids[1-walker_index]]
	sequence=walker.network_received
	var move:=func(direction:Vector3,tick:int):
		if tick%3!=0:return
		var bundle:=[]
		for i in 3:
			sequence+=1;bundle.append({"seq":sequence,"direction":[direction.x,0.,direction.z],"running":true,"jump":false})
		clients[walker_index].send({"type":"motion","generation":walker.network_generation,"inputs":bundle})
	var meeting:=Meeting.new()
	var visual:=View.new()
	if graphical:
		for peer in server.peers:server.send_snapshot(peer)
		change_scene_to_file(Maps.scene(map_id));await scene_changed
		var scene:=current_scene
		while scene.preparing or not is_instance_valid(scene.online_view) or not scene.online_view.replicas.has(ids[1]):await process_frame
		Engine.max_fps=60
		if OS.get_cmdline_user_args().has("--north-corner"):visual.frame_context=street_frame_context
		if observer:
			visual.capture_radius=9.5
			visual.extra_camera_distance=3.
		meeting.positioned.connect(func(guest:CharacterBody3D):
			walker.reset_network_motion()
			if not paired:beside.reset_network_motion()
			visual.begin(scene,beside if observer else walker,guest,ids[1],server.actor_packet(ids[0]),DoubleMeeting.SECOND if paired else "",-1. if paired else 1.))
		if not observer:
			move=func(direction:Vector3,_tick:int):
				if direction.is_zero_approx():Input.action_release("move_up")
				else:
					scene.yaw=atan2(-direction.x,-direction.z);Input.action_press("move_up")
	var result:Dictionary
	if paired:
		result=await DoubleMeeting.new().run(self,world,walker,beside,move,meeting)
	else:
		result=await meeting.trial(world,walker,beside,move,self,OS.get_cmdline_user_args().has("--standing-player"))
	if graphical and visual.game:
		result.native_view=visual.finish(self)
		result.native_view.camera_role="standing_roadside_observer" if observer else "moving_player"
		result.native_view.camera_player_species=visual.game.bunny.rig_profile.species_id
		print("SPA_HEADON_PREDICTION ",JSON.stringify(result.native_view))
	if not result.is_empty():
		var target_ids:Array=[DoubleMeeting.FIRST,DoubleMeeting.SECOND] if paired else [result.travelling_resident_id]
		for who:String in target_ids:
			for i in 2:check(received[i].has(who),"在场两客户端各自收到会车原居民的同一运动标识 "+who+" "+str(i))
		var file:=FileAccess.open(Evidence.output_dir().path_join("street-meeting.json"),FileAccess.WRITE)
		if file:file.store_string(JSON.stringify(result,"  "))
	await finish_test("SPA_ONLINE_STREET_MEETINGS_RESULT")
