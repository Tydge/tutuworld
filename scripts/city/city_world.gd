extends Node3D
var harbor: Script
var civic_dial: ShaderMaterial
const G=preload("res://scripts/geometry.gd")
const DB=preload("res://scripts/services/game_data.gd")
const Animals=preload("res://scripts/characters/animal_factory.gd")
const DanceLessons := preload("res://scripts/jade/dance_lessons.gd")
const EmoteMotion=preload("res://scripts/characters/emote_motion.gd")
const Outfit=preload("res://scripts/city/outfit.gd")
const WanderNavigation=preload("res://scripts/city/wander_navigation.gd")
const Driver=preload("res://scripts/city/npc_driver.gd")
const CropVisual=preload("res://scripts/city/crop_visual.gd")
const HUD=preload("res://scripts/ui/city_hud.gd")
const People=preload("res://scripts/city/npc_profiles.gd")
const SkyPalette=preload("res://scripts/city/sky_palette.gd")
const AmbientLife=preload("res://scripts/city/ambient_life.gd")
const Culinary=preload("res://scripts/city/culinary.gd")
const Props=preload("res://scripts/city/work_props.gd")
const FurnitureAccess=preload("res://scripts/city/furniture_access.gd")
const ConversationAccess=preload("res://scripts/city/conversation_access.gd")
@export var map_id:="city"
@export var npc_view_distance:=65.
@export_flags_3d_physics var detail_camera_mask:=0
var preparing := false
var session: Node
var scenery: Node3D
var bunny: CharacterBody3D
var camera: Camera3D
var hud: CanvasLayer
var paused := false
var yaw := .20
var pitch := .35
var distance_ := 13.5
var camera_focus := Vector3.ZERO
var current_target := ""
var retry_kart_registration:=false
var quick_action: Dictionary={}
var default_atelier: Dictionary={}
var talking_npc := ""
var dialogue_text := ""
var previous_dialogues: Dictionary={}
var targets: Dictionary={}
var crops: Dictionary={}
var resources: Dictionary={}
var navigation: Node
var npcs: Array[CharacterBody3D]=[]
var dining_active:=false
var dining_target:="dining"
var dining_chair: Node3D
var culinary: Node3D
var tools: Node3D
var marker: MeshInstance3D
var clock := 0.0
var update_timer := 0.0
var nap_exit := Vector3.ZERO
var nap_active := false
var ambience: AudioStreamPlayer
var sun: DirectionalLight3D
var atmosphere: Environment
var initial_sky: Sky
var screenshot_busy := false
var job_start := Vector3.ZERO
var occluders: Array=[]
var lamps: Array[Node]=[]
var night_windows: Array[StandardMaterial3D]=[]
var cloud_meshes: Array[GeometryInstance3D]=[]
var lamp_visuals: Array=[]
var harbor_lamps: Node3D
var lighting_timer := 1.0
var occlusion_timer := 0.0
var cached_warmth := -1.0
var camera_query: PhysicsShapeQueryParameters3D
var life: Node3D
var home: Node3D
var interiors: Array[Node3D]=[]
var sleep_active:=false
var sleep_exit:=Vector3.ZERO
var ambient_day:=1.0
var last_sky_colours: Array=[]
var fountain_glow: OmniLight3D
var online_view: Node
var network_action_pending:=false
var network_action_approved:=false
var network_interaction_pending:=false
var kitchen_target:="kitchen"
const SpaSites=preload("res://scripts/spa/sites.gd")
var spa:Node3D
var build_mode: Node
static var resident_brows: Dictionary = {}
var staging_residents := false
func _ready() -> void:
	preload("res://scripts/city/render_budget.gd").ensure(self)
	session=get_node("/root/Session")
	if session.has_meta("kart_retry_driver"):
		retry_kart_registration=session.is_online() and session.get_meta("kart_retry_driver")==session.active_character_id
		session.remove_meta("kart_retry_driver")
	session.player_started=true
	staging_residents = map_id=="aegean" and DisplayServer.get_name()!="headless"
	if staging_residents:
		preparing=true
	var scenery_path: String=preload("res://scripts/services/map_routes.gd").scenery(map_id)
	var packed: PackedScene=session.get_meta("preloaded_map") if session.has_meta("preloaded_map") else null
	if session.has_meta("preloaded_map"):session.remove_meta("preloaded_map")
	if not packed or packed.resource_path!=scenery_path:packed=load(scenery_path)
	scenery=packed.instantiate()
	if staging_residents:
		# Godot registers every mesh, collision body and light on entry. Give
		# the render thread a frame between groups while the travel cover is up.
		var streamed_houses := scenery.has_method("open_houses")
		if streamed_houses:scenery.set("staged",true)
		var attachments: Dictionary[Node,Node]={}
		for section in scenery.get_children():
			attachments[section]=scenery
			if section.name=="Island":
				# Each cliff strip registers its own triangle-mesh ground collider.
				for strip in section.get_children():
					attachments[strip]=section
					section.remove_child(strip)
			section.owner=null
			scenery.remove_child(section)
		add_child(scenery)
		await get_tree().process_frame
		var budget_end := Time.get_ticks_usec()+3500
		for section:Node in attachments:
			attachments[section].add_child(section)
			section.owner=scenery
			if Time.get_ticks_usec()>=budget_end:
				await get_tree().process_frame
				budget_end=Time.get_ticks_usec()+3500
		if streamed_houses:await scenery.call("open_houses")
		await get_tree().process_frame
	else:
		add_child(scenery)
	if map_id!="aegean":preload("res://scripts/city/scenery_polish.gd").apply(scenery)
	scenery.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	home=scenery.get_node_or_null("ValleyHome" if map_id=="valley" else "SeabreezeHome")
	if is_instance_valid(home): interiors.append(home)
	for id in ["farm","tools","clothes","workshop"]:
		var interior:=scenery.get_node_or_null("Workshop" if id=="workshop" else "Shop_"+id)
		if is_instance_valid(interior) and interior.get_script()==load("res://scripts/city/seabreeze_home.gd"): interiors.append(interior)
	preload("res://scripts/city/room_activities.gd").outfit_shop(self)
	prepare_scenery()
	preload("res://scripts/city/water_materials.gd").apply(scenery)
	if map_id=="city" and has_building_world():
		preload("res://scripts/city/town_shore.gd").ensure(scenery)
		preload("res://scripts/building/site.gd").ensure(scenery)
	if map_id in ["city","icefield","jade","aegean"] and has_building_world():
		if map_id=="icefield":preload("res://scripts/building/site.gd").build_winter(scenery)
		refresh_land_parcels();session.changed.connect(refresh_land_parcels)
	if map_id=="city":
		harbor=load("res://scripts/city/coastal/harbor.gd")
		civic_dial=harbor.dress(scenery)
		harbor.finish_interiors(interiors)
	sun=scenery.get_node("Sun")
	fountain_glow=scenery.get_node_or_null("CentralPark/Fountain/FountainGlow")
	if fountain_glow==null:fountain_glow=scenery.get_node_or_null("CentralPark/FountainGlow")
	lamps=scenery.get_node("Streetlights").get_children()
	var window_copies: Dictionary={}
	var sea_original: ShaderMaterial=scenery.get_node("Island").get_meta("sea_material")
	var sea_copy: ShaderMaterial=sea_original.duplicate()
	var paving_copies: Dictionary={}
	if map_id=="city":sea_copy.set_shader_parameter("coastal_bay",true)
	for node in scenery.find_children("*","GeometryInstance3D",true,false):
		if map_id=="city":harbor.bind_streets(node,paving_copies)
		if node.material_override==sea_original:
			node.material_override=sea_copy
			# The ocean spans the map; distance to its batch origin is not distance to water.
			node.visibility_range_end=0.
			node.visibility_range_end_margin=0.
		if node.material_override is StandardMaterial3D and node.material_override.albedo_color.is_equal_approx(Color("638c8b")):
			var id: int=node.material_override.get_instance_id()
			if not window_copies.has(id):
				window_copies[id]=node.material_override.duplicate()
				night_windows.append(window_copies[id])
			node.material_override=window_copies[id]
	scenery.get_node("Island").set_meta("sea_material",sea_copy)
	if map_id=="city":
		harbor_lamps=preload("res://scripts/city/coastal/street_lights.gd").new()
		harbor_lamps.name="HarborLanterns"
		scenery.add_child(harbor_lamps)
		harbor_lamps.build(lamps)
	for lamp_ in lamps:
		var entry: Dictionary={"light":lamp_.get_node("NightLight")}
		if harbor_lamps==null:
			for pair in [["glass","GlowGlass"],["halo","LanternHalo"],["pool","WarmPool"]]:
				var mesh_: MeshInstance3D=lamp_.get_node(pair[1])
				mesh_.material_override=mesh_.material_override.duplicate()
				entry[pair[0]]=mesh_.material_override
		lamp_visuals.append(entry)
		var lamp_light: Light3D=lamp_.get_node("NightLight")
		lamp_light.distance_fade_enabled=false
		lamp_light.shadow_enabled=absf(lamp_.position.x)<5 and absf(lamp_.position.z-5)<1
		if harbor_lamps!=null and lamp_light.shadow_enabled:
			lamp_light.shadow_caster_mask &= ~harbor_lamps.FIXTURE_LAYER
		lamp_light.shadow_blur=1.65
		lamp_light.shadow_bias=.06
		lamp_light.shadow_normal_bias=.70
	for node in scenery.get_children():
		if str(node.name).begins_with("Cloud"):
			for mesh_ in node.find_children("*","GeometryInstance3D",true,false): cloud_meshes.append(mesh_)
	var sky_node:WorldEnvironment=scenery.get_node("Atmosphere")
	if RenderingServer.get_current_rendering_method()=="gl_compatibility" and DisplayServer.get_name()!="headless":
		# GLES queues newly loaded skies for radiance allocation. Keep the source
		# alive until the new island has actually rendered its private copy.
		initial_sky=sky_node.environment.sky
	atmosphere=sky_node.environment.duplicate(true)
	if map_id=="city":
		sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_split_1=.34
	sky_node.environment=atmosphere
	if RenderingServer.get_current_rendering_method()=="gl_compatibility":
		atmosphere.tonemap_mode=Environment.TONE_MAPPER_FILMIC
		atmosphere.tonemap_exposure=.9
	if RenderingServer.get_current_rendering_method()=="forward_plus":
		atmosphere.ssao_enabled=true
		atmosphere.ssao_radius=.65
		atmosphere.ssao_intensity=.85
		atmosphere.ssao_power=1.15
		atmosphere.ssao_detail=.6
		atmosphere.ssao_light_affect=.12
		sun.light_angular_distance=.35
	bunny=Animals.create(session.state().get("species","bunny"))
	bunny.name="Player"
	add_child(bunny)
	var pos: Array=session.state().player_position
	bunny.position=spawn_on_ground(pos)
	# Frame the skyline at the starting plaza, with the usual orbit controls available immediately.
	if map_id=="city" and Vector2(bunny.position.x,bunny.position.z).distance_to(Vector2(0,9))<1.0:
		yaw=.28
		pitch=.14
	bunny.world=self
	bunny.collision_mask=15
	if staging_residents:bunny.can_move=false
	# Clothing nodes are attached at runtime; bunny.tscn remains byte-for-byte intact.
	Outfit.apply(bunny,session.state().equipment,session.state().get("clothing_designs",{}))
	camera=Camera3D.new()
	camera.name="FollowCamera"
	camera.cull_mask &= ~preload("res://scripts/city/interior_view.gd").REFLECTION_LAYER
	camera.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	var world_layers := camera.cull_mask
	if staging_residents and get_tree().root.has_node("FerryCrossing"):camera.cull_mask=0
	camera.current=true
	camera.fov=48
	camera.near=.1
	camera.far=1200
	add_child(camera)
	camera_query=PhysicsShapeQueryParameters3D.new()
	var camera_body:=SphereShape3D.new();camera_body.radius=.24
	camera_query.shape=camera_body;camera_query.margin=.03
	camera_query.collision_mask=9
	camera_query.exclude=[bunny.get_rid()]
	camera_focus=bunny.position+Vector3(0,1.35,0)
	camera.position=camera_focus+Vector3(3,6,12)
	tools=Props.new()
	tools.bunny=bunny
	add_child(tools)
	hud=HUD.new()
	hud.city=self
	add_child(hud)
	marker=G.ball(self,Vector3.ZERO,Vector3.ONE*.09,G.mat("f1cc7b",.5,.15),"NearbyMarker")
	marker.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	setup_occluders()
	setup_targets()
	preload("res://scripts/valley/boat_travel.gd").attach(self)
	preload("res://scripts/kart/registration.gd").attach(self)
	if session.spa_available():
		spa=preload("res://scripts/spa/world.gd").new()
		spa.install(self)
	culinary=Culinary.new()
	culinary.city=self
	add_child(culinary)
	navigation=WanderNavigation.new()
	add_child(navigation)
	if staging_residents:await get_tree().process_frame
	await spawn_npcs()
	if is_instance_valid(spa) and not session.is_online():session.bind_spa_residents(self)
	if session.is_online():
		online_view=preload("res://scripts/city/online_world.gd").new();online_view.city=self;add_child(online_view)
	life=AmbientLife.new()
	if map_id=="valley":
		life.origins.assign([Vector3(-15,1.8,20),Vector3(-8,1.8,6),Vector3(8,2,8),Vector3(-25,1.8,-17),Vector3(23,2,-19),Vector3(-20,2,-35),Vector3(18,1.9,-32),Vector3(33,2,18)])
		life.woodland=true
		life.height_sampler=preload("res://scripts/valley/valley_layout.gd").height_at
		for i in range(life.origins.size()):
			life.origins[i].x*=2.;life.origins[i].z*=2.;life.origins[i].y+=life.height_sampler.call(life.origins[i].x,life.origins[i].z)
	add_child(life)
	session.changed.connect(refresh_world)
	session.time_adjusted.connect(update_lighting)
	session.equipment_changed.connect(func(): Outfit.apply(bunny,session.state().equipment,session.state().get("clothing_designs",{})))
	session.event_received.connect(on_event)
	ambience=AudioStreamPlayer.new()
	ambience.stream=load("res://assets/garden_ambience.wav")
	ambience.bus="Environment"
	ambience.volume_db=-24
	add_child(ambience)
	ambience.finished.connect(ambience.play)
	ambience.play()
	var spatial:=preload("res://scripts/city/spatial_ambience.gd").new();spatial.name="SpatialAmbience";spatial.city=self;add_child(spatial)
	session.apply_audio_settings()
	session.active=true
	if staging_residents:await get_tree().process_frame
	refresh_world()
	if map_id in ["city","icefield","jade","aegean"] and has_building_world():
		build_mode=preload("res://scripts/building/editor.gd").new();build_mode.name="BuildingEditor";build_mode.city=self;add_child(build_mode)
	session.follow_background_music(self)
	if session.state().get("rest_mode","")=="sleep": enter_sleep(true)
	if staging_residents:
		await get_tree().process_frame
		for resident in npcs:refresh_npc_visibility(resident)
		camera.cull_mask=world_layers
		staging_residents=false
		preparing=false
		bunny.can_move=not sleep_active
	if not session.test_mode or OS.get_cmdline_user_args().has("--warmup-test"):
		await preload("res://scripts/city/scene_preparation.gd").run(self)
	if initial_sky:
		RenderingServer.frame_post_draw.connect(func():initial_sky=null,CONNECT_ONE_SHOT)
