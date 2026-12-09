extends Node
const WorldChat = preload("res://scripts/ui/world_chat.gd")
const UI=preload("res://scripts/ui/ui_kit.gd")
const Animals=preload("res://scripts/characters/animal_factory.gd")
const Outfit=preload("res://scripts/city/outfit.gd")
const Props=preload("res://scripts/city/work_props.gd")
var city: Node3D
var session: Node
var replicas: Dictionary={}
var motion: Dictionary={}
var bubbles: Dictionary={}
var input_timer:=0.0
var prediction=preload("res://scripts/services/movement_prediction.gd").new()
var buffers: Dictionary={}
var distant_motion: Dictionary={}
var presentation_time:=-INF
const Buffer=preload("res://scripts/services/motion_buffer.gd")
var chat: WorldChat
var chat_input: LineEdit
var chat_card: PanelContainer
var connection_card: PanelContainer
var changing_scene:=false
var metrics_timer:=0.0
var construction_notice_at:=0
func _ready() -> void:
	process_physics_priority=-10
	session=city.session
	city.bunny.network_client_prediction=true
	city.bunny.movement_predicted.connect(record_input)
	for npc in city.npcs:
		npc.network_replica=true;npc.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
		for child in npc.get_children():
			if child.get_script() in [load("res://scripts/city/npc_driver.gd"),load("res://scripts/valley/panda_routine.gd"),load("res://scripts/valley/visitor_routine.gd")]:child.set_physics_process(false)
		npc.set_physics_process(true)
	session.online_message.connect(receive)
	session.changed.connect(apply_shared_state)
	session.online_connection_changed.connect(connection_changed)
	session.online_update_required.connect(version_changed)
	chat = WorldChat.new()
	city.hud.root_ui.add_child(chat)
	city.hud.root_ui.move_child(chat,city.hud.overlay.get_index())
	chat.setup(session)
	chat_card = chat.composer
	chat_input = chat.input
	chat_input.text_submitted.connect(send_chat)
	connection_card=UI.panel(UI.CREAM,24,22);connection_card.anchor_left=.5;connection_card.anchor_right=.5;connection_card.anchor_top=.5;connection_card.anchor_bottom=.5
	connection_card.position=Vector2(-235,-45);connection_card.custom_minimum_size=Vector2(470,90);connection_card.add_child(UI.label("海风有点远，正在重新联系小岛…",19));city.hud.root_ui.add_child(connection_card);connection_card.hide()
	apply_shared_state()
func _input(event: InputEvent) -> void:
	if changing_scene:return
	if event is InputEventKey and event.pressed and not event.echo:
		if chat_card.visible and event.keycode==KEY_TAB and not chat_input.has_ime_text():
			chat_input.grab_focus();get_viewport().set_input_as_handled();return
		if chat_card.visible and event.keycode==KEY_ENTER and not chat_input.has_ime_text():chat_input.grab_focus()
		if event.keycode==KEY_ESCAPE and chat_card.visible:
			if chat_input.has_ime_text():return
			close_chat();get_viewport().set_input_as_handled();return
		if event.keycode==KEY_ENTER and not chat_card.visible and not city.hud.photo_mode and not city.hud.overlay.visible and not city.preparing and not (is_instance_valid(city.build_mode) and city.build_mode.active):
			open_chat();get_viewport().set_input_as_handled()
func open_chat() -> void:
	preload("res://scripts/services/gameplay_input.gd").release_controls()
	chat_card.show();chat_input.grab_focus();city.paused=true
func send_chat(value: String) -> void:
	if chat_input.has_ime_text():return
	var text:=value.strip_edges()
	close_chat()
	if text!="":session.dispatch("chat",{"text":text})
func close_chat() -> void:
	chat_input.text="";chat_input.release_focus();chat_card.hide();city.paused=city.hud.overlay.visible
	preload("res://scripts/services/gameplay_input.gd").release_controls()
