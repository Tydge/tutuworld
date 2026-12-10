extends Node3D
const G=preload("res://scripts/geometry.gd")
const PAINT=["dc7554","3f9393","dbac49","8576ad"]
const Body = preload("res://scripts/kart/kart_body.gd")
const BODY_KIT=preload("res://assets/kart/chassis.res")
var rider: CharacterBody3D
var head_rest := Vector3.ZERO
var ear_rest: Array[Vector3] = []
var face_parts:Array[Node3D]=[]
var face_visible:=true
var lean := 0.
var pitch := 0.
var ear_drag := 0.
var hit_age := 1.
var hit_pitch := 0.
var hit_roll := 0.
var last_hit := 0
var pose_amount := 1.
var headlamp: SpotLight3D
var last_daylight:=-1.
const Track=preload("res://scripts/kart/track.gd")
var track:Track
var chassis:=Node3D.new()
var front_wheels: Array[Node3D]=[]
var exhaust: Array[MeshInstance3D]=[]
var skids: Array[CPUParticles3D]=[]
static var skid_mesh:SphereMesh
var engine:AudioStreamPlayer
var owned:=false
var initialized:=false

func build(c:Dictionary, player:bool, equipment:Dictionary={}, designs:Dictionary={}) -> void:
	owned=player
	add_child(chassis)
	var color:String=PAINT[int(c.slot)%4]
	G.mesh(chassis,BODY_KIT.get_meta("bodies")[color],Vector3.ZERO,null,"Coachwork")
	for sign_ in [-1.,1.]:
		G.ball(chassis,Vector3(sign_*.60,.66,1.19),Vector3(.19,.086,.08),G.mat("ffe4a2",.3,.6))
		for z in [-.86,.84]:
			var hub:=Node3D.new()
			chassis.add_child(hub)
			hub.position=Vector3(sign_*.91,.36,z)
			if z>0:front_wheels.append(hub)
			G.mesh(hub,BODY_KIT.get_meta("wheels")[str(sign_)+color],Vector3.ZERO,null,"Coachwork")
		exhaust.append(G.ball(chassis,Vector3(sign_*.51,.42,-1.62),Vector3(.14,.13,.43),G.mat("99f4ff",.3,1.9)))
		if DisplayServer.get_name()!="headless":
			var smoke:=CPUParticles3D.new()
			chassis.add_child(smoke)
			smoke.position=Vector3(sign_*.89,.14,-.9)
			smoke.local_coords=false
			smoke.emitting=false
			smoke.amount=18
			smoke.lifetime=.43
			smoke.direction=Vector3(sign_*.36,.24,-1)
			smoke.spread=25.
			smoke.gravity=Vector3(0,.8,0)
			smoke.initial_velocity_min=1.8
			smoke.initial_velocity_max=3.2
			smoke.scale_amount_min=.55
			smoke.scale_amount_max=1.
			if skid_mesh==null:
				skid_mesh=SphereMesh.new()
				skid_mesh.radius=.14
				skid_mesh.height=.23
				skid_mesh.radial_segments=6
				skid_mesh.rings=2
				skid_mesh.material=G.mat("f6cc8a")
			smoke.mesh=skid_mesh
			smoke.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			skids.append(smoke)
	rider=preload("res://scripts/characters/animal_factory.gd").create(c.species)
	chassis.add_child(rider)
	rider.set_physics_process(false)
	rider.collision_layer=0
	rider.collision_mask=0
	rider.position=Vector3(0,.27,-.31)
	rider.scale=Vector3.ONE*.71
	rider.visual.rotation.y=0
	head_rest=rider.head.rotation
	face_parts=[rider.eyes,rider.mouth]
	var brows:Node3D=rider.head.get_node_or_null("FixedEyebrows")
	if brows:face_parts.append(brows)
	for ear in rider.ears:ear_rest.append(ear.rotation)
	rider.left_leg.rotation.x=-1.12
	rider.right_leg.rotation.x=-1.12
	rider.left_arm.rotation.x=-.8
	rider.right_arm.rotation.x=-.8
	if not equipment.is_empty():preload("res://scripts/city/outfit.gd").apply(rider,equipment,designs)
	Body.fit_shadow(chassis,c.species,BODY_KIT.get_meta("rider_sphere"))
	if owned:
		headlamp=SpotLight3D.new()
		chassis.add_child(headlamp)
		headlamp.position=Vector3(0,.90,1.20)
		headlamp.rotation=Vector3(-.13,PI,0.)
		headlamp.light_color=Color("ffebc9")
		headlamp.spot_angle=38.
		headlamp.spot_range=21.
		headlamp.spot_attenuation=.72
		headlamp.shadow_enabled=false
	if not owned:
		var plate:=G.text3d(self,c.name,Vector3(0,2.25,0),26,Color("fff4dd"))
		if not c.bot: plate.auto_translate_mode=Node.AUTO_TRANSLATE_MODE_DISABLED
		plate.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		plate.outline_size=6
		plate.visibility_range_end=26.
	for flame in exhaust:flame.hide()
	if owned:
		engine=AudioStreamPlayer.new()
		engine.stream=sound(66.,.5,true)
		engine.bus="Environment"
		engine.volume_db=-30
		add_child(engine)
		engine.play()