func prepare_scenery() -> void: pass
func setup_targets() -> void:
	if is_instance_valid(home):
		if home.has_node("Furnishing/bed/ActionAnchor"):
			var bed: Node3D=home.get_node("Furnishing/bed")
			targets["home_bed"]={"kind":"bed","node":bed,"position":bed.global_position,"radius":1.65}
		targets["home_door"]={"kind":"home_door","position":home.door_action_position(),"radius":4.6,"node":home}
		for id in ["home_sofa","home_desk"]:
			var seat: Node3D=home.seat_node(id)
			preload("res://scripts/city/seating.gd").ensure(seat,2 if id=="home_sofa" else 1)
			targets[id]={"kind":"bench","position":seat.get_node("ExitAnchor").global_position,"radius":1.65,"node":seat,"label":"坐在沙发上歇一会儿" if id=="home_sofa" else "坐到窗边，发会儿呆"}
	targets["kitchen"]={"kind":"kitchen","position":scenery.get_node("Kitchen/PotSteam").global_position,"radius":2.6}
	targets["dining"]={"kind":"dining","position":scenery.get_node("DiningTable/MealAnchor").global_position,"radius":2.8}
	for p in DB.plots():
		targets[p.id]={"kind":"plot","position":Vector3(p.x,0,p.z),"radius":2.1}
		var visual:=CropVisual.new()
		visual.position=Vector3(p.x,.17,p.z)
		add_child(visual)
		crops[p.id]=visual
	preload("res://scripts/city/production_facilities.gd").register(self)
	preload("res://scripts/city/production_facilities.gd").refresh(self,session.authority)
	setup_resources()
	preload("res://scripts/city/interaction_targets.gd").add_benches(self)
func setup_resources() -> void:
	for r in DB.resources(map_id):
		targets[r.id]={"kind":"resource","position":Vector3(r.x,r.get("y",0.0),r.z),"radius":1.95,"item":r.item}
		var visual: Node3D
		if DB.is_tree_fruit(r.item):
			var tree_: Node3D=scenery.get_node("FruitTrees/"+str(r.id)) if map_id=="jade" else preload("res://scripts/city/scenery_polish.gd").tree_at(scenery,Vector3(r.x,r.get("y",0.0),r.z))
			visual=preload("res://scripts/city/resource_visual.gd").fruit_cluster(tree_,r.item)
			targets[r.id].radius=3.3
		else:
			visual=preload("res://scripts/city/resource_visual.gd").make(r.item)
			add_child(visual);visual.position=Vector3(r.x,r.get("y",0.0)+.06,r.z)
		visual.name=r.id;resources[r.id]=visual
