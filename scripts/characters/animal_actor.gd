extends CharacterBody3D
signal wardrobe_changed
# Distant neighbourhood residents still walk and interact on every physics tick.
var distant_pose_interval:=0.
var distant_pose_elapsed:=0.
const Meal=preload("res://scripts/city/meal_timeline.gd")
const SleepPose=preload("res://scripts/characters/sleep_pose.gd")
const EmoteMotion=preload("res://scripts/characters/emote_motion.gd")
const CatEmoteEyes = preload("res://scripts/characters/cat_emote_eyes.gd")
const EmoteFace=preload("res://scripts/characters/emote_face.gd")
const EmoteEffects=preload("res://scripts/characters/emote_effects.gd")
## Shared semantic rig: four limb pivots, head, eyes, mouth and wearable slots.
@export var rig_profile: Resource = preload("res://config/animals/bunny.tres")
signal movement_predicted(direction: Vector3,jump: bool,running: bool)
signal landed
var visual: Node3D
var head: Node3D
var eyes: Node3D
var mouth: Node3D
var left_arm: Node3D
var right_arm: Node3D
var left_leg: Node3D
var right_leg: Node3D
var ears: Array[Node3D] = []
var mood_label: Label3D
var held_cup: Node3D
var held_work: Node3D
var clock := 0.0
var step_phase := 0.0
var gait_blend := 0.0
var run_blend := 0.0
var blink_in := 4.8
var blink_time := -1.0
var action := ""
var action_time := 0.0
var action_length := 0.0
var emote := ""
var emote_age := 0.0
var dialogue_gesture := false
var emote_revision := 0
var network_emote_revision := -1
var emote_shift := Vector2.ZERO
var emote_turn := 0.0
var emote_stretch := 0.0
var visual_rest_scale := Vector3.ONE
const DanceRig := preload("res://scripts/characters/dance_rig.gd")
var dance_rig: DanceRig
var emote_aiming := false
var cat_eye_pose: CatEmoteEyes
var emote_face: EmoteFace
var emote_effects: EmoteEffects
var walking := false
# Input drives the gait on ice; horizontal velocity has its own inertia.
var ice_inertia:=false
var animation_speed:=-1.0
var meal_item:=""
var meal_origin:=Vector3.INF
var meal_elapsed:=-1.0
var meal_duration:=6.0
var seated := false
var bath_pose_offset := 0.0
var was_on_floor := true
var facing := 0.0
var walking_intent:=Vector2.ZERO
var can_move := true
const PLAYER_WALK_SPEED:=3.5
var move_speed := PLAYER_WALK_SPEED
var speed_multiplier := 1.0
var run_speed_multiplier := 1.0
var stamina_fraction:=1.0
var run_enabled:=false
enum SprintPress { IDLE, TOGGLED, SHORTCUT }
var sprint_press := SprintPress.IDLE
var is_running:=false
var leg_rest_left:=Vector3.ZERO
var leg_rest_right:=Vector3.ZERO
var arm_rest_left:=Vector3.ZERO
var arm_rest_right:=Vector3.ZERO
var floor_query: PhysicsRayQueryParameters3D
var step_floor_offset:=.005
const SPRINT_MULTIPLIER := 1.7
var world: Node3D
var sleeping:=false
var work_align_active:=false
var work_position:=Vector3.ZERO
var head_rest_position:=Vector3.ZERO
var sleep_collision_layer:=2
var network_controlled:=false
var network_direction:=Vector3.ZERO
var network_jump:=false
var network_replica:=false
var network_grounded:=true
var network_client_prediction:=false
var network_sequenced:=false
var network_generation:=1
var network_ack:=0
var server_resident := false
var network_received:=0
var network_queue: Array=[]
var network_budget:=0.0
var network_idle:=0.0
var network_restore_grounded: Variant=null
var presentation_offset:=Vector3.ZERO
var presentation_applied:=Vector3.ZERO
const INPUT_STEP:=1.0/60.0
func reset_network_motion() -> void:
	network_generation+=1;network_ack=0;network_received=0;network_queue.clear();network_budget=0
	network_direction=Vector3.ZERO;network_jump=false;ice_inertia=false;animation_speed=-1.
func movement_state() -> Dictionary:
	return {"position":[position.x,position.y,position.z],"velocity":[velocity.x,velocity.y,velocity.z],"grounded":is_on_floor(),"ice_inertia":ice_inertia,"animation_speed":animation_speed}
func restore_movement_state(value: Dictionary) -> void:
	var p: Array=value.position;var v: Array=value.velocity
	position=Vector3(p[0],p[1],p[2]);velocity=Vector3(v[0],v[1],v[2])
	network_restore_grounded=bool(value.get("grounded",false));was_on_floor=network_restore_grounded
	ice_inertia=bool(value.get("ice_inertia",false));animation_speed=float(value.get("animation_speed",-1.))


