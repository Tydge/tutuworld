extends "res://tests/spa_playthrough.gd"
## A returning public visitor uses real keyboard input, the ordinary camera and the live server.
const TOWN:="city"
const PublicLogin=preload("res://tests/fixtures/public_login.gd")
var arrivals:=0
var guest_phases:Dictionary={}
var friend:Node
var expected_login:Dictionary
var frame_data:Dictionary={}
var walk_data:Dictionary={}
var friend_generation:=-1
var friend_sequence:=0
var friend_packets:Array[int]=[]
var guest_previous:Dictionary={}
var guest_distances:Dictionary={}
var guest_step_count:=0
var guest_max_step:=0.
var guest_total:=0.
var visible_guest_metres:=0.

func run() -> void:
	var path:=OS.get_environment("TUTU_SPA_ACCEPTANCE_LOGINS")
	var endpoint:=OS.get_environment("TUTU_SPA_ACCEPTANCE_ENDPOINT")
	if not OS.get_cmdline_user_args().has("--test") or DisplayServer.get_name()=="headless" or not FileAccess.file_exists(path) or endpoint.is_empty():
		printerr("Provide the returning visitor's test login, endpoint and a graphics device.")
		quit(2);return
	out=Evidence.output_dir()
	root.size=Vector2i(1280,800)
	session=Session.new();session.name="Session";root.add_child(session)
	session.settings.background_throttle=false;session.settings.sound=false
	Engine.max_fps=60
	var credentials:Array=JSON.parse_string(FileAccess.get_file_as_string(path))
	var login:Dictionary=credentials[0]
	expected_login=credentials[1]
	session.online_message.connect(observe_world)
	var result:Dictionary=await PublicLogin.sign_in(session,login,endpoint)
	if check(result.get("ok",false) and not result.get("characters",[]).is_empty(),"现有访客进入正式账号"):
		var joined:Dictionary=await session.select_online_character(result.characters[0].id)
		if check(joined.get("ok",false) and session.state().map_id==TOWN,"角色与公开庭院从服务器恢复"):
			await bath_in_town()
	if is_instance_valid(game):
		game.queue_free()
		await process_frame
		await process_frame
	if is_instance_valid(friend):
		if friend.is_online():await friend.leave_online()
		friend.queue_free()
	if session.is_online():await session.leave_online()
	session.queue_free()
	for i in 3:await process_frame
	var guest_motion:={"walking_guests":guest_distances.size(),"moving_render_samples":guest_step_count,"metres":guest_total,"metres_in_camera_view":visible_guest_metres,"max_frame_metres":guest_max_step}
	print("SPA_PUBLIC_VIEW_RESULT ",JSON.stringify({"checks":passes+failures.size(),"failures":failures,"motion_packets":arrivals,"guest_phases":guest_phases.keys(),"on_screen":frame_data,"peer_walk":walk_data,"rendered_guest_motion":guest_motion}))
	quit(0 if failures.is_empty() else 1)

func observe_world(message:Dictionary) -> void:
	if message.get("type","")!="motion":return
	arrivals+=1
	for guest:Dictionary in message.get("spa_guests",[]):guest_phases[guest.get("phase","")]=true