func spawn_npcs() -> void:
	var candidates: Array[String]=["Merchant_farm","Merchant_tools","Merchant_clothes","Passerby0","Passerby1","Passerby2","Passerby3"]
	default_atelier=preload("res://scripts/appearance/resident_atelier.gd").sample(candidates,9,"city")
	var definitions := [["Merchant_farm","春芽","farm","beret_sage","apron_sage"],["Merchant_tools","木木","tools","beret_plaid_honey","vest_sage"],["Merchant_clothes","云朵","clothes","bow_rose","vest_rose"]]
	for d in definitions:
		var position_: Vector3=scenery.get_node("Shop_"+d[2]+"/MerchantAnchor").global_position
		var n:=spawn_npc(d[0],d[1],position_,{"head":d[3],"body":d[4]})
		targets[d[0]]={"kind":"shop","position":position_,"radius":3.3,"shop":d[2],"node":n,"name":d[1]}
	var random:=RandomNumberGenerator.new()
	random.seed=23093
	for i in range(4):
		var x: float=-16+i*8.0
		var z: float=16 if i%2 else -16
		var person: Dictionary=People.PEOPLE[i]
		var n:=spawn_npc("Passerby%d"%i,person.name,Vector3(x,.1,z),{"head":person.head,"body":person.body})
		var driver:=Driver.new()
		driver.bunny=n
		driver.city=self
		driver.speed=random.randf_range(1.15,1.7)
		n.add_child(driver)
		targets[str(n.name)]={"kind":"npc","resident_role":"neighbor","position":n.position,"radius":2.6,"node":n,"name":person.name,"profile":i}
	var teacher:=spawn_npc("CatTeacher","猫咪老师",Vector3(-10,.1,17.7),{"neck":"bell_red"},"cat_teacher")
	var teacher_driver:=Driver.new()
	teacher_driver.bunny=teacher
	teacher_driver.city=self
	teacher_driver.speed=.9
	teacher.add_child(teacher_driver)
	targets["CatTeacher"]={"kind":"npc","resident_role":"mentor","position":teacher.position,"radius":3.0,"node":teacher,"name":"猫咪老师","profile":4}
	var panda:=spawn_npc("Youmu","又木",Vector3(16,.1,19.5),{"head":"beret_plaid_sage","neck":"scarf_red"},"panda")
	var panda_driver:=Driver.new();panda_driver.bunny=panda;panda_driver.city=self;panda.add_child(panda_driver)
	targets["Youmu"]={"kind":"npc","resident_role":"neighbor","position":panda.position,"radius":3.0,"node":panda,"name":"又木","profile":5}
func spawn_npc(id: String,label_: String,p: Vector3,equipment: Dictionary,species: String="bunny") -> CharacterBody3D:
	var n: CharacterBody3D=Animals.create(species)
	n.name=id
	n.collision_layer=2
	n.collision_mask=15
	add_child(n)
	n.position=p
	n.world=null;n.move_speed=2.8
	var worn:=equipment.merged(default_atelier.get(id,{}),true)
	n.set_meta("equipment",worn)
	Outfit.apply(n,worn)
	optimize_npc(n)
	var label:=G.text3d(n,label_,Vector3(0,n.rig_profile.name_height,0),23,Color("fff7dc"))
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.outline_size=6
	label.outline_modulate=Color("557963")
	npcs.append(n)
	return n
func refresh_npc_visibility(actor: Node3D) -> void:
	actor.visible=float(actor.get_meta("presence",1.))>0. and actor.position.distance_squared_to(bunny.position)<npc_view_distance*npc_view_distance

func _process(delta: float) -> void:
	if preparing: return
	if spa_editing() or (is_instance_valid(build_mode) and build_mode.active):return
	clock+=delta
	bunny.speed_multiplier=session.authority.multiplier("move")
	bunny.run_speed_multiplier=session.authority.multiplier("run_speed")
	bunny.stamina_fraction=float(session.state().stamina)/session.authority.stamina_max()
	session.authority.running=bunny.is_running and not paused and not preparing
	session.authority.sleeping=sleep_active
	if talking_npc!="" and (not targets.has(talking_npc) or not ConversationAccess.can_talk(self,bunny,targets[talking_npc])):
		end_dialogue()
	elif talking_npc!="" and (not session.is_online() or targets[talking_npc].kind=="shop"):
		ConversationAccess.face_listener(targets[talking_npc].node,bunny,delta)
	if nap_active and bunny.action=="":
		if not leave_seat():bunny.play_action("nap",1)
	update_camera(delta)
	if is_instance_valid(camera) and camera.current:
		var focus:=bunny.global_position+Vector3.UP*1.4
		RenderingServer.global_shader_parameter_set("canopy_focus",Vector4(focus.x,focus.y,focus.z,1.))
		RenderingServer.global_shader_parameter_set("canopy_eye",camera.global_position)
	update_ambient_lighting()
	update_occluders(delta)
	if not session.is_online() and not session.job().is_empty():
		var anchor:=job_start
		if session.job().verb=="water" and not job_start.is_equal_approx(bunny.work_position):
			anchor=Geometry3D.get_closest_point_to_segment(bunny.position,job_start,bunny.work_position)
		if bunny.position.distance_to(anchor)>1.0: cancel_action()
	update_timer+=delta
	if update_timer>.13:
		update_timer=0
		update_target()
	lighting_timer+=delta
	if lighting_timer>=.5:
		lighting_timer=0
		update_lighting()
		for n in npcs:refresh_npc_visibility(n)
	session.set_player_position(sleep_exit if sleep_active else bunny.position)
	update_interaction_marker()
	if update_timer==0:
		for node in crops.values():
			if is_instance_valid(node.marker): node.marker.visible=node.position.distance_to(bunny.position)<12

func update_camera(delta: float) -> void:
	camera_focus=camera_focus.lerp(bunny.get_global_transform_interpolated().origin+Vector3(0,.35, -.45) if sleep_active else bunny.get_global_transform_interpolated().origin+Vector3(0,1.35,0),1-exp(-delta*9))
	var room_weight: float=interior_weight()
	var view_pitch: float=lerpf(pitch,maxf(pitch,.65),room_weight) if preload("res://scripts/city/interior_view.gd").mode(self)==0 else pitch
	var offset:=Vector3(sin(yaw)*cos(view_pitch),sin(view_pitch),cos(yaw)*cos(view_pitch))*distance_
	var desired:=camera_focus+offset
	var pivot: Vector3=bunny.get_global_transform_interpolated().origin+Vector3(0,1.35,0)
	camera.position=camera_follow_position(pivot,desired,delta)
	camera.position.y=maxf(1,camera.position.y)
	camera.look_at(camera_focus)
func camera_follow_position(pivot:Vector3,desired:Vector3,delta:float) -> Vector3:
	return camera_safe_position(pivot,camera.position.lerp(desired,1.-exp(-delta*8.)))

func camera_safe_position(pivot: Vector3,desired: Vector3,cutaway_bodies: Array[RID]=[]) -> Vector3:
	var view=preload("res://scripts/city/interior_view.gd");var full: bool=view.mode(self)==view.FULL and view.indoors(self,pivot-Vector3.UP*1.35)
	camera_query.collision_mask=(13 if full else 9)|detail_camera_mask
	camera_query.exclude=cutaway_bodies
	if is_instance_valid(build_mode) and is_instance_valid(build_mode.room):
		build_mode.room.apply_storey_visibility(bunny.global_position)
		if not build_mode.room.hidden_camera_bodies.is_empty():
			camera_query.exclude=cutaway_bodies+build_mode.room.hidden_camera_bodies
	var space:=get_world_3d().direct_space_state
	# A cliff can overlap the small camera pivot even when the avatar's feet are clear.
	# Resolve that overlap before sweeping; cast_motion intentionally ignores initial overlaps.
	camera_query.motion=Vector3.ZERO
	for attempt in range(5):
		camera_query.transform=Transform3D(Basis.IDENTITY,pivot)
		var contact:=space.get_rest_info(camera_query)
		if contact.is_empty(): break
		var normal: Vector3=contact.normal
		pivot+=normal*clampf(.29-(pivot-contact.point).dot(normal),.03,.4)
	camera_query.transform=Transform3D(Basis.IDENTITY,pivot);camera_query.motion=desired-pivot
	var fractions:=space.cast_motion(camera_query)
	var safe:=desired
	if fractions.size()==2 and fractions[0]<1:
		safe=pivot+(desired-pivot)*maxf(0,fractions[0]-.05/maxf(.1,pivot.distance_to(desired)))
	return view.roof_limit(self,pivot,safe) if full else safe
func spa_editing() -> bool:
	return is_instance_valid(spa) and is_instance_valid(spa.editor) and spa.editor.active
func spa_deck(p:Vector3) -> bool:
	return is_instance_valid(spa) and SpaSites.on_deck(map_id,p)
func spawn_on_ground(pos:Array) -> Vector3:
	var p:=Vector3(pos[0],pos[1],pos[2])
	if session.spa_available() and SpaSites.saved_position(map_id,p):
		if session.spa_builder(map_id)!="" and SpaSites.within(map_id,p,.5):return SpaSites.outside(map_id)
		return Vector3(p.x,SpaSites.floor_height(map_id,p)+.05,p.z)
	return player_spawn_position(pos)
func player_spawn_position(pos: Array) -> Vector3:return Vector3(pos[0],maxf(.1,pos[1]),pos[2])
func respawn_position() -> Vector3: return Vector3(0,1,7)
func has_building_world() -> bool:
	return not session.has_method("is_online") or not session.is_online() or (session.online_winter_building_available if map_id=="icefield" else session.online_building_available)
func navigation_bounds() -> Rect2i:
	return Rect2i(-52,-46,215,93) if has_building_world() else Rect2i(-52,-46,105,93)