static func sound(hz:float, seconds:float, loop:bool=false) -> AudioStreamWAV:
	var audio:=AudioStreamWAV.new()
	audio.format=AudioStreamWAV.FORMAT_16_BITS
	audio.mix_rate=22050
	var count:=roundi(seconds*audio.mix_rate)
	var data:=PackedByteArray()
	data.resize(count*2)
	for i in count:
		var phase:=TAU*hz*i/audio.mix_rate
		var envelope:=1. if loop else minf(1.,i/80.)*pow(1.-float(i)/count,1.4)
		var v:float=(sin(phase)+.34*sin(phase*2.)+.16*sin(phase*4.))*envelope
		data.encode_s16(i*2,roundi(v*15200))
	audio.data=data
	if loop:
		audio.loop_mode=AudioStreamWAV.LOOP_FORWARD
		audio.loop_end=count
	return audio

var correction_time:=0.
var correction_from:=0.
var correction_side:=Vector2.ZERO

# Keep the simulation authoritative. Ease only the residual visual error
# after input replay, without delaying the driver's next steering change.
var prediction_offset:=Vector2.ZERO
var prediction_yaw:=0.

func correct_prediction(before:Dictionary, car:Dictionary) -> void:
	if car.finished>=0. or car.out or car.get("away",false):
		prediction_offset=Vector2.ZERO
		prediction_yaw=0.
		return
	prediction_offset+=Vector2(before.p)-Vector2(car.p)
	prediction_yaw=wrapf(prediction_yaw+angle_difference(car.heading,before.heading),-PI,PI)
	if prediction_offset.length()>4.:
		prediction_offset=Vector2.ZERO
		prediction_yaw=0.
		reconcile(car)

func reconcile(car:Dictionary) -> void:
	var point:=Vector2(position.x,position.z)
	if point.distance_to(car.p)<1.5:return
	var road:=track.sample(point)
	correction_from=road.s
	correction_side=point-Vector2(road.point)
	correction_time=.8

func present(c:Dictionary,dt:float,snap:bool=false,race_time:float=-1.) -> void:
	var point:Vector2=c.p
	var heading:float=c.heading
	if owned and not snap and c.finished<0.:
		var decay:=exp(-dt*8.)
		prediction_offset*=decay
		prediction_yaw*=decay
		point+=prediction_offset
		heading+=prediction_yaw
	if c.finished>=0. and race_time>=c.finished:
		# Timing stops on the line. The visible kart rolls clear and parks in
		# its own spot so following finishers remain visible to the spectator.
		var t:=clampf((race_time-float(c.finished))/2.2,0.,1.)
		var lane:float=-5.8 if int(c.slot)%2==0 else 5.8
		var finish_side:=(point-track.at_distance(c.s)).dot(track.tangent_at(c.s).orthogonal())
		var s:float=c.s+(18.+5.*floori(float(c.slot)/2.))*(1.-(1.-t)*(1.-t))
		var exit_tangent:=track.tangent_at(s)
		point=track.at_distance(s)+exit_tangent.orthogonal()*lerpf(finish_side,lane,smoothstep(0.,1.,t))
		heading=lerp_angle(heading,exit_tangent.angle(),t)
	var destination:Vector3=track.xyz(point,.06+float(c.get("air",0.)))
	if correction_time>0. and not snap and c.finished<0.:
		correction_time=maxf(0.,correction_time-dt)
		var weight:=smoothstep(0.,1.,1.-correction_time/.8)
		var span:=wrapf(float(c.s)-correction_from,-track.length*.5,track.length*.5)
		var side:=correction_side.lerp(Vector2(c.p)-track.at_distance(c.s),weight)
		var p:=track.at_distance(correction_from+span*weight)+side
		destination=track.xyz(p,.06+float(c.get("air",0.)))
	var angle:=PI/2.-heading
	if not initialized or snap or position.distance_to(destination)>6.:
		position=destination
		rotation.y=angle
		initialized=true
	else:
		var weight:=1.-exp(-dt*(28. if owned else 18.))
		position=position.lerp(destination,weight)
		rotation.y=lerp_angle(rotation.y,angle,weight)
	var tangent:=Vector2.from_angle(c.course)
	var slope:=track.elevation(c.p+tangent)-track.elevation(c.p-tangent)
	var pitch_target:=-atan(slope*.5)
	if c.get("air",0.)>.025:pitch_target=-atan2(c.vertical_speed,maxf(c.speed,1.))
	chassis.rotation.x=lerpf(chassis.rotation.x,pitch_target,1.-exp(-dt*9.))
	chassis.rotation.z=lerpf(chassis.rotation.z,float(c.steer)*clampf(c.speed/23.,0,1)*(.085 if c.drifting else .04),1.-exp(-dt*9.))
	pose_driver(c,dt,snap)
	for wheel in front_wheels:wheel.rotation.y=-float(c.steer)*.27
	for flame in exhaust:
		flame.visible=c.boost>0. and c.finished<0 and not c.out
		flame.scale.z=.72 if c.boost_kind=="nitro" else .42
	var spinning:bool=c.drifting and c.get("air",0.)<.025 and c.speed>5 and c.finished<0 and not c.out
	for particles in skids:
		if particles.emitting!=spinning:particles.emitting=spinning
	if owned:
		engine.pitch_scale=.78+float(c.speed)*.056
		engine.volume_db=-32.+minf(c.speed,25.)*.31