func _ready() -> void:
	visual = $Visual
	visual_rest_scale = visual.scale
	head = $Visual/Head
	head_rest_position=head.position
	eyes = $Visual/Head/Eyes
	mouth = $Visual/Head/Mouth
	left_arm = $Visual/LeftArm
	right_arm = $Visual/RightArm
	left_leg = $Visual/LeftLeg
	right_leg = $Visual/RightLeg
	ears = [$Visual/Head/LeftEar, $Visual/Head/RightEar]
	mood_label = $Mood
	held_cup = $Visual/RightArm/Cup
	leg_rest_left=left_leg.position
	leg_rest_right=right_leg.position
	arm_rest_left=left_arm.position
	arm_rest_right=right_arm.position
	facing = visual.rotation.y
	floor_query=PhysicsRayQueryParameters3D.new()
	floor_query.collision_mask=8
	for child in get_children():
		if not child is CollisionShape3D or child.disabled:continue
		var half_height:=0.0
		if child.shape is BoxShape3D:half_height=child.shape.size.y*.5
		elif child.shape is CapsuleShape3D or child.shape is CylinderShape3D:half_height=child.shape.height*.5
		elif child.shape is SphereShape3D:half_height=child.shape.radius
		step_floor_offset=maxf(step_floor_offset,half_height-child.position.y+safe_margin+.004)

func toggle_run() -> void:
	run_enabled=not run_enabled
# Shift alone toggles on key-down. A framing/build/photo chord can arrive
# either before or after the physics tick that saw that same Shift press.
func consume_shift_shortcut() -> void:
	if Input.is_action_pressed("sprint"):
		if sprint_press==SprintPress.TOGGLED:
			toggle_run()
		sprint_press = SprintPress.SHORTCUT

func can_emote() -> bool:
	return can_move and not seated and not sleeping and action.is_empty() and is_on_floor() and not walking

func trigger_emote(id: String) -> void:
	if emote == id and not EmoteMotion.is_short(id):
		if EmoteMotion.is_dance(id):
			stop_emote()
		return
	stop_emote()
	emote = id
	emote_age = 0.0
	emote_revision += 1

func play_dialogue_gesture(id: String) -> void:
	if dialogue_gesture:stop_emote()
	if id.is_empty() or sleeping or seated:return
	# A greeting interrupts handwork. A seated resident keeps the seated pose.
	play_action("",0.)
	trigger_emote(id)
	dialogue_gesture = true

func advance_emote(delta: float) -> void:
	if emote.is_empty():return
	emote_age += delta
	if not can_move or not action.is_empty() or seated or sleeping or ((dialogue_gesture or EmoteMotion.is_short(emote)) and emote_age >= EmoteMotion.SHORT_TIME):
		stop_emote()

func stop_emote() -> void:
	dialogue_gesture = false
	if emote.is_empty():
		return
	if dance_rig != null:
		dance_rig.release()
		dance_rig = null
	emote = ""
	emote_age = 0.0
	emote_revision += 1
	if emote_aiming:
		left_arm.scale = Vector3.ONE
		right_arm.scale = Vector3.ONE
		emote_aiming = false

func sync_emote(row: Dictionary) -> void:
	var revision := int(row.get("emote_revision", 0))
	if revision <= network_emote_revision:
		return
	network_emote_revision = revision
	var id := str(row.get("emote", ""))
	stop_emote()
	if EmoteMotion.is_known(id):
		emote = id
		dialogue_gesture = row.get("npc",false)
		emote_age = float(row.get("emote_age", 0.0))

func play_action(kind: String, duration: float, symbol: String = "") -> void:
	stop_emote()
	action = kind
	action_time = 0.0
	action_length = duration
	if server_resident:
		return
	mood_label.text = symbol
	held_cup.visible = kind == "tea"
	if kind in preload("res://scripts/jade/handwork.gd").POSES:
		if is_instance_valid(held_work) and held_work.get_meta("pose")!=kind:
			held_work.free()
		if not is_instance_valid(held_work):
			held_work=preload("res://scripts/jade/handwork.gd").create(right_arm,rig_profile.grip_offset,kind)
		held_work.visible=true

func sit_on(seat: Transform3D) -> void:
	stop_emote()
	seated = true
	ice_inertia=false;animation_speed=-1.
	can_move = false
	walking = false
	velocity = Vector3.ZERO
	global_position = seat.origin
	reset_physics_interpolation()
	set_visual_heading(seat.basis.get_euler().y)
	facing = visual_heading()

func sit_on_surface(seat: Transform3D) -> void:
	seat.origin.y-=rig_profile.body_center.y-rig_profile.body_radii.y-.018
	sit_on(seat)

func sit_in_bath(seat: Transform3D, water_y: float) -> void:
	update_bath_depth(seat.origin.y, water_y)
	sit_on(seat)

func update_bath_depth(anchor_y: float, water_y: float) -> void:
	# The feet anchor remains the same for physics and network snapshots. Short
	# necks and rounded chins need different resting heights at the actual water.
	var chin_y: float = rig_profile.head_center.y - rig_profile.head_radii.y
	var collar_y := minf(rig_profile.neck_center.y, chin_y)
	bath_pose_offset = water_y + .012 - anchor_y - collar_y