func can_navigate(p: Vector3) -> bool: return can_walk(p)
func construction_at(p: Vector3) -> bool:
	if is_instance_valid(spa) and spa.builder!="" and SpaSites.within(map_id,p,.45):return true
	return preload("res://scripts/building/construction_sites.gd").at(session.state().get("building_sites",{}).merged(get_meta("pending_construction_sites",{})),p,.55,map_id)!=""
func can_walk(p: Vector3) -> bool:
	if construction_at(p):return false
	if spa_deck(p):return true
	for building_ in interiors:
		if building_.contains_position(p):return true
	return (preload("res://scripts/city/town_shore.gd").can_walk(p) or preload("res://scripts/building/site.gd").contains(p)) if has_building_world() else Vector2(p.x,p.z/.88).length()<52

func update_interaction_marker() -> void:
	var t: Dictionary=targets.get(current_target,{})
	var seat: Node3D=t.get("node") if t.get("kind","")=="bench" else null
	marker.visible=not t.is_empty() and t.kind not in ["npc","shop"] and not (seat and seat.has_meta("resident_occupant")) and not (paused or sleep_active or nap_active or hud.photo_mode) and session.job().is_empty()
	if marker.visible:
		var height:=.30 if seat else 1.50
		marker.position=target_position(current_target)+Vector3.UP*(height+sin(clock*3)*.08)

func update_target() -> void:
	select_interaction_target()
	if is_instance_valid(marker):update_interaction_marker()

func select_interaction_target() -> void:
	if is_instance_valid(spa) and spa.show_prompt():return
	preload("res://scripts/city/production_facilities.gd").refresh(self,session.authority)
	if sleep_active:
		current_target=str(session.state().get("rest_bed","home_bed"));quick_action.clear();hud.set_prompt("E   起床，伸个懒腰     ·     睡眠中 · 耐力恢复 +100%")
		return
	if nap_active:
		quick_action.clear();hud.set_prompt("E   起身，继续散步")
		return
	if talking_npc!="":
		quick_action.clear()
		hud.set_prompt("E   看看商品     Esc 离开" if targets.get(talking_npc,{}).get("kind","")=="shop" else "E   结束聊天，继续散步")
		return
	if paused or not session.job().is_empty(): quick_action.clear(); hud.set_prompt(""); return
	var nearest:=999.0
	current_target=""
	for id in targets:
		var t: Dictionary=targets[id]
		if t.kind=="land" and preload("res://scripts/building/parcels.gd").owner(session.state(),t.parcel_id)!="":continue
		if t.kind=="resource" and not session.state().resources[id].available: continue
		if t.kind=="npc" and not t.node.get_meta("interaction_available",true): continue
		if t.has("node") and t.kind=="npc": t.position=t.node.position
		var distance: float=Vector2(bunny.position.x-t.position.x,bunny.position.z-t.position.z).length()
		if t.kind not in ["bed","bench","npc","shop"] and absf(bunny.position.y-t.position.y)>1.7:continue
		if t.kind=="dance_teacher" and (distance >= t.radius or not DanceLessons.at_teacher(self,bunny)):continue
		if t.kind=="boat":distance=preload("res://scripts/services/map_routes.gd").boarding_distance(map_id,bunny.position)
		if t.kind=="dining" and t.has("node"):
			distance=preload("res://scripts/city/dining_service.gd").proximity(self,id)
		if t.kind not in ["bed","bench"] and (distance>=float(t.radius) or distance>=nearest):continue
		if t.kind=="kitchen" and t.has("node") and not facility_access(id):continue
		if t.kind in ["tailor","atlas","hearth","tea","bakery","stamp","chime","read","footwork","jade_game"] and not activity_access(id,t.kind):continue
		if t.kind in ["shop","npc"] and distance<float(t.radius) and not ConversationAccess.can_talk(self,bunny,t):continue
		if t.kind in ["bed","bench"] and t.has("node"):
			distance=FurnitureAccess.distance(t.node,bunny.global_position)
			if distance>=FurnitureAccess.REACH or not FurnitureAccess.reachable(self,t.node,bunny):continue
		if distance<float(t.radius) and distance<nearest:
			nearest=distance
			current_target=id
	if retry_kart_registration:
		var station:Dictionary=targets.get("kart_marshal",{})
		var movement:=Input.get_vector("move_left","move_right","move_up","move_down")
		if not movement.is_zero_approx() or station.is_empty() or bunny.position.distance_to(station.position)>float(station.radius):
			retry_kart_registration=false
		elif current_target=="" or targets[current_target].kind in ["npc","kart"]:
			current_target="kart_marshal"
	var text: String=""
	if current_target!="":
		var t: Dictionary=targets[current_target]
		match t.kind:
			"plot":
				var p: Dictionary=session.state().plots[current_target]
				text="E   选择种子，播种" if p.crop=="" else "E   照料 %s · %d%%"%[DB.crop(p.crop).name,int(float(p.growth)/(float(DB.crop(p.crop).days)*3600)*100)]
			"land": text="E   查看"+preload("res://scripts/building/parcels.gd").title(t.parcel_id)+" · 100贝壳币"
			"home_door": text="E   "+("轻轻关上门" if t.get("node",home).door_open else "推开门，走进"+t.get("name","海风小屋"))
			"kart":
				text="E   找发车员%s报名%s巡回赛"%[t.name,preload("res://scripts/services/map_routes.gd").title(map_id)]
				if retry_kart_registration:text="上次的席位已释放　·　E   找%s重新报名"%t.name
			"landmark": text="E   "+t.label
			"well":
				var can: String=session.authority.watering_can_id()
				text="E   打水 · 2 秒 · 水量 %d/%d"%[session.authority.water_left(),DB.water_capacity(can)] if can!="" else ("打水需水壶 · 南市百炼铺有售" if map_id=="jade" else "打水需水壶 · 工具店有售")
			"workshop": text="E   制造工作台 · 制造道具"
			"kitchen": text="E   "+t.get("name","海风小厨房")+" · 烹饪料理"
			"dining": text="E   入座用餐 · 选择料理"
			"boat": text="E   坐船回海岛城 · 免费" if map_id!="city" else "E   选择航线 · 山谷 / 冰原岛 / 玉京城 · 10 贝壳币"
			"resource":
				var locked: String=session.authority.resource_lock_reason(t.item)
				text="E   %s · %s"%[DB.item(t.item).name,locked] if locked!="" else "E   %s %s · %s 秒 · %d 耐力"%["采摘" if DB.is_tree_fruit(t.item) else "采集",DB.item(t.item).name,str(snappedf(session.authority.action_duration("gather",t.item),.1)),preload("res://scripts/services/character_stats.gd").work_tier(t.item)]
			"dance_teacher": text="E   向绫音学舞"
			"shop": text="E   和%s聊聊"%t.name
			"npc": text=("E   轻声看看%s · 熟睡中" if t.node.sleeping else "E   和%s聊聊天")%t.name
			"bench": text="E   "+t.get("label","坐下来发会儿呆")
			"tailor","atlas","hearth","tea","bakery","stamp","chime","read","footwork","jade_game":text="E   "+t.label
			"bed": text="E   躺下来睡觉 · 耐力恢复 +100%"
	if targets.get(current_target,{}).get("kind","")=="bench" and targets[current_target].node.has_meta("resident_occupant"):
		text="景昭正在御座上听朝"
	quick_action=find_quick_action()
	if not quick_action.is_empty():
		text+=("\n" if text!="" else "")+"F   "+quick_action.label+" · %.1f 秒"%session.authority.action_duration(quick_action.verb)
	if session.is_online() and current_target!="":
		var occupied: Dictionary=session.online_locks.get(map_id+":"+current_target,{})
		var selected_target: Dictionary=targets[current_target]
		if selected_target.kind=="bench" and selected_target.has("node"):
			var seats=preload("res://scripts/city/seating.gd");var free:=0
			for slot in range(seats.capacity(selected_target.node)):
				if not session.online_locks.has(map_id+":"+seats.lock_target(current_target,slot)):free+=1
			if seats.capacity(selected_target.node)>1:text+=" · 空位 %d/%d"%[free,seats.capacity(selected_target.node)]
			if free==0:text="座位已坐满"
		elif not occupied.is_empty() and occupied.owner!=session.active_character_id:text=str(occupied.name)+"正在使用"
	hud.set_prompt(text)
func find_quick_action() -> Dictionary:
	# E, F and the floating selection marker always share this one target.
	if not targets.has(current_target) or targets[current_target].kind!="plot": return {}
	if bunny.position.distance_to(target_position(current_target))>3.3: return {}
	var p: Dictionary=session.state().plots[current_target]
	if p.crop=="": return {}
	if session.authority.crop_lock_reason(p.crop)!="": return {}
	var need: Dictionary=session.authority.needs(p)
	var verb: String=""
	if need.ready: verb="harvest"
	elif need.water and session.authority.watering_can_id()!="": verb="water"
	elif need.weed and session.authority.count("herbicide")>0: verb="weed"
	elif need.water: verb="water"
	elif need.weed: verb="weed"
	if verb=="": return {}
	return {"target":current_target,"verb":verb,"label":{"water":"浇水","weed":"除草","harvest":"收获"}[verb]+" · "+DB.crop(p.crop).name}