func pose_driver(c:Dictionary,dt:float,snap:bool=false) -> void:
	var driving:bool=c.finished<0. and not c.out
	var speed:=clampf(float(c.speed)/14.,0.,1.) if driving else 0.
	var steer:=float(c.steer)*speed
	if c.drifting:steer=lerpf(steer,float(c.turn)*speed,.52)
	var thrust:=0.
	if driving and int(c.prev)&preload("res://scripts/kart/heat.gd").BRAKE:thrust=.13*speed
	elif driving and c.boost>0.:thrust=-.15
	elif driving and int(c.prev)&1:thrust=-.055*(1.-clampf(float(c.speed)/23.,0.,1.))
	var seq:=int(c.get("hit_seq",0))
	if snap or c.reset_cd>.95:
		lean=0.
		pitch=0.
		ear_drag=0.
		hit_age=1.
		last_hit=seq
	elif seq>last_hit:
		last_hit=seq
		hit_age=0.
		hit_pitch=c.get("hit_pitch",0.)
		hit_roll=c.get("hit_roll",0.)
	hit_age=minf(1.,hit_age+dt)
	# The first lobe dips towards contact, the smaller second lobe rebounds.
	var recoil:=sin(hit_age*21.)*exp(-hit_age*7.8)
	var follow:=1.-exp(-dt*9.)
	lean=lerpf(lean,steer,1.-exp(-dt*11.))
	pitch=lerpf(pitch,thrust,follow)
	var tip:=pitch+hit_pitch*recoil*.77+float(c.get("landing",0.))*.16
	var roll:=lean*(.13 if c.drifting else .092)+hit_roll*recoil*.48
	rider.visual.rotation=Vector3(tip*.29,-lean*.075,roll*.55)*pose_amount
	rider.head.rotation=head_rest+Vector3(tip*.82,-lean*.26,roll)*pose_amount
	rider.head.position=rider.head_rest_position+Vector3(-roll*.075,-absf(tip)*.035,tip*.11)*pose_amount
	rider.left_arm.rotation.x=-.8+(lean*.19+tip*.16)*pose_amount
	rider.right_arm.rotation.x=-.8+(-lean*.19+tip*.16)*pose_amount
	ear_drag=lerpf(ear_drag,tip,1.-exp(-dt*9.))
	for i in rider.ears.size():
		rider.ears[i].rotation=ear_rest[i]+Vector3((ear_drag-tip)*.72,0.,-roll*.26)*rider.rig_profile.ear_motion*pose_amount

# From the chase camera these small forward-facing details are fully hidden
# by the head. Bring them back before a profile or a front view is possible.
func face_camera(eye:Vector3) -> void:
	var front:Vector3=rider.head.global_basis.z.normalized()
	var facing:float=front.dot(rider.head.global_position.direction_to(eye))
	var show_face:bool=facing>-.60
	if show_face==face_visible:return
	face_visible=show_face
	for part in face_parts:part.visible=show_face

func set_daylight(day:float) -> void:
	if headlamp and not is_equal_approx(day,last_daylight):
		last_daylight=day
		headlamp.light_energy=2.1*(1.-smoothstep(.15,.72,day))
		headlamp.visible=headlamp.light_energy>.01
