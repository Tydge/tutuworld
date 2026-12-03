extends "res://scripts/city/city_world.gd"
const InteriorView=preload("res://scripts/city/interior_view.gd")
const L=preload("res://scripts/aegean/layout.gd")
const Neighbours=preload("res://scripts/aegean/residents.gd")
const Interiors=preload("res://scripts/aegean/interiors.gd")
const MERCHANTS={"clothes":"阿里娅","bread":"阿诺","fish":"波尔","oil":"西蒙","honey":"莱妮","tea":"米拉"}
var station_visits: Dictionary={}
var lookout_framing:=0.
var camera_room: Node3D
var gallery_view:=false
var gallery_camera_hides_model:=false
var skip_gallery_assist:=false
func can_walk(p: Vector3) -> bool:
	return not construction_at(p) and (spa_deck(p) or L.can_walk(p))
func navigation_bounds() -> Rect2i:return L.NAVIGATION
func respawn_position() -> Vector3:
	var p:=L.arrival();return Vector3(p[0],p[1],p[2])
func player_spawn_position(p: Array) -> Vector3:
	var point:=Vector3(p[0],p[1],p[2])
	if not can_walk(point):return respawn_position()
	if Vector2(point.x,point.z).distance_to(L.dock())<3.:return Vector3(point.x,maxf(1.22,point.y),point.z)
	return Vector3(point.x,maxf(point.y,L.foot(point.x,point.z)+.11),point.z)
func prepare_scenery() -> void:
	var water: ShaderMaterial = scenery.get_node("Island").get_meta("sea_material")
	water.set_shader_parameter("ripples",preload("res://assets/terrain/water_ripple_normals_v1.png"))
	register_city(true)
	yaw=.24;pitch=.105
func setup_targets() -> void:
	var gallery:Vector3=L.RIDGE_WALK[-2]
	targets["aegean_gallery"]={"kind":"landmark","position":gallery,"radius":5.3,"label":"倚着长廊看山城","day_text":"顺着白墙向下，盐商阶街与三座蓝穹依次落进海面，旧港的桅杆露在拱廊另一头。","night_text":"近处的一排是织帆巷的暖窗，钟楼下方那串淡金色灯火通向渡口。"}
	var lookout:=L.point(Vector2(41,-51))
	targets["aegean_overlook"]={"kind":"landmark","position":lookout,"radius":3.,"label":"倚栏远眺火山口","day_text":"三座蓝穹顺着坡地排开。西北是旧航道，海岬尽头那一抹白，是出海帆船的船尾。","night_text":"上崖人家依次点灯。顺着最暖的那条光带走，就能回到码头。"}
func register_city(client: bool) -> void:
	for room in scenery.get_children():
		if not room.has_meta("house_id"):continue
		var use:String=room.get_meta("use");var prefix:="aegean:"+str(room.get_meta("house_id"))+":"
		interiors.append(room);room.city=self if client else null;room.set_process(client)
		var station:Node3D=room.get_node("Furnishing/Work")
		var notes:Array=Interiors.USES[use]
		targets[prefix+"display"]={"kind":"landmark","position":station.global_position,"node":station,"radius":2.1,"label":notes[0],"day_text":notes[1],"night_text":notes[2],"use":use,"room":room}
		var seat:Node3D=room.get_node("Furnishing/Seat");preload("res://scripts/city/seating.gd").ensure(seat)
		targets[prefix+"seat"]={"kind":"bench","position":seat.get_node("ExitAnchor").global_position,"node":seat,"radius":1.8,"label":"坐下来歇脚"}
		var bed:=room.get_node_or_null("Furnishing/Bed")
		if bed:
			targets[prefix+"bed"]={"kind":"bed","position":bed.get_node("ActionAnchor").global_position,"node":bed,"radius":1.8}