func quick_interact() -> Dictionary:
	if paused or preparing or talking_npc!="" or bunny.action!="" or not session.job().is_empty(): return {"ok":false,"message":"先完成当前互动吧。"}
	quick_action=find_quick_action()
	if quick_action.is_empty(): return {"ok":false,"message":"选中的这块地暂时没有可快捷完成的照料。"}
	return begin_action(quick_action.verb,quick_action.target)
func target_position(id: String) -> Vector3:
	var target: Dictionary=targets.get(id,{})
	if target.get("kind","")=="dining" and target.has("node"):
		var seats:=preload("res://scripts/city/dining_service.gd").candidates(self,id)
		if not seats.is_empty():return FurnitureAccess.closest(seats[0],bunny.global_position)
	if target.get("kind","") in ["bed","bench"] and target.has("node"):return FurnitureAccess.closest(target.node,bunny.global_position)
	return target.get("position",bunny.position)
func is_text_entry_active() -> bool:
	if is_instance_valid(online_view) and is_instance_valid(online_view.chat_card) and online_view.chat_card.visible:return true
	var focus:=get_viewport().gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit
func _unhandled_input(event: InputEvent) -> void:
	if preparing:return
	if spa_editing() or (is_instance_valid(build_mode) and build_mode.active):return
	if is_instance_valid(online_view) and is_instance_valid(online_view.chat_card) and online_view.chat_card.visible:return
	if event.is_action_pressed("pause"):
		if is_instance_valid(spa) and not spa.local_use.is_empty() and not hud.overlay.visible:spa.leave()
		elif sleep_active and not hud.overlay.visible: wake_from_bed()
		elif talking_npc!="": end_dialogue()
		elif not session.job().is_empty(): cancel_action()
		elif hud.overlay.visible: hud.close_panel()
		else: hud.open_panel("settings")
		get_viewport().set_input_as_handled()
		return
	if is_text_entry_active():return
	if event is InputEventKey and event.pressed and not event.echo:
		var gesture := EmoteMotion.from_key(event)
		if gesture != "" and not paused:
			if event.shift_pressed: bunny.consume_shift_shortcut()
			handle_emote(gesture)
			get_viewport().set_input_as_handled()
			return
		if event.keycode==KEY_V and not paused and hud.camera_control.visible:hud.camera_control.cycle();get_viewport().set_input_as_handled();return
		if event.is_action_pressed("build_mode",false,true):
			bunny.consume_shift_shortcut()
			open_build_mode()
			get_viewport().set_input_as_handled()
			return
		if event.keycode==KEY_Y and not event.is_command_or_control_pressed() and not event.alt_pressed and not event.shift_pressed:
			if not paused or hud.mode=="dance_book":toggle_panel("dance_book")
			return
		if event.keycode==KEY_C: toggle_panel("profile"); return
		if event.keycode in [KEY_I,KEY_B]: toggle_panel("bag"); return
		if event.keycode==KEY_TAB: toggle_panel("wardrobe"); return
		if event.keycode==KEY_M: toggle_panel("map"); return
	if event.is_action_pressed("photo",false,true):
		bunny.consume_shift_shortcut()
		hud.toggle_photo()
	if event.is_action_pressed("screenshot",false,true):
		bunny.consume_shift_shortcut()
		take_photo()
	if paused: return
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		yaw-=event.relative.x*.006*float(session.settings.camera_speed)
		pitch=clampf(pitch+event.relative.y*.004,.12,1.1)
	if preload("res://scripts/services/camera_zoom.gd").accepts(event):
		distance_=preload("res://scripts/services/camera_zoom.gd").distance_for(event,distance_,.75,4.5,22.)
		get_viewport().set_input_as_handled()
	if event.is_action_pressed("quick_interact") and not event.is_echo():
		quick_interact()
		get_viewport().set_input_as_handled()
	if event.is_action_pressed("interact") and (bunny.action=="" or bunny.action.begins_with("spa_") or sleep_active or nap_active): interact()
	if event.is_action_pressed("daydream") and bunny.action=="": bunny.play_action("confused",2.5,"?")
func handle_emote(id: String) -> void:
	if not DanceLessons.may_perform(session.state(),id):
		hud.notify(DanceLessons.LOCKED)
		return
	if talking_npc != "" or network_interaction_pending or network_action_pending or not session.job().is_empty() or not bunny.can_emote():
		if EmoteMotion.is_dance(id):
			hud.notify("先站稳并结束当前互动，再跳舞。")
		return
	if session.is_online():
		var result: Dictionary = await session.request_online("emote", {"id": id})
		if not result.ok:
			hud.notify(str(result.get("message", "")))
	else:
		bunny.trigger_emote(id)

func toggle_panel(kind: String) -> void:
	if hud.overlay.visible and hud.mode==kind: hud.close_panel()
	else: hud.open_panel(kind)
func refresh_land_parcels() -> void:
	if not is_instance_valid(scenery):return
	preload("res://scripts/building/site.gd").update_ownership(scenery,session.state(),map_id)
	var land=preload("res://scripts/building/parcels.gd")
	for id in land.ids_for(map_id):
		targets["land:"+id]={"kind":"land","parcel_id":id,"position":land.sign_position(id),"radius":land.SIGN_REACH}

func open_build_mode() -> void:
	if is_instance_valid(spa) and spa.can_build_here(bunny.position):
		spa.editor.begin();return
	if not is_instance_valid(build_mode):hud.notify("这里暂未开放建造。");return
	var result: Dictionary=await build_mode.open_nearby_parcel()
	if not result.ok:hud.notify(result.message)
func interact() -> void:
	if is_instance_valid(spa) and spa.interact():return
	if sleep_active: wake_from_bed();return
	if session.is_online() and nap_active:online_stand();return
	if nap_active:leave_seat();return
	if talking_npc!="":
		if not targets.has(talking_npc) or not ConversationAccess.can_talk(self,bunny,targets[talking_npc]):end_dialogue();update_target();return
		if targets.get(talking_npc,{}).get("kind","")=="shop":
			hud.shop=targets[talking_npc].shop;hud.shop_tab="buy"
			end_dialogue();hud.open_panel("shop")
			return
		end_dialogue()
		return
	if current_target=="": return
	var t: Dictionary=targets[current_target]
	if t.kind in ["shop","npc"] and not ConversationAccess.can_talk(self,bunny,t):update_target();return
	if t.kind in ["bed","bench"] and t.has("node") and not FurnitureAccess.reachable(self,t.node,bunny):update_target();return
	if session.is_online() and t.kind in ["npc","shop","bench","bed","home_door"]:
		online_interact(current_target);return
	match t.kind:
		"home_door":
			var result: Dictionary=t.get("node",home).toggle_door(bunny)
			if result.message!="": hud.notify(result.message)
			update_target()
		"dance_teacher":
			if DanceLessons.at_teacher(self,bunny):hud.open_panel("dance_school")
		"land":
			if not preload("res://scripts/building/parcels.gd").at_sign(bunny.global_position,t.parcel_id):update_target();return
			hud.land_parcel_id=t.parcel_id;hud.open_panel("land")
		"tailor","atlas","hearth","tea","bakery","stamp","chime","read","footwork","jade_game":
			if not activity_access(current_target,t.kind):update_target();return
			interact_with_activity(current_target,t.kind)
		"plot": hud.open_panel("plot")
		"kitchen":
			if t.has("node") and not facility_access(current_target):update_target();return
			kitchen_target=current_target;hud.open_panel("kitchen")
		"workshop": hud.open_panel("workshop")
		"landmark":
			var hour:=fposmod(float(session.state().time),3600.)/150.
			hud.notify(t.day_text if hour>=6. and hour<18. else t.night_text)
		"well":
			if session.authority.watering_can_id()!="":begin_action("refill",current_target)
		"dining":
			dining_target=current_target;hud.open_panel("dining")
		"bed": enter_sleep()
		"kart":
			retry_kart_registration=false
			hud.open_panel("kart")
		"boat": preload("res://scripts/valley/boat_travel.gd").go(self)
		"resource": begin_action("gather",current_target)
		"shop","npc":
			if not t.node.get_meta("interaction_available",true):return
			var line:=conversation_line(current_target)
			t.node.play_dialogue_gesture(dialogue_gesture(current_target,line))
			open_conversation(current_target,line)
		"bench":
			var seats=preload("res://scripts/city/seating.gd");var slot: int=seats.local_slot(self,t.node,bunny)
			if slot<0:hud.notify("座位已坐满，稍等一下吧。");return
			var landing:=FurnitureAccess.landing(self,t.node,bunny,bunny.global_position)
			if landing.is_empty():hud.notify("座位旁暂时没有起身的位置，请先留出通道。");return
			nap_exit=landing.position;set_meta("resting_furniture",t.node)
			bunny.sit_on_surface(seats.seat(t.node,slot));nap_active=true
			if t.node.has_meta("rest_action"):bunny.play_action(t.node.get_meta("rest_action"),INF)
			else:bunny.play_action("nap",6,"z z Z")
			update_target()
func leave_seat() -> bool:
	var seat: Node3D=get_meta("resting_furniture",null)
	var landing:=FurnitureAccess.landing(self,seat,bunny,nap_exit) if is_instance_valid(seat) else {}
	if landing.is_empty():hud.notify("座位旁暂时没有空位，请稍后起身。");return false
	bunny.stand_up(landing.position);nap_active=false;set_meta("resting_furniture",null);session.set_player_position(landing.position);update_target();return true