func bath_in_town() -> void:
	change_scene_to_file("res://scenes/city.tscn");await scene_changed
	game=current_scene
	var deadline:=Time.get_ticks_msec()+30000
	while (game.preparing or not is_instance_valid(game.online_view) or not is_instance_valid(game.spa)) and Time.get_ticks_msec()<deadline:await process_frame
	if not check(is_instance_valid(game.online_view) and is_instance_valid(game.spa),"公开客户端原生场景与网络人物已绘制"):return
	for i in 20:await physics_frame
	var original:Dictionary=session.state().equipment.duplicate(true)
	var row:Dictionary={}
	for piece:Dictionary in session.spa_site(TOWN).get("elements",[]):
		if Catalog.ITEMS[piece.kind].group=="pool":row=piece;break
	if not check(not row.is_empty(),"服务器送达的庭院中有可用汤池"):return
	var pose:=Sites.from_row(TOWN,row)
	var door:Vector3=pose*Catalog.approach(row.kind)
	var here:Vector3=game.bunny.position
	var route:Array[Vector3]=[]
	if not Sites.on_deck(TOWN,here):
		route.assign([Vector3(1,0,26),Vector3(-19,0,35),Vector3(-19,0,42),Vector3(-19,0,58)])
	route.append_array([Vector3(-18.8,0,63.5),Vector3(door.x,0,63.5),door])
	game.bunny.run_enabled=true
	for mark:Vector3 in route:
		if not check(await walk_to(mark,700),"用行走输入沿步道路面到达 "+str(Vector2(mark.x,mark.z))):return
	if not check(await walk_to(pose*Vector3(0,0,-.25),240) and wet(),"公网实际跑入水里显示头巾并隐藏原服装"):return
	game.yaw=.45;game.pitch=.31;game.distance_=6.0
	await key(KEY_E)
	deadline=Time.get_ticks_msec()+6000
	while (game.spa.local_use.get("id","")!=row.id or game.bunny.action!="spa_bathe") and Time.get_ticks_msec()<deadline:await process_frame
	if not check(game.spa.local_use.get("id","")==row.id and game.bunny.action=="spa_bathe","按 E 获得服务端席位并播放泡澡动作"):return
	game.yaw=game.bunny.visual_heading()+.28
	for i in 75:await RenderingServer.frame_post_draw
	await shot("public-seated")
	game.hud.toggle_photo()
	await shot("public-bath-portrait")
	game.hud.toggle_photo()
	friend=Session.new();friend.name="ReturningFriend";root.add_child(friend)
	friend.settings.background_throttle=false
	Engine.max_fps=60
	friend.online_message.connect(receive_friend)
	var auth:Dictionary=await PublicLogin.sign_in(friend,expected_login,OS.get_environment("TUTU_SPA_ACCEPTANCE_ENDPOINT"))
	if not check(auth.get("ok",false) and not auth.characters.is_empty(),"第二名独立普通访客回到温泉"):return
	var entered:Dictionary=await friend.select_online_character(auth.characters[0].id)
	if not check(entered.get("ok",false) and friend.state().map_id==TOWN,"两名玩家同时在正式海岛城"):return
	deadline=Time.get_ticks_msec()+8000
	while not game.online_view.replicas.has(friend.active_character_id) and Time.get_ticks_msec()<deadline:await process_frame
	if not check(game.online_view.replicas.has(friend.active_character_id),"在原生场景中画出现场另一名访客"):return
	await follow_friend()
	print("SPA_PUBLIC_STEADY_BEGIN ",Time.get_datetime_string_from_system(true))
	RenderingServer.frame_post_draw.connect(track_walking_guests)
	deadline=Time.get_ticks_msec()+92500
	for i in 35:await RenderingServer.frame_post_draw
	var times:Array[float]=[]
	var prior:int=Time.get_ticks_usec()
	for i in 240:
		await RenderingServer.frame_post_draw
		var now:int=Time.get_ticks_usec()
		times.append((now-prior)/1000.);prior=now
	times.sort()
	frame_data={"samples":times.size(),"fps":1000.*times.size()/float(times.reduce(func(total,x):return total+x,0.)),"p95_ms":times[227],"max_ms":times[-1],"hard_corrections":game.online_view.prediction.hard_corrections,"renderer":RenderingServer.get_video_adapter_name(),"view":str(root.size)}
	while Time.get_ticks_msec()<deadline:await process_frame
	RenderingServer.frame_post_draw.disconnect(track_walking_guests)
	print("SPA_PUBLIC_STEADY_END ",Time.get_datetime_string_from_system(true))
	check(guest_total>3.0 and visible_guest_metres>1. and guest_step_count>60 and guest_max_step<.85,"正式服汤客在原生画面中连续步行，没有跨步跳位")
	await key(KEY_E)
	deadline=Time.get_ticks_msec()+6000
	while not game.spa.local_use.is_empty() and Time.get_ticks_msec()<deadline:await process_frame
	if not check(game.spa.local_use.is_empty(),"再次按 E 放开公网席位"):return
	if not check(await walk_to(door+pose.basis.z*.6,280),"角色可以从池沿跑回干地"):return
	for i in 15:await physics_frame
	var clad:bool=game.bunny.find_children("Wardrobe_*","Node3D",true,false).any(func(n):return n.is_visible_in_tree())
	check(not game.bunny.head.has_node("SpaTowel") and clad and session.state().equipment==original,"走到岸上取下头巾并穿回入水前同一套衣饰")
	await shot("public-dry")
	check(arrivals>20 and not guest_phases.is_empty(),"网上持续收到移动广播和真实汤客活动")