func stand_up(exit_position: Vector3) -> void:
	stop_emote()
	ice_inertia=false;animation_speed=-1.
	sleeping=false
	collision_layer=sleep_collision_layer
	action="";mood_label.text="";eyes.scale.y=1;head.position=head_rest_position
	visual.rotation.x=0;visual.rotation.z=0
	seated = false
	can_move = true
	velocity = Vector3.ZERO
	global_position = exit_position
	reset_physics_interpolation()
func lie_in_bed(bed: Node3D) -> void:
	sleep_collision_layer=collision_layer;collision_layer=0
	var pose:=SleepPose.layout(rig_profile)
	sit_on(Transform3D(bed.global_basis,bed.to_global(pose.root)))
	sleeping=true;run_enabled=false;is_running=false
	play_action("sleep",INF)
	visual.rotation.x=SleepPose.BODY_ANGLE
	head.position=pose.head;head.rotation=Vector3(SleepPose.HEAD_ANGLE,0,0)

func _physics_process(delta: float) -> void:
	# Authority advances resident actions and collision, and sends those states.
	# The clients animate faces, limbs and props from the replicated action.
	if server_resident:
		advance_emote(delta)
		if not action.is_empty():
			action_time += delta
			if action_time >= action_length:
				action = ""
		return
	if distant_pose_interval>0. and world==null:
		# The town driver keeps a hidden resident walking. A neutral, offscreen
		# rig only needs its pose clock until it becomes visible again.
		if not visible and action.is_empty() and emote.is_empty():
			clock+=delta
			distant_pose_elapsed=0.
			return
		distant_pose_elapsed+=delta
		if distant_pose_elapsed<distant_pose_interval and (action=="" or action_time+distant_pose_elapsed<action_length):return
		delta=distant_pose_elapsed
		distant_pose_elapsed=0.
	visual.position-=presentation_applied;presentation_applied=Vector3.ZERO
	presentation_offset*=exp(-delta*14)
	animate_pose(delta)
	presentation_applied=presentation_offset;visual.position+=presentation_applied
	if network_replica or world==null:return
	if network_sequenced:
		network_idle+=delta
		network_budget=minf(120,network_budget+delta*60)
		var count_: int=mini(8,mini(network_queue.size(),int(network_budget)))
		for i in range(count_):
			network_idle=0
			var input: Dictionary=network_queue.pop_front();network_budget-=1
			run_enabled=bool(input.running)
			simulate_movement(INPUT_STEP,Vector3(input.direction[0],0,input.direction[2]),bool(input.jump),false)
			network_ack=int(input.seq)
		if count_==0 and network_idle>.3:simulate_movement(delta,Vector3.ZERO,false,false)
		return
	var text_entry: bool=world.has_method("is_text_entry_active") and world.is_text_entry_active()
	if not network_controlled and Input.is_action_just_pressed("sprint") and sprint_press!=SprintPress.SHORTCUT and can_move and action=="" and not world.paused and not text_entry:
		toggle_run()
		sprint_press = SprintPress.TOGGLED
	if not Input.is_action_pressed("sprint"):
		sprint_press = SprintPress.IDLE
	var axis:=Input.get_vector("move_left","move_right","move_up","move_down")
	var yaw: float=world.yaw
	var direction:=Vector3(cos(yaw),0,-sin(yaw))*axis.x+Vector3(sin(yaw),0,cos(yaw))*axis.y
	if network_controlled:direction=network_direction
	var jump: bool=network_jump if network_controlled else Input.is_action_just_pressed("jump")
	if network_client_prediction and not world.session.test_mode and not DisplayServer.window_is_focused():direction=Vector3.ZERO;jump=false
	if not can_move or action!="" or world.paused or text_entry:direction=Vector3.ZERO;jump=false
	simulate_movement(delta,direction,jump,true)
	network_jump=false
	if network_client_prediction:movement_predicted.emit(direction,jump,run_enabled)
