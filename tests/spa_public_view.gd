extends "res://tests/spa_playthrough.gd"
## A returning public visitor uses real keyboard input, the ordinary camera and the live server.
const TOWN:="city"
var arrivals:=0
var guest_phases:Dictionary={}
var friend:Node
var expected_login:Dictionary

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
	var result:Dictionary=await session.login_online("login",{"username":login.username,"password":login.password},endpoint)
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
	print("SPA_PUBLIC_VIEW_RESULT ",JSON.stringify({"checks":passes+failures.size(),"failures":failures,"motion_packets":arrivals,"guest_phases":guest_phases.keys()}))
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
	for i in 75:await RenderingServer.frame_post_draw
	await shot("public-seated")
	friend=Session.new();friend.name="ReturningFriend";root.add_child(friend)
	var auth:Dictionary=await friend.login_online("login",{"username":expected_login.username,"password":expected_login.password},OS.get_environment("TUTU_SPA_ACCEPTANCE_ENDPOINT"))
	if not check(auth.get("ok",false) and not auth.characters.is_empty(),"第二名独立普通访客回到温泉"):return
	var entered:Dictionary=await friend.select_online_character(auth.characters[0].id)
	if not check(entered.get("ok",false) and friend.state().map_id==TOWN,"两名玩家同时在正式海岛城"):return
	deadline=Time.get_ticks_msec()+8000
	while not game.online_view.replicas.has(friend.active_character_id) and Time.get_ticks_msec()<deadline:await process_frame
	check(game.online_view.replicas.has(friend.active_character_id),"在原生场景中画出现场另一名访客")
	print("SPA_PUBLIC_STEADY_BEGIN ",Time.get_datetime_string_from_system(true))
	deadline=Time.get_ticks_msec()+92500
	while Time.get_ticks_msec()<deadline:await process_frame
	print("SPA_PUBLIC_STEADY_END ",Time.get_datetime_string_from_system(true))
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
