extends Node3D
signal grid_ready
const Heat=preload("res://scripts/kart/heat.gd")
const RaceHUD=preload("res://scripts/kart/race_hud.gd")
const View=preload("res://scripts/kart/kart_view.gd")
const Circuit = preload("res://scripts/kart/circuit_art.gd")
const PREDICTION_SECONDS:=3.
const SILENT_RECONNECT_SECONDS:=4.
var circuit:Circuit
var previous_msaa:=-1
var previous_light_atlas:=-1
var previous_sun_atlas:=-1
var sun_depth_16:=true
var podium: Node3D
var finish_transition:=0.
var looks:Dictionary={}
var owns_clock:=false
var resident_pool:Array=[]
const RaceCheckpoint=preload("res://scripts/kart/race_checkpoint.gd")
var checkpoint:=RaceCheckpoint.new()
var checkpoint_elapsed:=0.
var checkpoint_lap:=0
var model:=Heat.new()
var session:Node
var self_id: String
var views:Dictionary={}
var camera:=Camera3D.new()
var marks:=preload("res://scripts/kart/tyre_marks.gd").new()
var hud:=RaceHUD.new()
var online:=false
var heat_id:=""
var ready_count:=0
var menu_open:=false
var connection_issue:=""
var busy:=false
var camera_ready:=false
var camera_heading:=0.
var finish_watch_age:=-1.
var finish_watch_from:=Transform3D.IDENTITY
var previous_bits:=-1
var heartbeat:=0.
var sample_age:=0.
var dashboard_elapsed:=0.
var previous_phase:=""
var previous_count:=0
var previous_lap:=0
var previous_boost:=0.
var grid_built:=false
var initialized:=false
var pending_packet:Dictionary={}
var cue:=AudioStreamPlayer.new()
var tones:Dictionary={}
var effects:=preload("res://scripts/kart/race_audio.gd").new()

func _ready() -> void:
	physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	session=get_node("/root/Session")
	self_id=str(session.state().player_id)
	online=session.is_online()
	var ticket:Dictionary=session.get_meta("kart_ticket",{})
	if session.has_meta("kart_ticket"):session.remove_meta("kart_ticket")
	if online and ticket.is_empty():
		session.set_meta("kart_retry_driver",self_id)
		get_tree().change_scene_to_file.call_deferred(session.scene_path())
		return
	if online:
		if not session.online_joined:connection_issue="连接中断，正在重连续赛…"
		heat_id=ticket.heat_id
		model.unpack_state(ticket.snapshot)
		looks=ticket.get("looks",{})
		session.online_message.connect(receive)
		session.online_connection_changed.connect(connection_changed)
		session.online_update_required.connect(update_required)
	else:
		model=Heat.new(str(ticket.get("course","coast")))
		resident_pool=ticket.get("residents",[])
		if ticket.get("recovered",false):
			model.unpack_state(ticket.snapshot)
			checkpoint_lap=model.cars[self_id].lap
			previous_lap=checkpoint_lap
		else:
			model.add_driver(self_id,session.authority.actor_name(),session.state().species)
			model.start(resident_pool)
		checkpoint.path=RaceCheckpoint.filename(session)
		checkpoint.save(self,true)
		session.saving.connect(save_race_now)
	session.follow_background_music(self, model.track.id)
	session.active=true
	owns_clock=true
	circuit=Circuit.new()
	var cover:=get_node_or_null("/root/KartLoading")
	var viewport:=get_viewport()
	if cover and cover.source_msaa>=0:
		previous_msaa=cover.source_msaa
		cover.source_msaa=-1
	if DisplayServer.get_name()!="headless":
		# The headlamp and podium fill cast no shadows. Release the world's
		# positional atlas for the duration of the heat.
		previous_light_atlas=viewport.positional_shadow_atlas_size
		viewport.positional_shadow_atlas_size=0
		if session.settings.get("render_quality","balanced")=="balanced":
			# Direct character recovery can enter a race without a map transfer.
			if viewport.msaa_3d>Viewport.MSAA_2X:
				previous_msaa=viewport.msaa_3d
				viewport.msaa_3d=Viewport.MSAA_2X
			if model.track.id=="jade":
				var base_size:int=ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/size")
				if base_size>2048:
					previous_sun_atlas=base_size
					sun_depth_16=ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/16_bits")
					RenderingServer.directional_shadow_atlas_set_size(2048,sun_depth_16)
	if cover:
		cover.stage("正在铺设赛道",68.)
		await get_tree().process_frame
	# Render the grid behind the loading screen as each group arrives. Showing
	# the first camera after all meshes arrive makes the driver initialise every
	# material, shadow pipeline and racer in a single draw on a cold cache.
	camera.near=.25
	camera.far=340.
	camera.current=true
	add_child(camera)
	var driver:Dictionary=model.cars[self_id]
	var forward:=Vector3(cos(driver.course),0.,sin(driver.course))
	var grid_position:=model.track.xyz(driver.p,.06)
	camera.look_at_from_position(grid_position-forward*6.2+Vector3.UP*3.5,grid_position+forward*4.8+Vector3.UP*1.1)
	add_child(circuit)
	await circuit.build(model.track,cover!=null)
	circuit.lighting.sync(session.state().time)
	marks.track=model.track
	add_child(marks)
	add_child(hud)
	hud.setup(self)
	cue.bus="Environment"
	cue.volume_db=-17.
	add_child(cue)
	add_child(effects)
	for frequency in [440,740,920]:tones[frequency]=View.sound(frequency,.18 if frequency==440 else .30)
	if cover:
		var built:=0
		for id in model.cars.keys():
			cover.stage("正在准备赛车　%d / %d"%[built+1,model.cars.size()],76.+built*5.)
			await get_tree().process_frame
			create_view(id)
			built+=1
	if model.track.id=="icefield" and DisplayServer.get_name()!="headless":
		var reflections:=preload("res://scripts/kart/ice_reflections.gd").new()
		add_child(reflections)
		reflections.setup(self)
	update_views(0.)
	update_camera(0.)
	hud.refresh(0.)
	grid_built=true
	grid_ready.emit()
	if cover and cover.visible:await cover.uncovered
	initialized=true
	if not pending_packet.is_empty():
		receive(pending_packet)
		pending_packet={}
	if online and session.online_joined and connection_issue.is_empty():ready_online.call_deferred()
	elif ticket.get("recovered",false):hud.flash("已接回上次的比赛",2.)