func end_dialogue() -> void:
	if session.is_online() and talking_npc!="" and targets.get(talking_npc,{}).get("kind","")=="npc":session.dispatch("end_talk",{"target":talking_npc})
	talking_npc=""
	hud.hide_dialogue()
func enter_sleep(restoring: bool=false) -> void:
	var id: String=str(session.state().get("rest_bed","home_bed")) if restoring else current_target
	var bed: Node3D=targets.get(id,{}).get("node")
	if id=="home_bed" and is_instance_valid(home):bed=home.get_node_or_null("Furnishing/bed")
	if not is_instance_valid(bed) or not bed.has_node("SleepExit"):return
	var exit_: Vector3=bed.get_node("SleepExit").global_position
	if not restoring:
		var landing:=FurnitureAccess.landing(self,bed,bunny,bunny.global_position)
		if landing.is_empty():hud.notify("床边暂时没有起身的位置，请先留出通道。");return
		exit_=landing.position
		session.set_player_position(bunny.global_position)
		var result: Dictionary=session.dispatch("rest",{"target":id})
		if not result.ok:return
	else:
		var saved: Array=session.state().get("net_pose",{}).get("exit",session.state().player_position) if session.is_online() else session.state().player_position
		exit_=Vector3(saved[0],saved[1],saved[2])
	sleep_exit=exit_;set_meta("sleeping_bed",bed)
	nap_active=false;sleep_active=true;bunny.lie_in_bed(bed)
	session.authority.sleeping=true;session.set_player_position(sleep_exit);update_target()
func wake_from_bed() -> void:
	if session.is_online():online_stand();return
	var bed: Node3D=get_meta("sleeping_bed",null)
	var landing:=FurnitureAccess.landing(self,bed,bunny,sleep_exit) if is_instance_valid(bed) else {}
	if landing.is_empty():landing=FurnitureAccess.find_sleep_exit(self,bed,bunny)
	if landing.is_empty():hud.notify("暂时找不到安全的起身位置，请稍后再试。");return
	var previous: Array=session.state().player_position.duplicate()
	session.set_player_position(landing.position)
	var result: Dictionary=session.dispatch("wake")
	if not result.ok:session.state().player_position=previous;return
	sleep_active=false;set_meta("sleeping_bed",null);bunny.stand_up(landing.position);session.set_player_position(landing.position);update_target()

func begin_cooking(recipe: String) -> Dictionary: return begin_action("craft",kitchen_target,recipe)
func begin_manufacturing(recipe: String) -> Dictionary: return begin_action("craft",current_target,recipe)
func begin_dining(item: String) -> Dictionary:
	var result:=begin_action("eat",dining_target,item)
	if not result.get("ok",false):hud.notify(result.get("message","暂时无法入座。"))
	return result
func begin_snack(item: String) -> Dictionary: return begin_action("snack","",item)
func begin_action(verb: String,target: String,item: String="") -> Dictionary:
	if session.is_online() and not network_action_approved:
		if network_action_pending:return {"ok":false,"message":""}
		online_begin_action(verb,target,item)
		return {"ok":true,"pending":true,"message":""}
	preload("res://scripts/city/production_facilities.gd").refresh(self,session.authority)
	if sleep_active: return {"ok":false,"message":"先起床，伸个懒腰吧。"}
	if verb!="snack" and bunny.position.distance_to(target_position(target))>3.3: return {"ok":false,"message":"再靠近一点吧。"}
	if verb=="gather" and not DB.is_tree_fruit(targets[target].item) and bunny.position.distance_to(target_position(target))>2.0: return {"ok":false,"message":"再靠近一点，让工具够得着吧。"}
	if targets.get(target,{}).get("kind","")=="kitchen" and targets[target].has("node") and not facility_access(target):return {"ok":false,"message":"料理台前需要留出安全的操作空间。"}
	if targets.get(target,{}).get("kind","")=="workshop" and targets[target].has("building") and not targets[target].building.contains_position(bunny.global_position): return {"ok":false,"message":"先走进工坊，再使用工作台吧。"}
	var dining_seat: Dictionary={}
	if verb=="eat" and target!="dining":
		if session.is_online() and network_action_approved:
			var seat_id: String=session.job().get("seat","")
			for chair in preload("res://scripts/city/dining_service.gd").chairs(self,target):
				if is_instance_valid(chair) and str(chair.name)==seat_id:
					dining_seat={"node":chair,"seat":seat_id,"exit":online_view.from_array(session.state().net_pose.exit)}
					break
		else:dining_seat=preload("res://scripts/city/dining_service.gd").choose(self,target)
		if dining_seat.is_empty():return {"ok":false,"message":"餐桌旁需要一张朝向餐桌、未被占用且通道畅通的餐椅。"}
	var result: Dictionary={"ok":true} if network_action_approved else session.dispatch(verb,{"target":target,"item":item,"recipe":item,"seat":dining_seat.get("seat","")})
	if result.ok:
		if verb=="eat":
			dining_chair=dining_seat.get("node")
			var seat: Transform3D=preload("res://scripts/city/seating.gd").seat(dining_chair) if is_instance_valid(dining_chair) else scenery.get_node("DiningTable/SeatAnchor").global_transform
			nap_exit=dining_seat.exit if is_instance_valid(dining_chair) else scenery.get_node("DiningTable/ExitAnchor").global_position
			bunny.sit_on_surface(seat)
			dining_active=true
			culinary.serve(item,preload("res://scripts/city/dining_service.gd").meal_position(self,target,dining_chair) if is_instance_valid(dining_chair) else Vector3.INF)
			bunny.meal_item=item;bunny.meal_origin=culinary.meal.global_position;bunny.meal_elapsed=0.;bunny.meal_duration=float(session.job().duration)
		elif verb=="refill":
			bunny.position=targets[target].work_anchor.global_position;bunny.velocity=Vector3.ZERO;bunny.reset_physics_interpolation()
		elif verb=="craft":
			bunny.position=targets[target].work_anchor.global_position if targets[target].has("work_anchor") else scenery.get_node("Kitchen/CookAnchor").global_position
			bunny.velocity=Vector3.ZERO
			bunny.reset_physics_interpolation()
		session.set_player_position(bunny.position)
		job_start=bunny.position
		bunny.can_move=false
		var animation: String=("gather_stone" if DB.recipe(item).get("station","")=="workshop" else "cook") if verb=="craft" else verb
		if preload("res://scripts/icefield/winter_activities.gd").JOBS.has(verb):animation=preload("res://scripts/icefield/winter_activities.gd").JOBS[verb].animation
		if verb=="gather": animation={"limestone":"gather_stone","copper":"gather_copper","branch":"gather_branch","orange":"harvest_tree","apple":"harvest_tree","cedar":"gather_wood","nephrite":"gather_stone","silver_ore":"gather_copper","birch":"gather_wood","iron":"gather_copper","sandstone":"gather_stone"}.get(targets[target].item,"gather_branch")
		if verb=="craft" and targets[target].has("work_anchor"): bunny.set_visual_heading(targets[target].work_anchor.global_rotation.y+PI)
		elif verb=="eat":bunny.set_visual_heading(preload("res://scripts/city/seating.gd").seat(dining_chair).basis.get_euler().y if is_instance_valid(dining_chair) else PI)
		elif verb=="craft":bunny.set_visual_heading(PI)
		elif verb!="snack": bunny.set_visual_heading(atan2(target_position(target).x-bunny.position.x,target_position(target).z-bunny.position.z))
		bunny.play_action(animation,float(session.job().duration)+.25,"")
		if verb=="water":
			preload("res://scripts/city/watering_pose.gd").approach(bunny,target_position(target))
		elif verb in ["weed","gather"] and animation!="harvest_tree":
			bunny.align_work(target_position(target),1.30 if verb=="gather" else 1.45)
		session.authority.running=false
		tools.target_point=target_position(target)+Vector3(0,(.38 if targets.get(target,{}).get("item","")=="birch" else .65) if verb=="gather" else .18,0)
		if targets.get(target,{}).has("effect_anchor"): tools.target_point=targets[target].effect_anchor.global_position
		if verb=="water": tools.target_point=target_position(target)
		tools.show_tool(animation,session.authority.watering_can_id(),str(session.job().get("item","")),float(session.job().duration))
	return result
func cancel_action() -> void:
	if session.is_online():
		var result: Dictionary=await session.request_online("cancel")
		if result.get("ok",false):finish_action()
		return
	session.dispatch("cancel")
	finish_action()
func finish_action() -> void:
	bunny.meal_item="";bunny.meal_origin=Vector3.INF;bunny.meal_elapsed=-1.
	bunny.work_align_active=false
	if session.is_online() and session.state().get("net_pose",{}).get("kind","")=="waiting_exit":
		dining_active=false;nap_active=true;bunny.seated=true;bunny.can_move=false;bunny.play_action("nap",INF);tools.hide_tool()
		if is_instance_valid(culinary):culinary.clear_meal()
		return
	if dining_active and is_instance_valid(dining_chair):
		var landing:=FurnitureAccess.landing(self,dining_chair,bunny,nap_exit)
		dining_active=false;culinary.clear_meal()
		if landing.is_empty():
			set_meta("resting_furniture",dining_chair);dining_chair=null;nap_active=true;bunny.play_action("nap",INF);tools.hide_tool();return
		bunny.stand_up(landing.position);session.set_player_position(landing.position);dining_chair=null
	if dining_active:
		var p: Array=session.state().player_position
		bunny.stand_up(Vector3(float(p[0]),float(p[1]),float(p[2])) if session.is_online() else nap_exit)
		dining_active=false
		culinary.clear_meal()
	bunny.action=""
	bunny.action_time=0
	bunny.can_move=true
	bunny.mood_label.text=""
	tools.hide_tool()
