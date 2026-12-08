extends "res://tests/spa_playthrough.gd"
## A returning public visitor uses real keyboard input, the ordinary camera and the live server.
const TOWN:="city"
const PublicLogin=preload("res://tests/fixtures/public_login.gd")
const ServiceRoles=preload("res://tests/fixtures/spa_service_roles.gd")
const FrameTrace=preload("res://tests/fixtures/spa_frame_trace.gd")
var arrivals:=0
var previous_wire_ms:=0
var previous_wire_tick:=0
var wire_gaps:Array[int]=[]
var long_wire_gaps:Array[Dictionary]=[]
var guest_phases:Dictionary={}
var friend:Node
var expected_login:Dictionary
var frame_data:Dictionary={}
var prediction_phase:="world_entry"
var previous_hard_count:=0
var correction_events:Array[Dictionary]=[]
var reconciliation_input:Dictionary={}
var walk_data:Dictionary={}
var friend_generation:=-1
var friend_sequence:=0
var friend_packets:Array[int]=[]
var guest_previous:Dictionary={}
var residents:Dictionary={}
var observed_residents:Dictionary={}
var invalid_residents:Dictionary={}
var depth:Dictionary={}
var seated_residents:Dictionary={}
var resident_pose_frames:Dictionary={}
var on_duty:Dictionary={}
var wire_residents:Dictionary={}
var duty_report:Dictionary={}
var guest_distances:Dictionary={}
var guest_step_count:=0
var guest_max_step:=0.
var guest_total:=0.
var visible_guest_metres:=0.
var visible_straight_gaps:=0
var longest_visible_gap_ms:=0.
var longest_gap_guest:=""
var previous_draw_usec:=0
var steady_frame_times:Array[float]=[]
var long_render_frames:Array[Dictionary]=[]
var steady_trace:FrameTrace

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
	var guest_motion:={"walking_guests":guest_distances.size(),"moving_render_samples":guest_step_count,"metres":guest_total,"metres_in_camera_view":visible_guest_metres,"max_frame_metres":guest_max_step,"visible_straight_intervals":visible_straight_gaps,"max_visible_straight_interval_ms":longest_visible_gap_ms,"longest_gap_guest":longest_gap_guest,"resident_ids":observed_residents.keys(),"original_roster":residents.keys(),"seated_residents":seated_residents.keys(),"invalid_residents":invalid_residents.keys(),"player_waterline":depth}
	wire_gaps.sort()
	var wire:={"intervals":wire_gaps.size(),"over_250_ms":long_wire_gaps}
	if not wire_gaps.is_empty():
		wire["p95_ms"]=wire_gaps[ceili(wire_gaps.size()*.95)-1]
		wire["max_ms"]=wire_gaps.back()
	print("SPA_PUBLIC_VIEW_RESULT ",JSON.stringify({"checks":passes+failures.size(),"failures":failures,"motion_packets":arrivals,"motion_delivery":wire,"guest_phases":guest_phases.keys(),"on_screen":frame_data,"peer_walk":walk_data,"rendered_guest_motion":guest_motion,"on_duty":duty_report}))
	quit(0 if failures.is_empty() else 1)

func trace_prediction() -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.online_view):return
	var prediction=game.online_view.prediction
	if prediction.hard_corrections>previous_hard_count:
		var event:={"phase":prediction_phase,"physics_frame":Engine.get_physics_frames(),"total":prediction.hard_corrections,"position":str(game.bunny.position),"seated":game.bunny.seated,"unacknowledged":prediction.history.size(),"rtt_ms":session.remote.round_trip_ms,"largest_error_so_far_m":prediction.max_error,"prior_snapshot":reconciliation_input}
		correction_events.append(event)
		print("SPA_PUBLIC_PREDICTION_EVENT ",JSON.stringify(event))
	previous_hard_count=prediction.hard_corrections
	if prediction.pending.is_empty():return
	var row:Dictionary=prediction.pending
	reconciliation_input={"ack":row.get("ack"),"generation":row.get("generation"),"server_position":row.get("position"),"local_before":str(game.bunny.position),"seated":game.bunny.seated,"action":game.bunny.action}
	for frame:Dictionary in prediction.history:
		if frame.input.seq==row.get("ack"):
			reconciliation_input["predicted_at_ack"]=frame.state.position
			break