func ready_online() -> void:
	var result:Dictionary=await session.request_online("kart_ready",{"heat_id":heat_id})
	if not result.ok:connection_issue=result.get("message","候场区已关闭。")

func start_online() -> void:
	if busy:return
	busy=true
	var result:Dictionary=await session.request_online("kart_start",{"heat_id":heat_id})
	busy=false
	if not result.ok:hud.flash(result.message)

func read_input() -> int:
	if menu_open or podium or connection_issue!="":return 0
	var bits:=0
	if Input.is_action_pressed("move_up"):bits|=Heat.GAS
	if Input.is_action_pressed("move_down"):bits|=Heat.BRAKE
	if Input.is_action_pressed("move_left"):bits|=Heat.LEFT
	if Input.is_action_pressed("move_right"):bits|=Heat.RIGHT
	if Input.is_action_pressed("sprint"):bits|=Heat.DRIFT
	if Input.is_action_pressed("jump") or Input.is_physical_key_pressed(KEY_CTRL):bits|=Heat.BOOST
	if Input.is_action_pressed("daydream"):bits|=Heat.RESET
	return bits

func _physics_process(dt:float) -> void:
	if not initialized or busy and not online:return
	var bits:=read_input()
	if online:
		if connection_issue!="":return
		heartbeat+=dt
		if bits!=previous_bits or heartbeat>=.22:
			session.remote.send({"type":"kart_input","heat_id":heat_id,"bits":bits})
			previous_bits=bits
			heartbeat=0.
		sample_age+=dt
		if sample_age>=SILENT_RECONNECT_SECONDS:
			# A socket can remain open while race snapshots stop arriving.
			session.remote.close()
			return
		if model.phase=="racing" and sample_age<=PREDICTION_SECONDS:
			model.clock+=dt
			for id in model.cars:
				var c:Dictionary=model.cars[id]
				if c.finished>=0 or c.out or c.get("away",false):continue
				if id==self_id:model.drive(c,bits,dt,false)
				elif sample_age<.20:
					c.p+=Vector2.from_angle(c.course)*float(c.speed)*dt
				else:
					# NPC steering is known. For another player, briefly keep the
					# last controls and then coast until authority catches up.
					var predicted:=0
					if c.bot:predicted=model.bot_input(c)
					elif sample_age<.65:predicted=int(c.prev)
					model.drive(c,predicted,dt,false)
		elif model.phase=="countdown":model.countdown=maxf(.01,model.countdown-dt)
	elif not menu_open:
		var was_racing:=model.phase=="racing"
		model.tick(dt,{self_id:bits})
		var result_due:=was_racing and model.phase=="results"
		checkpoint_elapsed+=dt
		if result_due or checkpoint_elapsed>=2. or model.cars[self_id].lap!=checkpoint_lap:
			checkpoint_elapsed=0.
			checkpoint_lap=model.cars[self_id].lap
			checkpoint.save(self,result_due)