func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:preload("res://scripts/services/gameplay_input.gd").release_controls()
func connection_changed(connected: bool) -> void:
	connection_card.visible=not connected
	city.bunny.can_move=connected and not (is_instance_valid(city.build_mode) and city.build_mode.active);city.paused=not connected or city.hud.overlay.visible or chat_card.visible or (is_instance_valid(city.build_mode) and city.build_mode.active)
	if not connected:
		city.bunny.stop_emote()
		city.bunny.network_emote_revision = -1
		for npc in city.npcs:
			npc.stop_emote()
			npc.network_emote_revision = -1
			if npc.has_meta("shown_request"):npc.remove_meta("shown_request")
		buffers.clear()
		motion.clear()
		distant_motion.clear()
		presentation_time=-INF
	if connected:
		prediction=preload("res://scripts/services/movement_prediction.gd").new()
		if city.tools.verb in ["eat","snack","tea"]:
			city.tools.hide_tool()
			city.culinary.clear_meal()
			city.dining_chair=null
			city.bunny.meal_item=""
			city.bunny.meal_origin=Vector3.INF
			city.bunny.meal_elapsed=-1.
		var p: Array=session.state().player_position
		city.bunny.stand_up(Vector3(float(p[0]),float(p[1]),float(p[2])));city.sleep_active=false;city.nap_active=false;city.dining_active=false
func version_changed(_version: String) -> void:
	if changing_scene:return
	changing_scene=true
	await session.leave_online()
	get_tree().change_scene_to_file("res://scenes/title.tscn")
func receive(data: Dictionary) -> void:
	if data.get("type","")=="snapshot":
		if data.get("movement") is Dictionary:
			var row: Dictionary=data.movement;motion[str(row.id)]=row;prediction.receive(row)
	elif data.get("type","")=="motion":
		distant_motion.clear()
		var seen: Dictionary={}
		for row in data.get("actors",[]):
			var id: String=row.id;motion[id]=row;seen[id]=true
			if id==session.active_character_id:prediction.receive(row)
			else:
				if not buffers.has(id):buffers[id]=Buffer.new()
				buffers[id].push(row,int(data.get("tick",0)),float(Time.get_ticks_msec())/1000)
			if row.get("npc",false):continue
			if id==session.active_character_id:continue
			if not replicas.has(id):make_replica(row)
		for id in replicas.keys():
			if not seen.has(id):replicas[id].actor.queue_free();replicas[id].props.queue_free();clear_replica_meal(replicas[id]);replicas.erase(id);motion.erase(id);buffers.erase(id)
	elif data.get("type","")=="chat" and data.get("map",city.map_id)==city.map_id:show_chat(data)
func make_replica(row: Dictionary) -> void:
	var actor=Animals.create(row.species);actor.network_replica=true;actor.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF;actor.world=city;actor.name="Online_"+str(row.id);city.add_child(actor)
	actor.position=from_array(row.position);Outfit.apply(actor,row.equipment,row.get("clothing_designs",{}))
	var props:=Props.new();props.bunny=actor;city.add_child(props)
	var label:=preload("res://scripts/geometry.gd").text3d(actor,row.name,Vector3(0,actor.rig_profile.name_height,0),22,UI.CREAM)
	label.auto_translate_mode=Node.AUTO_TRANSLATE_MODE_DISABLED
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED;label.outline_size=6;label.outline_modulate=UI.INK
	replicas[row.id]={"actor":actor,"props":props,"equipment":row.equipment.duplicate(),"clothing_designs":row.get("clothing_designs",{}),"action":""}
func record_input(direction: Vector3,jump: bool,running: bool) -> void:
	if is_instance_valid(city.build_mode) and city.build_mode.active:return
	if direction.length_squared()>.01 and Time.get_ticks_msec()-construction_notice_at>3000:
		var point: Vector3=city.bunny.position+direction*.95
		if preload("res://scripts/building/construction_sites.gd").at(session.state().get("building_sites",{}),point,1.,city.map_id)!="":
			construction_notice_at=Time.get_ticks_msec();city.hud.notify(preload("res://scripts/building/construction_sites.gd").MESSAGE)
	if preload("res://scripts/building/construction_sites.gd").at(city.get_meta("pending_construction_sites",{}),city.bunny.position+direction*.95,.55,city.map_id)!="":direction=Vector3.ZERO;jump=false
	if session.online_joined and not city.preparing:prediction.record(city.bunny,direction,jump,running)
func _physics_process(_delta: float) -> void:
	if not city.preparing and is_instance_valid(city.bunny):prediction.reconcile(city.bunny)