func simulate_movement(delta: float,direction: Vector3,jump: bool,feedback: bool=true,replay: bool=false) -> void:
	is_running=false
	if seated:velocity=Vector3.ZERO;walking=false;walking_intent=Vector2.ZERO;return
	var text_entry: bool=world.has_method("is_text_entry_active") and world.is_text_entry_active()
	if not can_move or action!="" or (not replay and (world.paused or text_entry)):direction=Vector3.ZERO;jump=false
	direction=direction.limit_length(1)
	walking_intent=Vector2(direction.x,direction.z)
	if not replay and not emote.is_empty() and (direction.length_squared()>.01 or jump):stop_emote()
	var grounded: bool=is_on_floor() if network_restore_grounded==null else bool(network_restore_grounded)
	network_restore_grounded=null
	if work_align_active:
		var offset:=work_position-global_position;offset.y=0
		if offset.length()<.035 or action=="": work_align_active=false
		else: direction=offset.normalized()
	var base_speed:=move_speed*speed_multiplier
	var target_speed := minf(2.4,global_position.distance_to(work_position)*12.0) if work_align_active else base_speed*(SPRINT_MULTIPLIER*run_speed_multiplier if run_enabled else 1.0)
	var input_moving:=direction.length_squared()>.01
	if grounded:ice_inertia=world.has_method("is_ice_surface") and world.is_ice_surface(global_position)
	var sliding: bool=ice_inertia and can_move and action=="" and not work_align_active and not world.paused
	var acceleration := 20.0 if input_moving else 24.0
	if sliding:
		# Leaving the ice in a jump preserves horizontal momentum. Air steering
		# is gradual; releasing the key in flight applies no artificial brake.
		acceleration=(2.3 if input_moving else 0.) if not grounded else world.movement_acceleration(global_position,input_moving)
		var planar:=Vector2(velocity.x,velocity.z).move_toward(Vector2(direction.x,direction.z)*target_speed,acceleration*delta)
		velocity.x=planar.x;velocity.z=planar.y
	else:
		velocity.x = move_toward(velocity.x,direction.x*target_speed,acceleration*delta)
		velocity.z = move_toward(velocity.z,direction.z*target_speed,acceleration*delta)
	if direction.length()>.1 and not (action=="water" and work_align_active):
		facing = atan2(direction.x,direction.z)
		set_visual_heading(lerp_angle(visual_heading(),facing,1.0-exp(-delta*12.0)))
	if not grounded: velocity.y -= 18.0*delta
	if jump and grounded and action=="" and (replay or not world.paused):
		velocity.y = 7.0
		if feedback:world.play_tone(510.0,.08,.15)
	if not world.can_walk(global_position+Vector3(velocity.x,0,velocity.z)*delta):
		var along: Vector3=world.along_shore_velocity(global_position,velocity,delta) if world.has_method("along_shore_velocity") else Vector3.ZERO
		velocity.x=along.x
		velocity.z=along.z
	if world.has_method("move_on_shore"):
		world.move_on_shore(self,delta,grounded)
	else:
		move_on_ground(delta,grounded)
	if feedback and not was_on_floor and is_on_floor():
		landed.emit()
		if action=="": mood_label.text = ""
	was_on_floor = is_on_floor()
	var speed := Vector2(velocity.x,velocity.z).length()
	animation_speed=target_speed if sliding and input_moving else (0. if sliding else -1.)
	walking = input_moving if sliding else speed>.2
	var gait_speed:=animation_speed if animation_speed>=0. else speed
	is_running=run_enabled and input_moving and gait_speed>base_speed*1.05 and can_move and action=="" and not world.paused
	if walking and is_on_floor():
		var pace := clampf((gait_speed-base_speed)/maxf(.01,base_speed*(SPRINT_MULTIPLIER*run_speed_multiplier-1)),0,1)
		var rate := 8.6*minf(gait_speed/base_speed,1.0)+1.6*pace
		var next_phase := step_phase+delta*rate
		if feedback and int(step_phase/PI)!=int(next_phase/PI): world.footstep(global_position)
		step_phase = fmod(next_phase,TAU*100)
	if global_position.y < -8.0:
		global_position=world.respawn_position();velocity=Vector3.ZERO;reset_physics_interpolation()

func move_on_ground(delta: float,grounded_state: Variant=null) -> void:
	var grounded: bool=is_on_floor() if grounded_state==null else bool(grounded_state)
	var horizontal:=Vector3(velocity.x,0,velocity.z)
	if grounded and velocity.y<=0 and horizontal.length_squared()>.01:
		var direction:=horizontal.normalized();var ahead: Vector3=global_position+direction*rig_profile.step_probe_distance
		var right:=Vector3(-direction.z,0,direction.x);var width_: float=maxf(rig_profile.body_radii.x,rig_profile.body_radii.z)*.85+.02;var rise:=0.
		# A diagonal body's leading corner reaches a threshold before its center
		# ray does. Sample the foot width while keeping the same step/clearance cap.
		for side in [0.,-width_,width_]:
			floor_query.from=ahead+right*side+Vector3(0,.38,0);floor_query.to=ahead+right*side-Vector3(0,.12,0)
			var hit:=get_world_3d().direct_space_state.intersect_ray(floor_query)
			if hit.is_empty() or hit.normal.y<=cos(floor_max_angle):continue
			var height_: float=hit.position.y+step_floor_offset-global_position.y
			if height_>.006 and height_<.32:rise=maxf(rise,height_)
		if rise>0. and not test_move(global_transform,Vector3.UP*rise):global_position.y+=rise
	move_and_slide()