func save_race_now() -> void:
	if initialized:checkpoint.save(self,true)

func receive(packet:Dictionary) -> void:
	if packet.get("heat_id","")!=heat_id:return
	if not initialized:
		if pending_packet.get("type","")!="kart_expired":pending_packet=packet
		return
	if packet.get("type")=="kart_expired":
		connection_issue="入场超时，本次候场位置已释放。可以返回发车员重新报名。"
		hud.cancel_leave()
		return
	if packet.get("type")!="kart_state":return
	var resync:=sample_age>.25
	if packet.has("looks"):
		var incoming:Dictionary=packet.looks
		for id in incoming:
			if id!=self_id and views.has(id) and looks.get(id,{})!=incoming[id]:
				preload("res://scripts/city/outfit.gd").apply(views[id].rider,incoming[id].equipment,incoming[id].designs)
		looks=incoming
	if packet.has("world_time") and is_finite(float(packet.world_time)):session.state().time=float(packet.world_time)
	model.unpack_state(packet.state)
	if resync and model.phase=="racing":
		for id in model.cars:
			if views.has(id):views[id].reconcile(model.cars[id])
		hud.flash("已同步比赛",.9)
	ready_count=packet.get("ready",0)
	sample_age=0.
	# Predict through the measured half-trip; rendered karts ease small server corrections.
	if model.phase=="racing" and model.cars.has(self_id):
		var c:Dictionary=model.cars[self_id]
		var lead:=clampf(float(session.remote.round_trip_ms)*.0005,0.,.10)
		while lead>.001 and c.finished<0 and not c.out:
			var step:=minf(lead,1./60.)
			model.drive(c,read_input(),step,false)
			lead-=step

func _process(dt:float) -> void:
	if not initialized:return
	circuit.lighting.sync(session.state().time)
	var c:Dictionary=model.cars[self_id]
	var can_award:=model.phase=="results"
	if not can_award and c.finished>=0.:
		var order_:=model.order()
		can_award=order_.size()>=3 and model.cars[order_[2]].finished>=0.
	if can_award and not podium:
		finish_transition+=dt
		hud.curtain.color.a=smoothstep(0.,.24,finish_transition)
		if finish_transition>=.24:enter_podium()
	if podium:
		if not session.settings.sound:effects.crowd.stop()
		podium.present(camera,dt,session.settings.reduce_motion)
		hud.curtain.color.a=1.-smoothstep(0.,.48,podium.age)
		update_dashboard(dt)
		return
	effects.driving(c,dt,session.settings.sound and not menu_open and not busy and connection_issue.is_empty() and model.phase=="racing" and c.finished<0. and not c.out)
	update_views(dt)
	update_camera(dt)
	for view in views.values():
		if view.visible:view.face_camera(camera.global_position)
	var count:=ceili(model.countdown)
	if model.phase=="countdown" and count!=previous_count:play_cue(440)
	if model.phase=="racing" and previous_phase=="countdown":play_cue(740)
	if c.lap>previous_lap:
		hud.flash("最后一圈" if c.lap==2 else "单圈  "+RaceHUD.stamp(c.last_lap))
		play_cue(920)
	if c.boost>previous_boost+.15:
		hud.flash("氮气加速" if c.boost_kind=="nitro" else "出弯小喷",.8)
		if session.settings.sound:effects.surge(c.boost_kind)
	previous_lap=c.lap
	previous_boost=c.boost
	previous_count=count
	update_dashboard(dt,previous_phase!=model.phase)
	previous_phase=model.phase