func _process(delta: float) -> void:
	if not is_instance_valid(city.bunny):return
	metrics_timer+=delta
	if metrics_timer>=30:
		metrics_timer=0
		print("NET_CLIENT fps=",Engine.get_frames_per_second()," rtt_ms=",snappedf(session.remote.round_trip_ms,1)," unacked=",prediction.history.size()," corrections=",prediction.corrections," hard=",prediction.hard_corrections," max_error=",snappedf(prediction.max_error,.001))
	input_timer+=delta
	if input_timer>=.05 and session.online_joined:
		input_timer=0
		var packet: Dictionary=prediction.take_packet()
		if not packet.is_empty():session.remote.send(packet)
	if not city.preparing:
		var editing: bool = is_instance_valid(city.build_mode) and city.build_mode.active
		var now:=float(Time.get_ticks_usec())/1000000.
		# A late display frame catches up over several drawn frames so a neighbor
		# does not lurch across the path when display or packet delivery resumes.
		presentation_time=clampf(presentation_time+minf(delta*1.25,1./30.),now-.65,now) if is_finite(presentation_time) else now
		var view_limit:float=pow(city.npc_view_distance+8.,2.)
		var eye:Vector3=city.bunny.position
		for id in motion:
			var row: Dictionary=motion[id]
			if row.get("npc",false):
				if editing or not city.targets.has(id):continue
				var npc:CharacterBody3D=city.targets[id].node
				if npc.position.distance_squared_to(eye)>view_limit and from_array(row.position).distance_squared_to(eye)>view_limit:
					if not distant_motion.has(id):
						apply_actor(npc,row,delta)
						distant_motion[id]=true
					continue
			if buffers.has(id):row=buffers[id].sample(presentation_time)
			if id==session.active_character_id:apply_local(row,delta)
			elif row.get("npc",false):
				if city.targets.has(id):apply_actor(city.targets[id].node,row,delta)
			elif replicas.has(id):
				var replica: Dictionary=replicas[id];apply_actor(replica.actor,row,delta);apply_replica_meal(replica,row)
				var designs: Dictionary=row.get("clothing_designs",{})
				if replica.equipment!=row.equipment or replica.clothing_designs!=designs:
					replica.equipment=row.equipment.duplicate();replica.clothing_designs=designs;Outfit.apply(replica.actor,row.equipment,designs)
				var meal_changed: bool=str(row.get("action","")) in ["eat","snack","tea"] and is_instance_valid(replica.props.prop) and str(replica.props.prop.get_meta("item",""))!=str(row.get("job",{}).get("item",""))
				if replica.action!=str(row.get("action","")) or meal_changed:
					replica.action=str(row.get("action",""));replica.props.hide_tool()
					if replica.action!="":
						var job: Dictionary=row.get("job",{})
						replica.props.show_tool(replica.action,str(row.get("watering_can","")),str(job.get("item","")),float(job.get("duration",2.)))
						if replica.action=="water":replica.props.clock=float(job.get("elapsed",0.))
				var target: String=row.get("job",{}).get("target","")
				if city.targets.has(target) and replica.action=="water":replica.props.target_point=city.target_position(target)
				elif city.targets.has(target):replica.props.target_point=city.targets[target].effect_anchor.global_position if city.targets[target].has("effect_anchor") else city.target_position(target)+Vector3(0,.6,0)
	for id in bubbles.keys():
		var bubble: Dictionary=bubbles[id];bubble.remaining-=delta
		var actor=actor_for(id)
		if bubble.remaining<=0 or not is_instance_valid(actor):bubble.panel.queue_free();bubbles.erase(id);continue
		var p: Vector3=actor.global_position+Vector3(0,actor.rig_profile.dialogue_height+.35,0)
		bubble.panel.visible=not city.camera.is_position_behind(p) and actor.visible and actor.position.distance_to(city.bunny.position)<30
		bubble.panel.position=city.camera.unproject_position(p)-Vector2(bubble.panel.size.x*.5,bubble.panel.size.y)