func observe_world(message:Dictionary) -> void:
	if message.get("type","")!="motion":return
	arrivals+=1
	var now:=Time.get_ticks_msec()
	var tick:=int(message.get("tick",0))
	if previous_wire_ms>0:
		var duration:=now-previous_wire_ms
		wire_gaps.append(duration)
		if duration>250:
			long_wire_gaps.append({"ms":duration,"phase":prediction_phase,"utc":Time.get_datetime_string_from_system(true),"server_tick_delta":tick-previous_wire_tick,"rtt_ms":session.remote.round_trip_ms})
	previous_wire_ms=now
	previous_wire_tick=tick
	for guest:Dictionary in message.get("spa_guests",[]):
		guest_phases[guest.get("phase","")]=true
		wire_residents[str(guest.get("resident_id",""))]=true

func bath_in_town() -> void:
	if OS.get_cmdline_user_args().has("--windowed-steady"):
		root.mode=Window.MODE_WINDOWED
		for i in 15:await process_frame
		root.size=Vector2i(1280,800)
		root.grab_focus()
	change_scene_to_file("res://scenes/city.tscn");await scene_changed
	game=current_scene
	var deadline:=Time.get_ticks_msec()+30000
	while (game.preparing or not is_instance_valid(game.online_view) or not is_instance_valid(game.spa)) and Time.get_ticks_msec()<deadline:await process_frame
	if not check(is_instance_valid(game.online_view) and is_instance_valid(game.spa),"公开客户端原生场景与网络人物已绘制"):return
	physics_frame.connect(trace_prediction)
	for i in 20:await physics_frame
	for npc:CharacterBody3D in game.npcs:residents[str(npc.name)]=npc.get_instance_id()
	on_duty=ServiceRoles.split(game).protected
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
	else:
		var local:=pose.affine_inverse()*here
		if Catalog.pool_contains(row.kind,Vector2(local.x,local.z)):
			route.assign([pose.origin,door,Vector3(door.x,0,63.5)])
	route.append_array([Vector3(-18.8,0,63.5),Vector3(door.x,0,63.5),door])
	game.bunny.run_enabled=true
	prediction_phase="walking_to_pool"
	for mark:Vector3 in route:
		if not check(await walk_to(mark,700),"用行走输入沿步道路面到达 "+str(Vector2(mark.x,mark.z))):return
	if not check(await walk_to(pose*Vector3(0,0,-.25),240) and wet(),"公网实际跑入水里显示头巾并隐藏原服装"):return
	game.yaw=.45;game.pitch=.31;game.distance_=6.0
	prediction_phase="taking_seat"
	await key(KEY_E)
	deadline=Time.get_ticks_msec()+6000
	while (game.spa.local_use.get("id","")!=row.id or game.bunny.action!="spa_bathe") and Time.get_ticks_msec()<deadline:await process_frame
	if not check(game.spa.local_use.get("id","")==row.id and game.bunny.action=="spa_bathe","按 E 获得服务端席位并播放泡澡动作"):return
	game.yaw=game.bunny.visual_heading()+.28
	for i in 75:await RenderingServer.frame_post_draw
	depth=BathCheck.waterline(game.bunny,game.spa.models[row.id])
	check(BathCheck.neck_deep(depth),"正式服坐下后渲染水面实际及颈且嘴部露出")
	var seated_at:Vector3=game.bunny.global_position
	await shot("public-seated")
	game.hud.toggle_photo()
	await shot("public-bath-portrait")
	game.hud.toggle_photo()
	prediction_phase="friend_arriving"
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
	prediction_phase="steady_bath"
	var hard_at_steady_start:int=game.online_view.prediction.hard_corrections
	if OS.get_cmdline_user_args().has("--trace-steady-frames"):
		steady_trace=FrameTrace.new()
		steady_trace.begin(game)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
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
	frame_data["window_mode"]=root.mode
	frame_data["render_scale"]=root.scaling_3d_scale
	if OS.get_cmdline_user_args().has("--windowed-steady"):
		check(root.mode==Window.MODE_WINDOWED and root.size==Vector2i(1280,800),"普通桌面窗口实际以 1280 × 800 显示正式服温泉")
	while Time.get_ticks_msec()<deadline:await process_frame
	# Long trips still use the original street route. Observe late arrivals for one
	# more visit cycle without changing the measured 240-frame rendering sample.
	var last_arrival_deadline:=deadline+85000
	while (seated_residents.is_empty() or observed_residents.size()<2) and Time.get_ticks_msec()<last_arrival_deadline:await process_frame
	frame_data["hard_at_steady_start"]=hard_at_steady_start
	frame_data["hard_at_steady_end"]=game.online_view.prediction.hard_corrections
	frame_data["hard_during_steady"]=game.online_view.prediction.hard_corrections-hard_at_steady_start
	steady_frame_times.sort()
	var n:=steady_frame_times.size()
	if n>0:
		frame_data["whole_steady"]={"frames":n,"p95_ms":steady_frame_times[ceili(.95*n)-1],"p99_ms":steady_frame_times[ceili(.99*n)-1],"max_ms":steady_frame_times.back(),"over_50_ms":long_render_frames.size(),"long_frames":long_render_frames}
	check(frame_data.p95_ms<=25. and frame_data.max_ms<=50. and frame_data.hard_corrections==0 and frame_data.hard_during_steady==0,"公网双人游玩稳态渲染P95不超过25毫秒，未出现位置硬纠正")
	if OS.get_cmdline_user_args().has("--strict-frame-budget"):
		check(n>0 and long_render_frames.is_empty(),"整段双人游玩每个显示间隔均不超过50毫秒")
	check(observed_residents.size()>=2 and invalid_residents.is_empty() and not seated_residents.is_empty(),"正式服至少两位原有居民赴汤，现场见到同一居民的入浴姿态和头巾")
	check_duty_stations()
	RenderingServer.frame_post_draw.disconnect(track_walking_guests)
	if steady_trace:
		steady_trace.finish()
		frame_data["render_trace_windows"]=steady_trace.windows
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),false)
	print("SPA_PUBLIC_STEADY_END ",Time.get_datetime_string_from_system(true))
	prediction_phase="leaving_pool"
	check(guest_total>3.0 and visible_guest_metres>1. and guest_step_count>60 and guest_max_step<.85,"正式服汤客在原生画面中连续步行，没有跨步跳位")
	check(visible_straight_gaps>20 and longest_visible_gap_ms<250.,"镜头里沿同一方向行走的普通居民没有停住四分之一秒")
	await key(KEY_E)
	deadline=Time.get_ticks_msec()+6000
	while not game.spa.local_use.is_empty() and Time.get_ticks_msec()<deadline:await process_frame
	if not check(game.spa.local_use.is_empty(),"再次按 E 放开公网席位"):return
	check(BathCheck.horizontal(seated_at,game.bunny.global_position)<.38 and wet(),"公网起身仍站在同一个池内，保持头巾直到上岸")
	if not check(await walk_to(pose.origin,180),"起身后沿池内通道走向正面的台阶"):return
	if not check(await walk_to(door+pose.basis.z*.6,280),"角色可以从池沿跑回干地"):return
	for i in 15:await physics_frame
	var clad:bool=game.bunny.find_children("Wardrobe_*","Node3D",true,false).any(func(n):return n.is_visible_in_tree())
	check(not game.bunny.head.has_node("SpaTowel") and clad and session.state().equipment==original,"走到岸上取下头巾并穿回入水前同一套衣饰")
	await shot("public-dry")
	trace_prediction()
	frame_data["total_hard_through_dry_land"]=game.online_view.prediction.hard_corrections
	frame_data["hard_events_by_phase"]=correction_events
	physics_frame.disconnect(trace_prediction)
	check(arrivals>20 and not guest_phases.is_empty(),"网上持续收到移动广播和真实汤客活动")