func animate_pose(delta: float) -> void:
	left_arm.position=arm_rest_left
	right_arm.position=arm_rest_right
	clock += delta
	advance_emote(delta)
	if not emote.is_empty() and rig_profile.species_id == "bunny":
		# The rabbit's eyes and brows keep their neutral appearance during gestures.
		eyes.scale.y = 1.0
		blink_time = -1.0
	else:
		blink_in -= delta
		if blink_in<=0:
			blink_time = 0
			blink_in = randf_range(4.5,8.0)
		if blink_time>=0:
			blink_time += delta
			var blink_end := .18
			if action == "spa_bathe":
				blink_end = .55
				var openness := 1.0 - smoothstep(.0, .18, blink_time) + smoothstep(.25, blink_end, blink_time)
				eyes.scale.y = maxf(.06, openness)
			else:
				eyes.scale.y = clampf(absf(blink_time-.09)/.09,.06,1)
			if blink_time >= blink_end:
				blink_time = -1
				eyes.scale.y = 1
	if not network_controlled and EmoteMotion.Score.DURATIONS.has(emote):
		if dance_rig == null:
			dance_rig = DanceRig.new(self)
			mouth.scale = Vector3.ONE
			update_emote_expression(0.)
		dance_rig.apply(emote,emote_age)
		return
	var grounded:=network_grounded if network_replica else is_on_floor()
	var moving := walking and grounded and not seated and (action=="" or work_align_active)
	var speed := animation_speed if animation_speed>=0. else Vector2(velocity.x,velocity.z).length()
	var pace := clampf((speed-move_speed*speed_multiplier)/(move_speed*speed_multiplier*(SPRINT_MULTIPLIER*run_speed_multiplier-1)),0,1) if moving else 0.0
	gait_blend = move_toward(gait_blend,1.0 if moving else 0.0,delta*8)
	run_blend = move_toward(run_blend,pace,delta*5)
	var stride := sin(step_phase)*gait_blend
	var arm_swing: float=lerpf(.52,.90,run_blend)*rig_profile.stride_scale
	var leg_swing: float=lerpf(.62,1.04,run_blend)*rig_profile.stride_scale
	var arm_l := Vector3(stride*arm_swing,0,-.025)
	var arm_r := Vector3(-stride*arm_swing,0,.025)
	var leg_l := Vector3(-stride*leg_swing,0,0)
	var leg_r := Vector3(stride*leg_swing,0,0)
	var bob := lerpf((.006+sin(clock*1.7)*.006),lerpf(absf(cos(step_phase))*.022,absf(sin(step_phase))*.025,run_blend),gait_blend)
	var roll := stride*lerpf(.018,.027,run_blend)
	var lean := lerpf(.025,.075,run_blend)*gait_blend
	var head_roll := -roll*.55
	if world!=null and not grounded and not seated and action=="":
		arm_l.z=-.48;arm_r.z=.48
		arm_l.x=-.10;arm_r.x=-.10
		bob=0;lean=.015
	mouth.scale = Vector3.ONE
	mood_label.position.y = rig_profile.mood_height+sin(clock*3)*.045
	if action!="":
		action_time += delta
		var t := action_time
		match action:
			"plant", "water", "weed", "gather_stone", "gather_copper", "gather_wood", "gather_branch":
				lean = .23 if action in ["plant","gather_branch"] else .10
				arm_r.x = -1.05 + sin(t*7.0)*(.40 if action.begins_with("gather") else .12)
				arm_l.x = -.65 if action=="plant" else -.16
				roll = sin(t*5)*.018
			"cook":
				arm_r.x=-1.10+sin(t*4.5)*.20
				arm_r.z=.08+cos(t*4.5)*.10
				arm_l.x=-.85
				lean=.04
				roll=sin(t*2.5)*.012
			"forge_strike":
				var swing:=.5+.5*cos(t*5.4)
				arm_r.x=-.65-1.67*swing*swing
				arm_l.x=-.63;lean=.10+.08*(1.-swing);head_roll=-.07
			"draw_thread":
				var pull:=.5+.5*sin(t*3.7)
				arm_l=Vector3(-.91,.06,-.36)
				arm_r=Vector3(-.83,.11,.18+.62*pull);head_roll=.09
			"plane_wood","sort_seed":
				var reach:=.5+.5*sin(t*4.4)
				arm_l.x=-.81-.26*reach;arm_r.x=-.71-.64*reach
				lean=.12+.08*reach
				arm_r.z=.13 if action=="plane_wood" else .20+.22*cos(t*2.2)
			"read_scroll","bow":
				arm_l=Vector3(-1.05,.1,-.19);arm_r=Vector3(-1.11,-.10,.19)
				lean=.08 if action=="read_scroll" else .08+.22*sin(minf(t/2.4,1.)*PI)
				head_roll=.04*sin(t*2.)
			"refill":
				arm_r.x=-.65+sin(t*3)*.08;arm_l.x=-.25;lean=.08
			"eat":
				var phase:=Meal.sample(meal_elapsed if meal_elapsed>=0 else t,meal_duration)
				arm_r.x=lerpf(-.65,-1.8,phase.lift)
				arm_r.y=-.5*phase.lift
				arm_l.x=-.48
				leg_l.x=-1.10;leg_r.x=-1.10
				lean=-.015;roll=sin(t*2)*.006
				mouth.scale=Vector3(.72,1.+phase.chew*(.35+absf(sin(t*13))*.40),1.)
				right_arm.position=arm_rest_right+Vector3(-.045,-.075,.12)*smoothstep(0,.3,t)
				bob=0
			"spa_bathe","spa_sauna","spa_footbath","spa_sit","spa_massage","spa_rest":
				leg_l.x=-1.12
				leg_r.x=-1.06+.04*sin(t*1.45)
				arm_l=Vector3(-.32,0,-.13)
				arm_r=Vector3(-.29,0,.18)
				lean=-.08+.018*sin(t*1.3)
				head_roll=.048*sin(t*.67)
				if action=="spa_massage":bob+=.014*sin(t*21.);lean=-.18
				if action=="spa_rest":lean=-.72;leg_l.x=-.76;leg_r.x=-.70
				if action=="spa_bathe":arm_l.z=-.34;arm_r.z=.34
				if action=="spa_footbath":leg_r.x+=.18*sin(t*2.);leg_l.x-=.14*sin(t*2.)
			"spa_drink","spa_tea":
				var sip:=smoothstep(.12,.62,t)*(.55+.45*cos(t*1.75))
				arm_r=Vector3(-.74-sip*1.17,-.33*sip,.12)
				head_roll=-.05*sip;lean=-.06*sip
			"spa_shower","spa_cascade","spa_cool":
				var splash:=.5+.5*sin(t*2.2)
				arm_l=Vector3(-.68-.43*splash,0,-.18)
				arm_r=Vector3(-.65-.36*(1.-splash),0,.2)
				head_roll=.08*sin(t*2.2)
				if action=="spa_cool":arm_r.x=-2.12+1.63*smoothstep(.25,1.,fmod(t,3.));bob+=.04*splash
				if action=="spa_cascade":lean=.16;arm_l.x=-.46
			"spa_aroma","spa_wash":
				lean=.26+.035*cos(t*1.8);arm_l.x=-.99;arm_r.x=-1.06
				if action=="spa_wash":
					leg_l.x=-1.12;leg_r.x=-1.12
					arm_r.z=.28*sin(t*4.1);arm_l.x-=.26*sin(t*4.1)
			"warm":
				var reach:=smoothstep(0.,.6,t)*(1.-smoothstep(4.2,5.,t))
				lean=.13*reach;head_roll=sin(t*1.9)*.025
				arm_l=Vector3(-1.35*reach,-.2*reach,-.10)
				arm_r=Vector3(-1.42*reach,.22*reach,.10)
				arm_l.x+=sin(t*3.8)*.065*reach
				arm_r.x-=sin(t*3.8)*.065*reach
			"tea":
				arm_r.x = -1.52
				head_roll = -.045
				mouth.scale = Vector3(.56,1.7+sin(t*7)*.15,1)
				roll = sin(t*2)*.015
			"harvest_tree":
				arm_l.x=-1.7;arm_l.z=-.8
				arm_r.x=-1.7;arm_r.z=.8
				head_roll=sin(t*2)*.025
				bob=absf(sin(t*4))*.025
			"harvest":
				lean = sin(minf(t/1.2,1.0)*PI)*.55
				arm_l.x = -.9
				arm_r.x = -.9
				bob = absf(sin(t*7))*.05
			"snack":
				arm_r.x = -1.7
				arm_r.y = -.65
				arm_l.x = -.25
				mouth.scale = Vector3(.68,1.15+absf(sin(t*9))*.65,1)
				head_roll = sin(t*3)*.028
			"hold_court":
				leg_l.x=-1.15;leg_r.x=-1.15
				arm_l=Vector3(-.66,.13,-.12);arm_r=Vector3(-.66,-.13,.12)
				bob=0.
			"nap":
				leg_l.x = -1.22
				leg_r.x = -1.22
				arm_l.x = -.15
				arm_r.x = -.15
				lean = -.035
				roll = -.025
				head_roll = -.10
				bob = sin(t*1.5)*.003
			"sleep":
				arm_l=Vector3(0,0,.22);arm_r=Vector3(0,0,-.22)
				leg_l=Vector3.ZERO;leg_r=Vector3.ZERO
				lean=SleepPose.BODY_ANGLE;roll=0;head_roll=0;bob=0
				eyes.scale.y=.045
			"confused":
				head_roll = sin(minf(t,1.0)*PI*.5)*.19
			"celebrate":
				bob = absf(sin(t*5))*.28
				arm_l.z = -1.05
				arm_r.z = 1.05
				roll = sin(t*5)*.045
			"bell":
				arm_r.z = 1.1
				head_roll = .10
		if action_time>=action_length:
			action = ""
			mood_label.text = ""
			held_cup.visible = false
			mouth.scale = Vector3.ONE
	bob*=rig_profile.bob_scale
	if action == "spa_bathe":
		bob += bath_pose_offset
	lean*=rig_profile.tilt_scale
	if sleeping: lean=SleepPose.BODY_ANGLE
	roll*=rig_profile.tilt_scale
	var blend := 1.0-exp(-delta*18.0)
	var gesture: EmoteMotion.Pose
	var strength := 0.0
	if not network_controlled and not emote.is_empty():
		gesture = EmoteMotion.sample(emote, emote_age)
		strength = EmoteMotion.weight(emote, emote_age)
		arm_l = arm_l.lerp(gesture.left_arm, strength)
		arm_r = arm_r.lerp(gesture.right_arm, strength)
		leg_l = leg_l.lerp(gesture.left_leg, strength)
		leg_r = leg_r.lerp(gesture.right_leg, strength)
		lean = lerpf(lean, gesture.lean, strength)
		roll = lerpf(roll, gesture.roll, strength)
		head_roll = lerpf(head_roll, gesture.head_roll, strength)
		bob = lerpf(bob, gesture.lift, strength)
	pose_limb(left_arm,arm_l,blend)
	pose_limb(right_arm,arm_r,blend)
	pose_limb(left_leg,leg_l,blend)
	pose_limb(right_leg,leg_r,blend)
	var lift_phase:=cos(step_phase)
	var lift:=lerpf(.035,.12,run_blend)*gait_blend if moving else 0.0
	left_leg.position=leg_rest_left+Vector3(0,maxf(0,lift_phase)*lift,0)
	right_leg.position=leg_rest_right+Vector3(0,maxf(0,-lift_phase)*lift,0)
	if moving:
		var a: Vector3=visual.basis*(left_leg.position+left_leg.basis*rig_profile.leg_end)
		var b: Vector3=visual.basis*(right_leg.position+right_leg.basis*rig_profile.leg_end)
		var sole: float=minf(a.y,b.y)-rig_profile.leg_radius
		bob-=maxf(0,sole)*.55*run_blend
	var heading := visual_heading()
	if gesture != null or absf(emote_turn) > .0001:
		var turn := gesture.turn if gesture != null else 0.0
		emote_turn = wrapf(lerp_angle(emote_turn,turn,blend),-PI,PI)
		if gesture == null and absf(emote_turn) <= .0001:
			emote_turn = 0.0
		set_visual_heading(heading)
	if gesture != null or absf(emote_stretch) > .0001:
		emote_stretch = lerpf(emote_stretch,gesture.stretch*strength if gesture != null else 0.0,blend)
		if gesture == null and absf(emote_stretch) <= .0001:
			emote_stretch = 0.0
		visual.scale = visual_rest_scale * Vector3(1.-emote_stretch*.43,1.+emote_stretch,1.-emote_stretch*.43)
	visual.rotation.z = lerp_angle(visual.rotation.z,roll,blend)
	visual.rotation.x = lerp_angle(visual.rotation.x,lean,blend)
	head.rotation.z = lerp_angle(head.rotation.z,head_roll,1.0-exp(-delta*7))
	var head_pitch := SleepPose.HEAD_ANGLE if sleeping else -lean*.3
	if gesture != null:
		head_pitch = lerpf(head_pitch, gesture.head_pitch, strength)
		var support := emote_floor_offset()
		bob += strength * (support if gesture.grounded_pose else maxf(0.0, support))
		if gesture.paw_to_cheek > 0.0 or gesture.clap > .002:
			pose_emote_paws(gesture,strength)
		elif emote_aiming:
			left_arm.scale = Vector3.ONE
			right_arm.scale = Vector3.ONE
			emote_aiming = false
	head.rotation.x = lerp_angle(head.rotation.x,head_pitch,blend)
	if gesture != null or absf(head.rotation.y) > .0001:
		head.rotation.y = lerp_angle(head.rotation.y,gesture.head_yaw*strength if gesture != null else 0.,blend)
		if absf(head.rotation.y) < .0001:
			head.rotation.y = 0.
	visual.position.y = lerpf(visual.position.y,bob,blend)
	if gesture != null or emote_shift.length_squared() > .000001:
		emote_shift = emote_shift.lerp(gesture.shift * strength if gesture != null else Vector2.ZERO, blend)
		if emote_shift.length_squared() <= .000001:
			emote_shift = Vector2.ZERO
		var offset := Basis(Vector3.UP, visual.rotation.y) * Vector3(emote_shift.x, 0, emote_shift.y)
		visual.position.x = offset.x
		visual.position.z = offset.z
	ears[0].rotation.z = rig_profile.ear_rest.x+(sin(clock*2.1)*.012+stride*.02)*rig_profile.ear_motion
	ears[1].rotation.z = rig_profile.ear_rest.y+(sin(clock*2.1+.5)*.012-stride*.016)*rig_profile.ear_motion
	var flick := gesture.ear_flick * strength if gesture != null else 0.0
	for ear in ears: ear.rotation.x = lerpf(ear.rotation.x,(-run_blend*.10+sin(step_phase-.4)*gait_blend*.022+flick)*rig_profile.ear_motion,blend)
	if action=="harvest_tree": pose_tree_reach()
	if sleeping:
		eyes.scale.y=.045
		for ear in ears: ear.rotation.x=.30*rig_profile.ear_motion
	if rig_profile.tail_sway>0 and has_node("Visual/Tail"):
		$Visual/Tail.rotation.y=(sin(clock*1.4)+stride*.8)*rig_profile.tail_sway
	if is_instance_valid(held_work):held_work.visible=action==held_work.get_meta("pose")
	if held_cup.visible and action!="tea":held_cup.visible=false
	if held_cup.visible:
		var hand := right_arm.to_global(rig_profile.grip_offset)
		held_cup.global_transform = Transform3D(visual.global_basis,hand+visual.global_basis*Vector3(0,.12,.12))
	if gesture != null or emote_face != null or emote_effects != null:
		update_emote_expression(strength)