func apply_local(row: Dictionary,delta: float) -> void:
	var actor=city.bunny;var pose: Dictionary=row.get("pose",{});var kind: String=pose.get("kind","")
	if kind=="sleep":
		if not city.sleep_active:city.enter_sleep(true)
		return
	if kind=="sit":
		if not city.nap_active and city.targets.has(pose.target):
			actor.sit_on_surface(preload("res://scripts/city/seating.gd").seat(city.targets[pose.target].node,int(pose.get("slot",0))));actor.play_action(str(row.get("action","nap")),INF);city.nap_active=true
		return
	if kind not in ["sleep","sit","waiting_exit"] and (city.sleep_active or city.nap_active):
		actor.stand_up(from_array(row.position));city.sleep_active=false;city.nap_active=false
	if kind=="eat":return
	if kind=="waiting_exit":city.nap_active=true;actor.seated=true;actor.play_action("nap",INF);return
	actor.sync_emote(row)

func apply_actor(actor: CharacterBody3D,row: Dictionary,delta: float) -> void:
	# Facility snapshots choose the seat, animation and props. Movement buffers deliberately
	# trail them, so a walking sample from before entry must not undo the current seat.
	var has_spa:=is_instance_valid(city.spa)
	var npc:bool=row.get("npc",false)
	var id:String=row.get("id","")
	if not npc and (row.get("pose",{}).get("kind","")=="spa" or (has_spa and city.spa.remote_uses.has(id))):return
	var guest_use:bool=npc and has_spa and city.spa.guests.get(id,{}).get("use","")!=""
	var target:=from_array(row.position)
	actor.position=target
	actor.velocity=from_array(row.get("velocity",[0,0,0]));actor.walking=row.get("walking",false);actor.network_grounded=row.get("grounded",true)
	if str(row.get("id",""))!=city.talking_npc or city.targets.get(city.talking_npc,{}).get("kind","")!="shop":actor.set_visual_heading(lerp_angle(actor.visual_heading(),float(row.get("yaw",0)),1-exp(-delta*18)))
	actor.animation_speed=float(row.get("animation_speed",-1.))
	actor.ice_inertia=bool(row.get("ice_inertia",false))
	if actor.walking and actor.network_grounded:
		var gait_speed: float=actor.animation_speed if actor.animation_speed>=0. else Vector2(actor.velocity.x,actor.velocity.z).length()
		var rate: float=8.6*minf(gait_speed/(actor.move_speed*actor.speed_multiplier),1.)+1.6*clampf((gait_speed/(actor.move_speed*actor.speed_multiplier)-1.)/.7,0.,1.)
		actor.step_phase+=delta*rate
	var sleeping: bool=row.get("sleeping",false) or row.get("pose",{}).get("kind","")=="sleep"
	if sleeping:
		var bed: Node3D=city.targets.get(row.get("pose",{}).get("target","home_bed"),{}).get("node")
		if not actor.sleeping and is_instance_valid(bed):actor.lie_in_bed(bed)
		if is_instance_valid(city.home) and row.get("pose",{}).get("target","home_bed")=="home_bed":city.home.bed_occupant=actor
	elif actor.sleeping:
		actor.stand_up(target)
		if is_instance_valid(city.home) and city.home.bed_occupant==actor:city.home.bed_occupant=null
	var seated: bool=row.get("pose",{}).get("kind","") in ["sit","eat","waiting_exit"]
	if not guest_use:
		actor.seated=seated or sleeping or (not has_spa and bool(row.get("spa_seated",false)))
	if row.get("id","")=="JadeEmperor":
		var court=preload("res://scripts/jade/imperial_court.gd")
		var throne: Node3D=city.targets[court.THRONE].node
		if seated:throne.set_meta("resident_occupant",court.EMPEROR)
		elif throne.has_meta("resident_occupant"):throne.remove_meta("resident_occupant")
		court.show_request(city,row.get("court_request",""),int(row.get("court_stage",0)),int(row.get("court_seq",0)))
	var action: String=row.get("action","") if has_spa else row.get("spa_action",row.get("action",""))
	var meal_job: Dictionary=row.get("job",{})
	if action=="eat":
		actor.meal_item=str(meal_job.get("item",""));actor.meal_elapsed=float(meal_job.get("elapsed",0.));actor.meal_duration=float(meal_job.get("duration",6.));actor.meal_origin=meal_origin(row.get("pose",{}))
	else:actor.meal_item="";actor.meal_elapsed=-1.;actor.meal_origin=Vector3.INF
	if not guest_use and actor.action!=action:
		if action!="":actor.play_action(action,INF)
		else:actor.action="";actor.action_time=0
	if action in ["snack","tea"] and meal_job.has("elapsed") and absf(actor.action_time-float(meal_job.elapsed))>.20:
		actor.action_time=float(meal_job.elapsed)
	actor.sync_emote(row)
	if row.get("npc",false):
		var presence: float=row.get("presence",1)
		actor.set_meta("presence",presence);actor.set_meta("interaction_available",presence>.999 and not sleeping)
		city.refresh_npc_visibility(actor)
		actor.collision_layer=2 if presence>.999 and not sleeping else 0
		if actor.get_meta("equipment",{})!=row.get("equipment",{}):actor.set_meta("equipment",row.equipment);Outfit.apply(actor,row.equipment)
		if not is_equal_approx(float(actor.get_meta("last_online_presence",-1)),presence):
			actor.set_meta("last_online_presence",presence)
			for part in actor.find_children("*","GeometryInstance3D",true,false):
				if not part is Label3D:part.transparency=1-presence
		var labels_visible: bool=presence>.999 and not sleeping
		if not actor.has_meta("online_labels_visible") or actor.get_meta("online_labels_visible")!=labels_visible:
			actor.set_meta("online_labels_visible",labels_visible)
			for label in actor.find_children("*","Label3D",true,false):label.visible=labels_visible
		city.targets[str(row.id)].position=actor.position