func update_dashboard(dt:float,immediate:bool=false) -> void:
	# Numeric instruments and the minimap need fewer redraws than steering and camera motion.
	dashboard_elapsed+=dt
	if immediate or dashboard_elapsed>=1./30.:
		hud.refresh(dashboard_elapsed)
		dashboard_elapsed=0.

func play_cue(hz:int) -> void:
	if not session.settings.sound:return
	cue.stream=tones[hz]
	cue.play()

func _exit_tree() -> void:
	if not checkpoint.path.is_empty():checkpoint.save(self,true)
	if owns_clock and is_instance_valid(session):session.active=false
	if previous_msaa>=0:get_viewport().msaa_3d=previous_msaa as Viewport.MSAA
	if previous_light_atlas>=0:get_viewport().positional_shadow_atlas_size=previous_light_atlas
	if previous_sun_atlas>=0:RenderingServer.directional_shadow_atlas_set_size(previous_sun_atlas,sun_depth_16)
	if not initialized:
		for unused in [camera,marks,hud,cue,effects]:
			if is_instance_valid(unused) and unused.get_parent()==null:unused.free()

func driver_look(id:String) -> Dictionary:
	if model.cars.has(id) and model.cars[id].bot:return {"equipment":model.cars[id].get("equipment",{}),"designs":{}}
	if id==self_id:return {"equipment":session.state().equipment,"designs":session.state().get("clothing_designs",{})}
	return looks.get(id,{"equipment":{},"designs":{}})

func enter_podium() -> void:
	podium=preload("res://scripts/kart/podium.gd").new()
	add_child(podium)
	podium.build(self)
	for view in views.values():
		view.hide()
		if view.engine:view.engine.stop()
	marks.hide()
	menu_open=false
	hud.cancel_leave()
	effects.awards(session.settings.sound)

func create_view(id:String) -> void:
	var c:Dictionary=model.cars[id]
	var view:=View.new()
	add_child(view)
	var look:=driver_look(id)
	view.track=model.track
	view.build(c,id==self_id,look.equipment,look.designs)
	views[id]=view

func update_views(dt:float) -> void:
	for id in views.keys():
		if not model.cars.has(id):
			views[id].queue_free()
			views.erase(id)
	for id in model.cars:
		var c:Dictionary=model.cars[id]
		if not views.has(id):create_view(id)
		var local:Dictionary=model.cars[self_id]
		var direction:=Vector2.from_angle(local.course)
		var offset:Vector2=c.p-local.p
		var behind_camera:bool=c.finished<0. and local.finished<0. and not local.out and offset.dot(direction)<-2.15 and absf(offset.dot(direction.orthogonal()))<3.4 and offset.length()<9.
		views[id].visible=id==self_id or (not c.out and not c.get("away",false) and not behind_camera and (c.finished<0 or local.finished>=0 or model.clock-c.finished<2.2))
		views[id].pose_amount=.5 if session.settings.reduce_motion else 1.
		views[id].present(c,0. if menu_open and not online else dt,false,model.clock)
		if views[id].engine:
			views[id].engine.stream_paused=(menu_open and not online) or connection_issue!="" or c.finished>=0. or c.out
		views[id].set_daylight(circuit.lighting.day)
		marks.trace(id,c)

func update_camera(dt:float) -> void:
	var c:Dictionary=model.cars[self_id]
	if c.finished>=0. or c.out:
		watch_finish(dt)
		return
	var pos:Vector3=views[self_id].position
	if not camera_ready:camera_heading=c.course
	camera_heading=lerp_angle(camera_heading,c.course,1.-exp(-dt*7.5))
	var forward:=Vector3(cos(camera_heading),0,sin(camera_heading))
	var speed_ratio:=clampf(c.speed/30.,0.,1.)
	var desired:=pos-forward*(6.2+speed_ratio*1.0)+Vector3.UP*(3.5+speed_ratio*.25)
	if not camera_ready or camera.position.distance_to(desired)>16.:
		camera.position=desired
		camera_ready=true
	else:camera.position=camera.position.lerp(desired,1.-exp(-dt*13.))
	camera.look_at(pos+forward*(4.8+speed_ratio*2.0)+Vector3.UP*1.1)
	var fov_goal:=68. if session.settings.reduce_motion else 68.+speed_ratio*7.+(2. if c.boost>0. else 0.)
	camera.fov=lerpf(camera.fov,fov_goal,1.-exp(-dt*5.))