func on_event(event: Dictionary) -> void:
	if int(event.get("experience",0))>0: hud.gain_experience(int(event.experience))
	if event.get("message","")!="": hud.notify(event.message)
	if event.get("critical",false) or event.get("quality_increased",false):
		var sparkle:=preload("res://scripts/city/reward_sparkle.gd").new()
		add_child(sparkle)
		sparkle.position=target_position(str(event.get("target","")))+Vector3(0,.75,0)
	if event.type in ["completed","rejected"]: finish_action(); refresh_world(); play_tone(620,.12,.10)
func refresh_world() -> void:
	if not session.is_online():session.authority.trade_access=Callable(self,"trade_access");session.authority.facility_access=Callable(self,"facility_access");session.authority.dining_access=Callable(self,"dining_access");session.authority.activity_access=Callable(self,"activity_access")
	for id in crops:
		var p: Dictionary=session.state().plots[id]
		crops[id].refresh(p,session.authority.needs(p))
	for id in resources: resources[id].visible=session.state().resources[id].available
func trade_access(shop: String) -> bool:return ConversationAccess.can_trade(self,bunny,shop)
func interior_weight() -> float:
	var weight:=0.0
	for building_ in interiors: weight=maxf(weight,building_.interior_weight)
	return weight
func update_ambient_lighting() -> void:
	# Both room blending and the half-second clock refresh must write the same value.
	var indoors: float=interior_weight()
	atmosphere.ambient_light_energy=lerpf(lerpf(.28,.53,ambient_day),lerpf(.26,.34,ambient_day),indoors)
	atmosphere.ambient_light_color=Color("7894b8").lerp(Color("d5e9ef"),ambient_day).lerp(Color("d9c6a5"),indoors*.60)
func set_sunlight(day: float) -> void:
	sun.light_energy=lerpf(.075,1.45,day)
	sun.light_color=Color("91afe8").lerp(Color("fff6e6"),day)
	sun.shadow_opacity=lerpf(.62,.86,day)
	sun.shadow_blur=1.85
	sun.shadow_normal_bias=.65
func fog_density_for(day: float) -> float:
	return lerpf(.00055,.0009,day)
func update_lighting(override_time: float=-1) -> void:
	var t:=override_time if override_time>=0 else fmod(float(session.state().time)/3600,1)
	var palette: Dictionary=SkyPalette.at_time(t)
	var day: float=palette.day
	var night: float=palette.night
	ambient_day=day
	set_sunlight(day)
	sun.rotation_degrees=Vector3(-maxf(22,palette.height*70),-80+t*160,0)
	update_ambient_lighting()
	for building_ in interiors: building_.update_lighting(day)
	atmosphere.fog_light_color=palette.horizon
	atmosphere.fog_density=fog_density_for(day)
	var sky: ShaderMaterial=atmosphere.sky.sky_material
	var sky_colours:=[palette.zenith,palette.horizon,palette.cloud,day,night]
	if sky_colours!=last_sky_colours:
		last_sky_colours=sky_colours
		sky.set_shader_parameter("zenith_color",palette.zenith)
		sky.set_shader_parameter("horizon_color",palette.horizon)
		sky.set_shader_parameter("cloud_color",palette.cloud)
		sky.set_shader_parameter("daylight",day)
		sky.set_shader_parameter("night_amount",night)
	# Night clouds do not need to invalidate a radiance cubemap every few frames.
	if day>.05: sky.set_shader_parameter("drift",clock)
	var sea: ShaderMaterial=scenery.get_node("Island").get_meta("sea_material",null)
	if sea!=null:
		sea.set_shader_parameter("sea_color",palette.sea)
		sea.set_shader_parameter("horizon_color",palette.horizon)
		sea.set_shader_parameter("daylight",day)
	if map_id=="city":harbor.update_landmarks(sun,sea,civic_dial,t,day)
	# All street lights follow the day/night cycle, independent of player or camera position.
	var warmth:=1.0-smoothstep(.20,.65,day)
	if absf(warmth-cached_warmth)>.001:
		cached_warmth=warmth
		if is_instance_valid(fountain_glow): fountain_glow.light_energy=.95*warmth
		if harbor_lamps!=null:harbor_lamps.set_warmth(warmth)
		for entry in lamp_visuals:
			entry.light.visible=warmth>.001
			entry.light.light_energy=2.7*warmth
			if harbor_lamps!=null:continue
			entry.glass.emission_energy_multiplier=lerpf(.04,.82,warmth)
			entry.glass.emission=Color("ffd18b")
			entry.halo.set_shader_parameter("strength",.30*warmth)
			entry.pool.set_shader_parameter("strength",.16*warmth)
		for window in night_windows:
			window.albedo_color=Color("638c8b").lerp(Color("f8c775"),warmth)
			window.emission_enabled=true
			window.emission=Color("ffd691")
			window.emission_energy_multiplier=.55*warmth
	if is_instance_valid(life): life.daylight=day
	for mesh_ in cloud_meshes: mesh_.visible=day>.45
func footstep(_p: Vector3) -> void: pass
func play_tone(frequency: float,length: float=.12,volume: float=.1) -> void:
	if not session.settings.sound: return
	var stream:=AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate=22050
	var data:=PackedByteArray()
	data.resize(int(length*22050)*2)
	for i in range(data.size()/2): data.encode_s16(i*2,int(sin(float(i)/22050*frequency*TAU)*exp(-float(i)/22050*24)*12000))
	stream.data=data
	var player:=AudioStreamPlayer.new()
	player.stream=stream
	player.bus="Environment"
	player.volume_db=linear_to_db(volume)
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()
func take_photo() -> void:
	if screenshot_busy: return
	screenshot_busy=true
	var previous:=hud.visible
	hud.visible=false
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://photos")
	var path:="user://photos/海岛城_"+Time.get_datetime_string_from_system().replace(":","-")+".png"
	get_viewport().get_texture().get_image().save_png(path)
	hud.visible=previous
	screenshot_busy=false
	hud.notify("照片已保存："+ProjectSettings.globalize_path(path))
func return_to_title() -> void:
	if session.is_online():
		if not await session.leave_online(): return
	elif not session.save_game():
		hud.notify(session.EXIT_SAVE_ERROR)
		return
	session.active=false
	get_tree().change_scene_to_file("res://scenes/title.tscn")
func quit_game() -> void:
	if not session.is_online():
		session.request_quit()
	elif await session.leave_online():
		get_tree().quit()

func _exit_tree() -> void:
	if is_instance_valid(camera) and camera.current:RenderingServer.global_shader_parameter_set("canopy_focus",Vector4.ZERO)
	if is_instance_valid(session): session.authority.running=false
	if is_instance_valid(session): session.active=false

func online_begin_action(verb: String,target: String,item: String) -> void:
	network_action_pending=true
	var result: Dictionary=await session.request_online(verb,{"target":target,"item":item,"recipe":item})
	network_action_pending=false
	if not result.get("ok",false):hud.notify(str(result.get("message","暂时不能操作。")));return
	if session.job().is_empty():return
	network_action_approved=true;begin_action(verb,target,item);network_action_approved=false
func online_stand() -> void:
	if network_interaction_pending:return
	network_interaction_pending=true
	var result: Dictionary=await session.request_online("wake" if sleep_active else "stand")
	network_interaction_pending=false
	if not result.get("ok",false):hud.notify(str(result.get("message","稍等一下再起身吧。")));return
	var p: Array=session.state().player_position
	bunny.stand_up(Vector3(float(p[0]),float(p[1]),float(p[2])));sleep_active=false;nap_active=false
	if is_instance_valid(home) and home.bed_occupant==bunny:home.bed_occupant=null
func dialogue_gesture(_id:String,line:String) -> String:return preload("res://scripts/city/dialogue_gestures.gd").BY_LINE.get(line,"")

func conversation_line(id: String) -> String:
	return choose_line(id,session.state(),previous_dialogues)

func choose_line(id: String,listener: Dictionary,memory: Dictionary) -> String:
	var hour:=fposmod(float(listener.time)/150.,24.)
	return People.line_for_npc(id,memory.get(id,""),hour)

func open_conversation(id: String,line: String) -> void:
	var t: Dictionary=targets[id]
	talking_npc=id
	dialogue_text=line
	previous_dialogues[id]=line
	if t.kind=="shop":hud.show_dialogue(t.node,t.name,line,"E · 看看商品   Esc 离开")
	else:hud.show_dialogue(t.node,t.name,line)
func online_interact(id: String) -> void:
	if network_interaction_pending:return
	var t: Dictionary=targets[id]
	var verb: String={"shop":"greet","npc":"talk","bench":"sit","bed":"rest","home_door":"door"}[t.kind]
	network_interaction_pending=true
	var result: Dictionary=await session.request_online(verb,{"target":id})
	network_interaction_pending=false
	if not result.get("ok",false):hud.notify(str(result.get("message","稍等一下吧。")));return
	if t.kind=="bed":enter_sleep(true)
	elif t.kind=="bench":
		var seats=preload("res://scripts/city/seating.gd");var slot:=int(session.state().get("net_pose",{}).get("slot",0));bunny.sit_on_surface(seats.seat(t.node,slot));nap_exit=seats.exit_position(t.node,slot);nap_active=true;bunny.play_action(t.node.get_meta("rest_action","nap"),INF)
	elif t.kind in ["npc","shop"] and result.has("line"):
		if not ConversationAccess.can_talk(self,bunny,t):
			if t.kind=="npc":session.dispatch("end_talk",{"target":id})
			return
		open_conversation(id,result.line)