func spawn_npcs() -> void:
	for i in Neighbours.PEOPLE.size():
		if staging_residents:await get_tree().process_frame
		var profile:Array=Neighbours.PEOPLE[i]
		var walk:PackedVector3Array=scenery.get_meta("resident_walks")[i]
		var id:="CalderaCitizen%d"%i
		var actor:=spawn_npc(id,profile[0],walk[0]+Vector3.UP*.11,Neighbours.outfit(i),["bunny","cat_teacher","panda"][i%3])
		var driver:=Driver.new();driver.name="NeighbourWalk";driver.city=self;driver.bunny=actor;driver.speed=1.10+(i%5)*.10
		driver.route.assign(walk);actor.add_child(driver)
		targets[id]={"kind":"npc","resident_role":"neighbor","name":profile[0],"profile":i,"position":actor.position,"node":actor,"radius":2.7}
	var shops:=L.shops()
	for id:String in shops:
		if staging_residents:await get_tree().process_frame
		var key:="CalderaSeller_"+id;var room:Node3D=scenery.get_node("Shop_"+id);var pos:Vector2=shops[id]
		var actor:=spawn_npc(key,MERCHANTS[id],Vector3(pos.x,room.position.y+.2,pos.y),Neighbours.outfit(shops.keys().find(id)+4))
		targets[key]={"kind":"shop","name":MERCHANTS[id],"shop":id,"position":actor.position,"node":actor,"radius":3.}
	var traffic:=preload("res://scripts/city/pedestrian_traffic.gd").new()
	traffic.name="StreetLife"
	traffic.city=self
	traffic.open_passage=L.in_door_approach
	add_child(traffic)
func choose_line(id: String,listener: Dictionary,memory: Dictionary) -> String:
	if id.begins_with("CalderaSeller_"):
		return Neighbours.GREETINGS.get(id.trim_prefix("CalderaSeller_"),"请进来坐坐。")
	if not id.begins_with("CalderaCitizen"):return super.choose_line(id,listener,memory)
	var i:=int(id.trim_prefix("CalderaCitizen"));var p:Array=Neighbours.PEOPLE[i]
	var line:String=p[3] if memory.get(id,"")==p[2] else p[2]
	memory[id]=line
	return line
func _unhandled_input(event:InputEvent) -> void:
	if gallery_view and (event.is_action_pressed("pause") or event.is_action_pressed("interact")):
		gallery_view=false;skip_gallery_assist=true
		get_viewport().set_input_as_handled()
		return
	super._unhandled_input(event)

func interact() -> void:
	if current_target=="aegean_gallery" and not paused:
		gallery_view=true
		yaw=1.00;pitch=.24
		hud.notify("拖动可环顾海城，按 E 或 Esc 离开眺望。")
		return
	var target:Dictionary=targets.get(current_target,{})
	if target.has("use") and target.room.contains_position(bunny.position) and not paused and not nap_active and not sleep_active and talking_npc.is_empty():
		var visits:int=station_visits.get(current_target,0);station_visits[current_target]=visits+1
		var use:String=target.use
		if use in ["music","bells","pot"]:play_tone([329.63,392.,493.88,440.][visits%4],.58 if use=="bells" else .28,.16)
		var display:Node3D=target.node.get_node("Display")
		if use in ["stars","oil","sculpt"]:display.rotation.y+=PI/8.
		elif use in ["weave","music","bells"] and not display.has_meta("in_motion"):
			display.set_meta("in_motion",true)
			var tween:=create_tween();tween.tween_property(display,"rotation:z",.065,.16);tween.tween_property(display,"rotation:z",0.,.32);tween.tween_callback(func():display.remove_meta("in_motion"))
		var hour:=fposmod(float(session.state().time),3600.)/150.
		hud.notify(target.day_text if hour>=6 and hour<18 else target.night_text);return
	super.interact()
func fog_density_for(_day:float) -> float:return .00046
func update_ambient_lighting() -> void:
	var inside:=interior_weight()
	atmosphere.ambient_light_energy=lerpf(lerpf(.35,.74,ambient_day),lerpf(.36,.64,ambient_day),inside)
	atmosphere.ambient_light_color=Color("8a9bc5").lerp(Color("cbdbee"),ambient_day).lerp(Color("d7c29d"),inside*.32)