func track_walking_guests() -> void:
	var current:Dictionary={}
	var now:=Time.get_ticks_usec()
	if previous_draw_usec>0:
		var interval_ms:=(now-previous_draw_usec)/1000.
		steady_frame_times.append(interval_ms)
		if steady_trace:
			steady_trace.frame(previous_draw_usec,now,steady_frame_times.size())
		if interval_ms>50:
			var event:={"unix_seconds":Time.get_unix_time_from_system(),"physics_frame":Engine.get_physics_frames(),"ms":interval_ms,"window_focused":DisplayServer.window_is_focused(),"guests_in_scene":game.spa.guests.size(),"since_last_motion_ms":Time.get_ticks_msec()-previous_wire_ms,"rtt_ms":session.remote.round_trip_ms}
			if steady_trace:
				var rid:=root.get_viewport_rid()
				event["measured_viewport_cpu_ms"]=RenderingServer.viewport_get_measured_render_time_cpu(rid)
				event["measured_viewport_gpu_ms"]=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			long_render_frames.append(event)
	previous_draw_usec=now
	for id:String in game.spa.guests:
		var state:Dictionary=game.spa.guests[id]
		var phase:String=state.row.phase
		var actor:CharacterBody3D=state.actor
		if on_duty.has(id) or residents.get(id,0)!=actor.get_instance_id() or id!=state.row.get("resident_id",""):
			invalid_residents[id]=true
			continue
		observed_residents[id]=true
		if phase=="use" and Catalog.ITEMS.get(state.row.kind,{}).get("group","")=="pool":
			var frames:int=resident_pose_frames.get(id,0)+1
			resident_pose_frames[id]=frames
			if frames>=20 and not seated_residents.has(id) and actor.action=="spa_bathe" and actor.seated and actor.head.has_node("SpaTowel") and game.spa.models.has(state.row.id):
				var line:=BathCheck.waterline(actor,game.spa.models[state.row.id])
				if BathCheck.neck_deep(line):seated_residents[id]=true
		else:resident_pose_frames.erase(id)
		if phase not in ["approach","walk","exit","return"]:continue
		var position:Vector3=state.actor.get_global_transform_interpolated().origin
		var visible:bool=game.camera.is_position_in_frustum(position+Vector3.UP*.8)
		var sample:={"phase":phase,"position":position,"visible":visible,"moved_at":0,"direction":Vector3.ZERO}
		current[id]=sample
		if not guest_previous.has(id) or guest_previous[id].phase!=phase:continue
		var prior:Dictionary=guest_previous[id]
		var previous:Vector3=prior.position
		var distance:=position.distance_to(previous)
		sample.moved_at=prior.moved_at
		sample.direction=prior.direction
		# A deliberate halt to give a player room is a new movement interval.
		# Keep sampling a missing update when the last authoritative state is walking.
		if not actor.walking:
			sample.moved_at=0
			sample.direction=Vector3.ZERO
		if distance<=.001:continue
		var direction:=(position-previous)/distance
		if actor.walking and visible and prior.visible and prior.moved_at and direction.dot(prior.direction)>.85:
			var gap:float=(now-int(prior.moved_at))/1000.
			visible_straight_gaps+=1
			if gap>longest_visible_gap_ms:
				longest_visible_gap_ms=gap
				longest_gap_guest=id
		if actor.walking:
			sample.moved_at=now
			sample.direction=direction
		guest_step_count+=1
		guest_total+=distance
		guest_distances[id]=true
		guest_max_step=maxf(guest_max_step,distance)
		if visible:visible_guest_metres+=distance
	guest_previous=current