func optimize_npc(n: CharacterBody3D) -> void:
	var brows: Node3D=n.get_node_or_null("Visual/Head/FixedEyebrows")
	if brows==null or brows.get_child_count()==0:return
	var species: String=n.rig_profile.species_id
	var ink: Material=brows.get_child(0).material_override
	if not resident_brows.has(species):
		var strokes:=SurfaceTool.new()
		strokes.begin(Mesh.PRIMITIVE_TRIANGLES)
		for part in brows.get_children():
			if part is MeshInstance3D:strokes.append_from(part.mesh,0,part.transform)
		resident_brows[species]=strokes.commit()
	for part in brows.get_children():
		brows.remove_child(part)
		part.queue_free()
	var combined:=MeshInstance3D.new()
	combined.mesh=resident_brows[species]
	combined.material_override=ink
	combined.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	brows.add_child(combined)
func setup_occluders() -> void:
	var fade_shader: Shader=load("res://assets/shaders/occlusion_fade.gdshader")
	var trees: Array=scenery.get_children()+scenery.find_children("PublicTree*","Node3D",true,false)
	for tree_ in trees:
		if not str(tree_.name).begins_with("Tree") and not str(tree_.name).begins_with("PublicTree"):continue
		var materials: Array[ShaderMaterial]=[]
		var copies: Dictionary={}
		for mesh_ in tree_.find_children("*","GeometryInstance3D",true,false):
			if mesh_.material_override is ShaderMaterial and mesh_.material_override.shader in [fade_shader,preload("res://assets/shaders/tree_bark.gdshader"),preload("res://assets/shaders/coastal_foliage.gdshader"),preload("res://assets/shaders/coastal_orchard.gdshader")]:
				var copy: ShaderMaterial=mesh_.material_override.duplicate()
				mesh_.material_override=copy;materials.append(copy)
				continue
			if not mesh_.material_override is StandardMaterial3D: continue
			var old: StandardMaterial3D=mesh_.material_override
			var id:=old.get_instance_id()
			if not copies.has(id):
				var material:=ShaderMaterial.new()
				material.shader=fade_shader
				material.set_shader_parameter("tint",old.albedo_color)
				material.set_shader_parameter("vertex_tint",old.vertex_color_use_as_albedo)
				copies[id]=material
				materials.append(material)
			mesh_.material_override=copies[id]
		occluders.append({"point":tree_.get_node("Crown").global_position,"materials":materials,"alpha":1.0,"target":1.0})
	# Small placeable roofs use their own material copies and moving local center.
	for fixture in scenery.get_children():
		if not fixture.has_meta("occlusion_section"): continue
		var section: Node3D=fixture.get_node(fixture.get_meta("occlusion_section"))
		var materials: Array[ShaderMaterial]=[]
		for mesh_ in section.find_children("*","MeshInstance3D",true,false):
			if not mesh_.material_override is ShaderMaterial: continue
			var material: ShaderMaterial=mesh_.material_override.duplicate()
			mesh_.material_override=material;materials.append(material)
		occluders.append({"anchor":fixture,"local_point":fixture.get_meta("occlusion_center"),"point":Vector3.ZERO,"radius_squared":2.89,"materials":materials,"alpha":1.0,"target":1.0})
func update_occluders(delta: float) -> void:
	occlusion_timer+=delta
	var check_overlap:=occlusion_timer>=.06
	if check_overlap: occlusion_timer=0
	var start:=bunny.get_global_transform_interpolated().origin+Vector3(0,1.7,0)
	var ray:=camera.position-start
	var ray_length:=maxf(.01,ray.length_squared())
	for tree_ in occluders:
		if check_overlap:
			if tree_.has("anchor"): tree_.point=tree_.anchor.to_global(tree_.local_point)
			var u:=clampf((tree_.point-start).dot(ray)/ray_length,0,1)
			var obscures: bool=u>.05 and tree_.point.distance_squared_to(start+ray*u)<float(tree_.get("radius_squared",7.29))
			tree_.target=0.0 if obscures else 1.0
		var alpha: float=move_toward(tree_.alpha,tree_.target,delta*3.2)
		if is_equal_approx(alpha,tree_.alpha): continue
		tree_.alpha=alpha
		for material in tree_.materials: material.set_shader_parameter("opacity",alpha)

func facility_access(id: String) -> bool:
	var target: Dictionary=targets.get(id,{})
	if target.get("kind","") not in ["kitchen","well","workshop"] or not target.has("node"):return id=="kitchen"
	var node: Node3D=target.node
	if not is_instance_valid(node) or bunny.global_position.distance_to(target.position)>3.3:return false
	if node.has_meta("storey") and preload("res://scripts/building/storeys.gd").at_height(bunny.position.y-float(node.get_meta("storey_base",0.)))!=int(node.get_meta("storey")):return false
	if absf(bunny.position.y-node.global_position.y)>1.25:return false
	if not FurnitureAccess.clear_segment(self,node,bunny,bunny.global_position+Vector3.UP,target.position+Vector3.UP):return false
	return not preload("res://scripts/city/local_landing.gd").find(self,node.get_node("WorkAnchor").global_position,bunny,false).is_empty()

func dining_access(id: String,chair: String) -> bool:
	return preload("res://scripts/city/dining_service.gd").accessible(self,id,chair)

func activity_access(id: String,kind: String) -> bool:
	return activity_reachable(bunny,id,kind)
func activity_reachable(actor: CharacterBody3D,id: String,kind: String) -> bool:
	if kind=="bed":
		var row: Dictionary=targets.get(id,{})
		return row.get("kind","")=="bed" and FurnitureAccess.reachable(self,row.node,actor,2.)
	return preload("res://scripts/city/room_activities.gd").reachable(self,actor,id,kind)
func interact_with_activity(id: String,kind: String) -> void:
	match kind:
		"footwork":
			if not activity_access(id,kind):return
			var now:=Time.get_ticks_msec()
			var last:=int(get_meta("practice_beat",0))
			var step:=int(get_meta("practice_step",0))
			if last==0 or now-last>1500 or step==4:
				step=0;hud.notify("起式。跟着四拍鼓声踏步，每拍按一次 E。")
				for beat in range(1,5):
					var timer:=get_tree().create_timer(beat*.65)
					timer.timeout.connect(func():
						if is_instance_valid(bunny) and activity_access(id,kind):play_tone(138.,.16,.37),CONNECT_ONE_SHOT)
			elif absi(now-last-650)<230:
				step+=1;hud.notify(["","定步 · 一","转身 · 二","收势 · 三","四拍合步，练成一轮梅花步！"][step]);play_tone(260.+step*48.,.16,.24)
				bunny.trigger_emote("laugh")
			else:
				hud.notify("步子偏了，听下一拍再试。");step=0
			set_meta("practice_step",step);set_meta("practice_beat",now)
		"chime":
			if not activity_access(id,kind):return
			var index:=int(get_meta("chime_note",0));var tones: Array=[261.63,293.66,329.63,392.,440.]
			play_tone(tones[index],.92,.18);play_tone(tones[index]*2.01,.45,.065)
			set_meta("chime_note",(index+1)%5);hud.notify(["宫","商","角","徵","羽"][index])
		"read":
			var pages:=["舟子在页角画了一只鹭。顺着它的喙望去，水榭就在东桥那边。","今日织记：棉布取其柔，苎麻取其挺。合裁成衣，裙摆才撑得住绣线。","工匠随笔：先备桦木和铁料，打好工具，再进城外采香樟和青玉。"]
			var page:=int(get_meta("journal_page",0));hud.notify(pages[page]);set_meta("journal_page",(page+1)%pages.size())
		"stamp":
			if not id.begins_with("snow_stamp:"):
				hud.notify("印章沾好了印泥。雪镇沿路的三枚印章才会写进踏雪图册。")
				return
			if await request_room_activity("stamp",id):
				var sparkle: Node3D=preload("res://scripts/city/reward_sparkle.gd").new()
				add_child(sparkle);sparkle.global_position=target_position(id)+Vector3.UP*.8
				play_tone(760,.15,.12)
		"hearth","tea","bakery":
			var result:=begin_action({"hearth":"warm","tea":"brew_tea","bakery":"bake"}[kind],id)
			if not result.ok and result.get("message","")!="":hud.notify(result.message)
		_:
			hud.activity_target=id
			hud.open_panel(kind)
func finish_snow_trail() -> void:
	if await request_room_activity("claim_trail",hud.activity_target):hud.rebuild()
func request_room_activity(verb: String,id: String) -> bool:
	if network_interaction_pending:return false
	if session.is_online():
		network_interaction_pending=true
		var result: Dictionary=await session.request_online(verb,{"target":id})
		network_interaction_pending=false
		hud.notify(str(result.get("message","")))
		return result.get("ok",false)
	session.set_player_position(bunny.global_position)
	return session.dispatch(verb,{"target":id}).ok