func update_lighting(override_time: float=-1) -> void:
	super.update_lighting(override_time)
	var t:float=override_time if override_time>=0 else fposmod(float(session.state().time)/3600.,1.)
	var angle:float=(t-.25)*TAU
	var elevation:=sin(angle);var directional:=Vector3(cos(angle),elevation*.85,.44*maxf(0.,elevation)+.045).normalized()
	var evening:=smoothstep(-.12,.02,elevation)*(1.-smoothstep(.13,.63,elevation))
	var bluehour:=1.-smoothstep(.02,.29,absf(elevation+.14))
	var night:=1.-smoothstep(-.32,-.05,elevation)
	var sky:ShaderMaterial=atmosphere.sky.sky_material;var sea:ShaderMaterial=scenery.get_node("Island").get_meta("sea_material")
	sky.set_shader_parameter("solar_direction",directional);sky.set_shader_parameter("evening",evening)
	sky.set_shader_parameter("horizon_color",Color("a8d5e7").lerp(Color("fbb07e"),evening).lerp(Color("bd9cae"),bluehour).lerp(Color("363e6b"),night))
	sky.set_shader_parameter("zenith_color",Color("338fcb").lerp(Color("6b95c3"),evening).lerp(Color("53588f"),bluehour).lerp(Color("142949"),night))
	sea.set_shader_parameter("solar_direction",directional);sea.set_shader_parameter("evening",evening)
	sea.set_shader_parameter("sea_color",Color("126386").lerp(Color("535e78"),evening).lerp(Color("304966"),bluehour).lerp(Color("152942"),night))
	sea.set_shader_parameter("horizon_color",Color("66b3d3").lerp(Color("c39b99"),evening).lerp(Color("626486"),bluehour).lerp(Color("293b58"),night))
	sun.look_at_from_position(directional*150.,Vector3.ZERO)
	sun.light_color=Color("fff1dc").lerp(Color("ffac68"),evening).lerp(Color("a3b8e9"),night)
	sun.light_energy=lerpf(.13,1.12,smoothstep(-.05,.24,elevation))
	atmosphere.fog_light_color=Color("9dbfd2").lerp(Color("deb795"),evening).lerp(Color("7180a5"),bluehour).lerp(Color("435373"),night)
	var warm:=1.-smoothstep(-.06,.23,elevation);var light:ShaderMaterial=scenery.get_meta("lantern_material");light.set_shader_parameter("lit",warm)
	var glass:=scenery.get_meta("lit_glass",null) as ShaderMaterial
	if glass:glass.set_shader_parameter("lit",warm)
	var way:=scenery.get_node_or_null("SacredWay")
	if way:way.warmth(warm)

func refresh_npc_visibility(actor:Node3D) -> void:
	super.refresh_npc_visibility(actor)
	if not actor.visible or not is_instance_valid(camera):return
	var eye:=camera.global_position
	var body_line:=actor.global_position
	body_line.y+=clampf(eye.y-body_line.y,.35,2.15)
	if eye.distance_squared_to(body_line)<1.25*1.25:actor.visible=false