func check_duty_stations() -> void:
	var changed:=PackedStringArray()
	var counters:={}
	for id:String in on_duty:
		var entry:Dictionary=game.targets[id]
		var actor:CharacterBody3D=entry.node
		if not is_instance_valid(actor) or actor.get_instance_id()!=residents[id] or actor.has_meta("spa_visit") or wire_residents.has(id):
			changed.append(id)
			continue
		if entry.kind=="shop":
			var anchor:Node3D=game.scenery.get_node("Shop_"+str(entry.shop)+"/MerchantAnchor")
			counters[id]=BathCheck.horizontal(actor.global_position,anchor.global_position)
			if counters[id]>.35:changed.append(id)
	duty_report={"roles":on_duty,"shop_distances_m":counters,"guest_ids_received":wire_residents.keys(),"displaced":changed}
	check(on_duty.size()==4 and counters.size()==3 and changed.is_empty(),"正式服开园期间三位店主都在原柜台，猫咪老师保留导师职责，所有汤客广播只含普通街坊")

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
	# A returning test character may already be inside the gate from the last visit.
	var along_z:= -1. if start.z>Sites.entrance(TOWN).z+.75 else 1.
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
		batch.append({"seq":friend_sequence,"direction":[0.,0.,along_z if i<132 else 0.],"jump":false,"running":false})
		if batch.size()==3:
			friend.remote.send({"type":"motion","generation":friend_generation,"inputs":batch})
			batch=[]
		await physics_frame
	RenderingServer.frame_post_draw.disconnect(record)
	var forward:=0.;var back:=0.
	for i in range(1,frames.size()):
		var signed_step:float=(frames[i].z-frames[i-1].z)*along_z
		forward=maxf(forward,signed_step)
		back=maxf(back,-signed_step)
	var gaps:Array[float]=[]
	for i in range(1,friend_packets.size()):gaps.append((friend_packets[i]-friend_packets[i-1])/1000.)
	gaps.sort()
	var moved:float=(peer.position.z-start.z)*along_z
	walk_data={"metres":moved,"direction_z":along_z,"start_z":start.z,"end_z":peer.position.z,"rendered_frames":frames.size(),"in_camera_view":visible_frames.count(1),"wire_intervals":gaps.size(),"wire_p95_ms":gaps[ceili(gaps.size()*.95)-1] if not gaps.is_empty() else 0.,"wire_max_ms":gaps[-1] if not gaps.is_empty() else 0.,"max_forward_frame_m":forward,"max_reverse_frame_m":back}
	check(moved>2. and frames.size()>=35 and visible_frames.count(1)>frames.size()*.5 and back<.18 and forward<.85,"公网中同行者实际穿过门廊，旁观画面连续前进")
	await shot("public-peer-arrived")