func visual_heading() -> float:
	return visual.rotation.y - emote_turn

func set_visual_heading(value: float) -> void:
	visual.rotation.y = value + emote_turn

func pose_emote_paws(gesture: EmoteMotion.Pose,strength: float) -> void:
	var radii: Vector3 = rig_profile.head_radii
	var grip: Vector3 = rig_profile.grip_offset
	emote_aiming = true
	if gesture.paw_to_cheek > 0.0:
		var cheek := head.to_global(Vector3(radii.x * .62, -radii.y * .53, radii.z * .85))
		aim_hand(right_arm,right_arm.to_global(grip).lerp(cheek,gesture.paw_to_cheek*strength))
	else:
		# Set a shared clap target just in front of the shoulders, clear of the muzzle.
		var center := Vector3(0,lerpf(1.03,1.52,gesture.clap_height),radii.z*.76+.19)
		var blend := gesture.clap*strength
		for side in [-1,1]:
			var arm := left_arm if side < 0 else right_arm
			var palm := arm.to_global(Vector3(grip.x*side,grip.y,grip.z))
			var target := visual.to_global(center+Vector3(side*.072,0,0))
			aim_hand(arm,palm.lerp(target,blend),side<0)

func update_emote_expression(strength: float) -> void:
	var expressive := EmoteMotion.is_expression(emote) and strength > .10
	var species: String = rig_profile.species_id
	var model_mouth := EmoteFace.uses_model_mouth(species,emote)
	if expressive and (not model_mouth or emote in ["thanks","bashful"]):
		if emote_face == null:
			emote_face = EmoteFace.new()
			emote_face.name = "EmoteFace"
			emote_face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			head.add_child(emote_face)
		eyes.visible = EmoteFace.uses_model_eyes(species,emote)
		mouth.visible = model_mouth
		emote_face.show_expression(species,emote)
	elif emote_face != null and emote_face.visible:
		emote_face.hide()
		eyes.show()
		mouth.show()
	if expressive and species=="cat_teacher" and (emote in EmoteMotion.SOCIAL or emote in EmoteMotion.ENCORES):
		if cat_eye_pose == null:
			cat_eye_pose = CatEmoteEyes.new(eyes)
		cat_eye_pose.pose(emote,strength)
	elif cat_eye_pose != null:
		cat_eye_pose.reset()
	if expressive:
		if emote_effects == null:
			emote_effects = EmoteEffects.new()
			emote_effects.name = "EmoteEffects"
			add_child(emote_effects)
		emote_effects.show_effect(emote)
		emote_effects.animate(self, emote_age, strength)
	elif emote_effects != null:
		emote_effects.hide()
	if emote == "laugh" and rig_profile.species_id == "bunny":
		var chuckle := .45 + .55 * absf(sin(emote_age * TAU * 3.))
		mouth.scale.y = 1.0 + .65 * strength * chuckle