func update_camera(delta:float) -> void:
	var feet:=bunny.get_global_transform_interpolated().origin
	if is_instance_valid(camera_room):
		var stayed:bool=camera_room.camera_contains(feet,true) if camera_room.has_method("camera_contains") else camera_room.contains_position(feet)
		if not stayed:camera_room=null
	if not is_instance_valid(camera_room):
		for room in interiors:
			if is_instance_valid(room) and room.contains_position(feet):
				camera_room=room
				break
	super.update_camera(delta)
	var p:=Vector2(bunny.position.x,bunny.position.z)
	var in_quarter:=Rect2(-65,-18,72,57).has_point(p)
	var framing:float=1.-smoothstep(3.,12.,L.avenue(p).x) if in_quarter and camera_room==null else 0.
	var at_port:=1.-smoothstep(2.8,9.,p.distance_to(L.dock())) if camera_room==null else 0.
	framing=maxf(framing,at_port)
	lookout_framing=lerpf(lookout_framing,framing,1.-exp(-delta*6.))
	camera.fov=lerpf(48.,57.,lookout_framing)
	if lookout_framing>.005:
		var right:=Vector3(cos(yaw),0.,-sin(yaw));var forward:=Vector3(-sin(yaw),0.,-cos(yaw))
		camera.look_at(camera_focus+(right*1.24+forward*1.55+Vector3.UP*(.36+at_port*.68))*lookout_framing)

	var deck_distance:=p.distance_to(Vector2(L.RIDGE_WALK[-2].x,L.RIDGE_WALK[-2].z))
	if deck_distance>7.2:
		gallery_view=false;skip_gallery_assist=false
	var orbit_back:=camera.position-(bunny.position+Vector3.UP*1.35)
	var looking_seaward:=cos(yaw-1.)>.78
	var meets_wall:=orbit_back.length()<distance_*.64 or orbit_back.y>orbit_back.length()*.72
	var assist:=camera_room==null and deck_distance<6.3 and looking_seaward and meets_wall and not skip_gallery_assist
	var use_eye:=camera_room==null and (gallery_view or assist)
	if use_eye:
		var horizon:=Vector3(-sin(yaw),-tan(.11+pitch*.38),-cos(yaw)).normalized()
		camera.position=bunny.get_global_transform_interpolated().origin+Vector3.UP*2.27+horizon*.17
		camera.look_at(camera.position+horizon*22.)
		camera.fov=64.
	if use_eye!=gallery_camera_hides_model:
		bunny.visual.visible=not use_eye;gallery_camera_hides_model=use_eye

func camera_follow_position(pivot:Vector3,desired:Vector3,delta:float) -> Vector3:
	var blend:=1.-exp(-delta*8.)
	if is_instance_valid(camera_room):
		var ignored:Array[RID]=[]
		if InteriorView.mode(self)!=InteriorView.FULL and camera_room.has_method("camera_cutaway_bodies"):
			ignored=camera_room.camera_cutaway_bodies()
		var target:=camera_safe_position(pivot,desired,ignored)
		return camera_safe_position(pivot,camera.position.lerp(target,blend),ignored)
	# Pick the street sightline from the requested orbit. Testing a partly eased
	# camera against the threshold would repeatedly re-trigger the detour.
	var outdoor:=street_camera_target(pivot,desired)
	return camera_safe_position(pivot,camera.position.lerp(outdoor,blend))

func street_camera_target(pivot:Vector3,desired:Vector3) -> Vector3:
	var standard:=camera_safe_position(pivot,desired)
	if standard.distance_squared_to(pivot)>=minf(distance_*.70,4.6)**2 or distance_<3.:return standard
	var dir:=Vector3(sin(yaw),0.,cos(yaw))
	# In narrow switchbacks the desired camera can meet a wall immediately behind the ears.
	# Keep the camera outside collision while finding a view across (or above) the lane.
	var radius:=clampf(distance_,4.,7.6)
	var best:=standard;var best_score:=-INF
	for angle:float in [0.,-.52,.52,-1.04,1.04,-1.62,1.62,PI]:
		var lateral:=dir.rotated(Vector3.UP,angle)
		for tilt:float in [.38,.91]:
			var eye:=pivot+(lateral*cos(tilt)+Vector3.UP*sin(tilt))*radius
			var safe:=camera_safe_position(pivot,eye)
			var clearance:=safe.distance_to(pivot)
			var score:=minf(clearance,4.8)-absf(angle)*.40-tilt*.22
			if is_instance_valid(camera):score-=minf(camera.global_position.distance_to(safe),8.)*.05
			if score>best_score:best_score=score;best=safe
			if clearance>4.8 and absf(angle)<.02:return best
	if best.distance_squared_to(pivot)>standard.distance_squared_to(pivot):return best
	return standard