func actor_for(id: String):
	if id==session.active_character_id:return city.bunny
	return replicas.get(id,{}).get("actor")
func show_chat(data: Dictionary) -> void:
	if bubbles.has(data.id):bubbles[data.id].panel.queue_free();bubbles.erase(data.id)
	var panel:=UI.panel(UI.CREAM,18,13);panel.custom_minimum_size=Vector2(180,0);panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	panel.auto_translate_mode=Node.AUTO_TRANSLATE_MODE_DISABLED
	var col:=UI.column(4);panel.add_child(col);col.add_child(UI.label(str(data.name),12,UI.MUTED))
	var label:=UI.label(str(data.text),18);label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;label.custom_minimum_size=Vector2(280,0)
	label.add_theme_font_override("font",chat.font)
	panel.hide()
	col.add_child(label);city.hud.root_ui.add_child(panel)
	bubbles[data.id]={"panel":panel,"remaining":clampf(3+str(data.text).length()*.08,4,10)}
func apply_shared_state() -> void:
	for id in city.targets:
		var row: Dictionary=city.targets[id]
		if row.kind!="home_door" or not row.has("node"): continue
		var value=session.online_doors.get(city.map_id if id=="home_door" else city.map_id+":"+id)
		if value is Dictionary:
			row.node.door_open=value.get("open",false);row.node.door_target=float(value.get("target",0));row.node.door_tweening=absf(row.node.door_angle-row.node.door_target)>.001
func from_array(p: Array) -> Vector3:return Vector3(float(p[0]),float(p[1]),float(p[2]))

func meal_origin(pose: Dictionary) -> Vector3:
	if pose.has("meal_position"):return from_array(pose.meal_position)
	if pose.get("target","")=="dining":
		var anchor:=city.scenery.get_node_or_null("DiningTable/MealAnchor") as Node3D
		if anchor!=null:return anchor.global_position
	return Vector3.INF

func clear_replica_meal(replica: Dictionary) -> void:
	if is_instance_valid(replica.get("meal")):replica.meal.queue_free()
	replica.meal=null;replica.meal_item=""
func apply_replica_meal(replica: Dictionary,row: Dictionary) -> void:
	var job: Dictionary=row.get("job",{});var item: String=job.get("item","")
	var origin: Vector3=replica.actor.meal_origin
	if row.get("action","")!="eat" or not origin.is_finite() or item=="":clear_replica_meal(replica);return
	var food=preload("res://scripts/city/food_visual.gd")
	if replica.get("meal_item","")!=item or not is_instance_valid(replica.get("meal")):
		clear_replica_meal(replica);replica.meal=food.make(item);replica.meal_item=item;city.add_child(replica.meal)
	replica.meal.global_position=origin;food.animate(replica.meal,float(job.get("elapsed",0)),float(job.get("duration",6)))