func watch_finish(dt:float) -> void:
	if finish_watch_age<0.:
		finish_watch_from=camera.transform
		finish_watch_age=0.
	if session.settings.reduce_motion:return
	finish_watch_age+=dt
	var forward:Vector2=model.track.tangent_at(0.)
	var line:Vector2=model.track.at_distance(0.)
	var eye:=model.track.xyz(line+forward*10.5-forward.orthogonal()*5.8,3.65)
	var target:=model.track.xyz(line-forward*1.8,1.1)
	var shot:=Transform3D(Basis.IDENTITY,eye).looking_at(target)
	camera.transform=finish_watch_from.interpolate_with(shot,smoothstep(0.,2.7,finish_watch_age))

func _unhandled_input(event:InputEvent) -> void:
	if initialized and event.is_action_pressed("pause") and not busy:
		if hud.leave_confirm.visible:hud.cancel_leave()
		else:toggle_menu()
		get_viewport().set_input_as_handled()

func toggle_menu() -> void:
	if connection_issue!="" or podium or hud.leave_confirm.visible:return
	menu_open=not menu_open
	hud.refresh(0.)

func restart() -> void:
	if online:return
	effects.reset()
	if podium:
		podium.hide()
		podium.queue_free()
		podium=null
	finish_transition=0.
	finish_watch_age=-1.
	hud.curtain.color.a=0.
	marks.show()
	for view in views.values():view.queue_free()
	views.clear()
	marks.clear()
	model=Heat.new(model.track.id)
	model.add_driver(self_id,session.authority.actor_name(),session.state().species)
	model.start(resident_pool)
	checkpoint.save(self,true)
	hud.map.heat=model
	hud.flash_time=0.
	camera_ready=false
	menu_open=false
	previous_lap=0
	previous_count=0
	previous_boost=0.
	previous_phase=""
	update_views(0.)
	update_camera(0.)
	hud.refresh(0.)

func home_title() -> String:
	return preload("res://scripts/services/map_routes.gd").title("city" if model.track.id=="coast" else model.track.id)

func request_leave() -> void:
	if busy:return
	if not podium and model.phase!="lobby" and connection_issue=="":
		hud.ask_leave(model.cars[self_id].finished>=0.)
	else:leave_race()

func leave_race() -> void:
	if busy:return
	busy=true
	if online and connection_issue!="" and not session.online_joined:
		await session.leave_online()
		get_tree().change_scene_to_file("res://scenes/title.tscn")
		return
	if online:
		var result:Dictionary=await session.request_online("kart_leave",{"heat_id":heat_id})
		if not result.ok:
			busy=false
			if session.online_joined:hud.flash(result.get("message","请稍后再试。"))
			return
	if not online:
		checkpoint.clear()
		session.save_game()
	preload("res://scripts/kart/registration.gd").switch_map(self,session.scene_path(),"正在返回%s…"%home_title())

func connection_changed(connected:bool) -> void:
	if connected:
		var ticket:Dictionary=session.get_meta("kart_ticket",{})
		if ticket.get("heat_id","")==heat_id and ticket.has("snapshot"):
			session.remove_meta("kart_ticket")
			connection_issue=""
			previous_bits=-1
			sample_age=1.
			receive({"type":"kart_state","heat_id":heat_id,"state":ticket.snapshot,"looks":ticket.looks})
			if initialized:hud.refresh(0.)
			return
		if ticket.is_empty():session.set_meta("kart_retry_driver",self_id)
		get_tree().change_scene_to_file.call_deferred(session.character_entry_scene())
	else:
		# In-flight commands on this transport can no longer finish normally.
		busy=false
		connection_issue="连接中断，正在重连续赛…"
		if initialized:
			hud.cancel_leave()
			hud.refresh(0.)

func update_required(_version:String) -> void:
	connection_issue="服务版本已更新，请返回登录。"