func track_walking_guests() -> void:
	var current:Dictionary={}
	for id:String in game.spa.guests:
		var state:Dictionary=game.spa.guests[id]
		var phase:String=state.row.phase
		if phase!="walk" and phase!="exit":continue
		var position:Vector3=state.actor.get_global_transform_interpolated().origin
		current[id]={"phase":phase,"position":position}
		if not guest_previous.has(id) or guest_previous[id].phase!=phase:continue
		var previous:Vector3=guest_previous[id].position
		var distance:=position.distance_to(previous)
		if distance<=.001:continue
		guest_step_count+=1
		guest_total+=distance
		guest_distances[id]=true
		guest_max_step=maxf(guest_max_step,distance)
		if game.camera.is_position_in_frustum(position+Vector3.UP*.8):visible_guest_metres+=distance
	guest_previous=current

func receive_friend(message:Dictionary) -> void:
	if message.get("type","")!="motion":return
	friend_packets.append(Time.get_ticks_usec())
	for row:Dictionary in message.get("actors",[]):
		if row.get("id","")==friend.active_character_id and friend_generation!=int(row.generation):
			friend_generation=int(row.generation)
			friend_sequence=int(row.ack)

func follow_friend() -> void:
	var peer:Node3D=game.online_view.replicas[friend.active_character_id].actor
	var limit:=Time.get_ticks_msec()+4000
	while friend_generation<0 and Time.get_ticks_msec()<limit:await process_frame
	if not check(friend_generation>=0,"同行玩家收到正式服的运动序号"):return
	var toward:Vector3=peer.global_position-game.bunny.global_position
	game.yaw=atan2(-toward.x,-toward.z)
	game.pitch=.30
	game.distance_=13.
	for i in 45:await physics_frame
	var start:Vector3=peer.position
	var frames: Array[Vector3]=[]
	var visible_frames:Array[int]=[]
	var record:=func():
		var position:Vector3=peer.get_global_transform_interpolated().origin
		frames.append(position)
		visible_frames.append(int(game.camera.is_position_in_frustum(position+Vector3.UP*.8)))
	RenderingServer.frame_post_draw.connect(record)
	var batch:=[]
	friend_packets.clear()
	for i in 156:
		friend_sequence+=1
		batch.append({"seq":friend_sequence,"direction":[0.,0.,1. if i<132 else 0.],"jump":false,"running":false})
		if batch.size()==3:
			friend.remote.send({"type":"motion","generation":friend_generation,"inputs":batch})
			batch=[]
		await physics_frame
	RenderingServer.frame_post_draw.disconnect(record)
	var forward:=0.;var back:=0.
	for i in range(1,frames.size()):
		forward=maxf(forward,frames[i].z-frames[i-1].z)
		back=maxf(back,frames[i-1].z-frames[i].z)
	var gaps:Array[float]=[]
	for i in range(1,friend_packets.size()):gaps.append((friend_packets[i]-friend_packets[i-1])/1000.)
	gaps.sort()
	var moved:=peer.position.z-start.z
	walk_data={"metres":moved,"rendered_frames":frames.size(),"in_camera_view":visible_frames.count(1),"wire_intervals":gaps.size(),"wire_p95_ms":gaps[ceili(gaps.size()*.95)-1] if not gaps.is_empty() else 0.,"wire_max_ms":gaps[-1] if not gaps.is_empty() else 0.,"max_forward_frame_m":forward,"max_reverse_frame_m":back}
	check(moved>2. and frames.size()>=35 and visible_frames.count(1)>frames.size()*.5 and back<.18 and forward<.85,"公网中同行者实际穿过门廊，旁观画面连续前进")
	await shot("public-peer-arrived")
