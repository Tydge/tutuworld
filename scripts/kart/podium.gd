extends Node3D
## A victory stand in the course environment. It lives inside the heat so the
## server connection, finish order, world lighting and return ticket stay live.
const G = preload("res://scripts/geometry.gd")
const Factory = preload("res://scripts/characters/animal_factory.gd")
const Outfit = preload("res://scripts/city/outfit.gd")
const PLACES = [Vector3(0,1.42,0),Vector3(-2.35,.92,.06),Vector3(2.35,.62,.06)]
const MEDALS = ["f3c46b","c9dce0","dfa782"]
var actors: Array[CharacterBody3D] = []
var age := 0.
var cue_index := -1

func build(race:Node) -> void:
	name="HarborPodium"
	var track=race.model.track
	position=Vector3(103,-.10,94) if track.id=="coast" else track.xyz(track.podium_center(),.3)
	rotation.y=-.19
	var teal:=G.mat("225864")
	var wood:=G.mat("9e7455")
	var cream:=G.mat("f4e7cd")
	G.box(self,Vector3(0,-.28,0),Vector3(15,.48,6.4),teal)
	for i in 26:
		G.box(self,Vector3((i-12.5)*.56,-.05,0),Vector3(.55,.10,6.25),wood)
	for x in [-6.7,-3.4,0.,3.4,6.7]:
		for z in [-2.7,2.6]:G.cylinder(self,Vector3(x,-2.06,z),.20,3.08,wood)
	for sign_ in [-1.,1.]:
		var x:float=sign_*5.3
		G.cylinder(self,Vector3(x,2.35,-1.7),.08,4.7,cream)
		G.ball(self,Vector3(x,4.78,-1.7),Vector3.ONE*.15,G.mat("efc675",.55,.16))
		# Paired racing stripes echo the starting gate.
		var flag_mat:=G.mat("318393" if sign_<0. else "c7664a")
		var bottom:=3.715
		for band in [[.4625,flag_mat],[.045,cream],[.095,flag_mat],[.085,cream],[.2625,flag_mat]]:
			var height:float=band[0]
			G.box(self,Vector3(x+sign_*.43,bottom+height*.5,-1.7),Vector3(.94,height,.055),band[1])
			bottom+=height
	for i in PLACES.size():
		var at:Vector3=PLACES[i]
		var medal:=G.mat(MEDALS[i],.51,.10)
		var body_height:=at.y-.11
		G.box(self,Vector3(at.x,body_height*.5,at.z),Vector3(2.30,body_height,1.95),teal)
		G.box(self,Vector3(at.x,at.y-.055,at.z),Vector3(2.35,.11,1.99),medal)
		var number:=G.text3d(self,str(i+1),Vector3(at.x,at.y*.49,1.045+at.z),100,Color(MEDALS[i]))
		number.pixel_size=[.008,.0071,.0058][i]
		number.outline_size=3
	var order_:Array=race.model.order()
	for id in order_:
		var c:Dictionary=race.model.cars[id]
		if actors.size()==3 or c.finished<0.:break
		var animal:=Factory.create(c.species)
		add_child(animal)
		animal.collision_layer=0
		animal.collision_mask=0
		animal.network_replica=true
		animal.network_grounded=true
		animal.position=PLACES[actors.size()]
		animal.scale=Vector3.ONE*1.12
		animal.set_visual_heading(-animal.position.x*.037)
		animal.set_meta("driver_id",id)
		var look:Dictionary=race.driver_look(id)
		if not look.equipment.is_empty():Outfit.apply(animal,look.equipment,look.designs)
		actors.append(animal)
	var key:=OmniLight3D.new()
	key.position=Vector3(-1.4,4.2,4.3)
	key.light_color=Color("ffebcf")
	key.light_energy=1.65
	key.omni_range=12.
	key.omni_attenuation=.66
	key.shadow_enabled=false
	add_child(key)

func present(camera:Camera3D,dt:float,steady:bool) -> void:
	age+=dt
	var beat:=floori((age-.48)/8.)
	if beat>=0 and beat!=cue_index and not actors.is_empty():
		cue_index=beat
		actors[0].trigger_emote("cheer" if beat%2==0 else "laugh")
	elif not actors.is_empty() and actors[0].emote=="laugh" and fmod(age,8.)>3.1:
		actors[0].stop_emote()
	# Arc toward the medal as the champion celebrates, then ease back into the
	# group photograph. The two quintic curves meet with zero speed/acceleration.
	var approach:=dolly(age/3.15)
	var settle:=dolly((age-3.15)/2.40)
	if steady:
		approach=1.
		settle=1.
	var angle:=lerpf(lerpf(-.24,.085,approach),.025,settle)
	var radius:=lerpf(lerpf(13.6,10.4,approach),10.9,settle)
	var height:=lerpf(lerpf(3.70,2.58,approach),2.64,settle)
	var aim_height:=lerpf(lerpf(1.75,1.99,approach),2.03,settle)
	var eye:=Vector3(sin(angle)*radius,height,cos(angle)*radius)
	camera.global_position=to_global(eye)
	camera.look_at(to_global(Vector3(lerpf(-.24,0.,approach),aim_height,0.)))
	camera.fov=lerpf(lerpf(46.,43.4,approach),43.,settle)

func dolly(progress:float) -> float:
	var t:=clampf(progress,0.,1.)
	return t*t*t*(10.+t*(-15.+6.*t))