# The physics capsule stays upright. Use the species' actual visual support
# points so sitting paws and a supine head meet the floor at any body tilt.
func emote_floor_offset() -> float:
	var basis := visual.basis
	var up := Vector3(basis.x.y, basis.y.y, basis.z.y)
	var body_size: Vector3 = rig_profile.body_radii
	var head_size: Vector3 = rig_profile.head_radii
	var sole: float = minf(up.dot(rig_profile.body_center) - (up * body_size).length(),
		up.dot(head.position) - ((head.basis.transposed() * up) * head_size).length())
	for limb in [left_leg, right_leg]:
		var foot: Vector3 = limb.transform * rig_profile.leg_end
		sole = minf(sole, up.dot(foot) - rig_profile.leg_radius)
	return .018 - sole

func align_work(target: Vector3,distance_: float) -> void:
	var away:=global_position-target;away.y=0
	if away.length()<distance_ or away.length()>distance_+.85: return
	work_position=target+away.normalized()*distance_;work_position.y=global_position.y
	work_align_active=true
func aim_hand(limb: Node3D,point: Vector3,left: bool=false) -> void:
	var grip: Vector3=rig_profile.grip_offset
	if left: grip.x=-grip.x
	var direction:=visual.to_local(point)-limb.position
	var stretch:=clampf(sqrt(maxf(.01,(direction.length_squared()-grip.x*grip.x-grip.z*grip.z)/(grip.y*grip.y))),.60,1.75)
	limb.scale=Vector3(1,stretch,1);grip.y*=stretch
	limb.quaternion=Quaternion(grip.normalized(),direction.normalized())
func pose_tree_reach() -> void:
	# Reach around the cheeks on an outward arc; raising straight through the
	# face would hide these deliberately simple, unjointed arms inside the head.
	var lift:=smoothstep(0,.30,action_time)
	for side in [-1,1]:
		var limb: Node3D=left_arm if side<0 else right_arm
		var rest:=arm_rest_left if side<0 else arm_rest_right
		limb.position=rest+Vector3(0,-.12,.08)*lift
		var raised:=Vector3(side*.70,.46+sin(action_time*5+side)*.055,.66).normalized()
		var direction:=Vector3(side*.16,-.98,.12).normalized().slerp(raised,lift)
		var point: Vector3=limb.position+direction*rig_profile.grip_offset.length()*lerpf(1.0,1.55,lift)
		aim_hand(limb,visual.to_global(point),side<0)
func pose_limb(limb: Node3D, angles: Vector3, blend: float) -> void:
	limb.quaternion = limb.quaternion.slerp(Quaternion.from_euler(angles),blend)
