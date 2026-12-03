extends Node3D
const InteriorView=preload("res://scripts/city/interior_view.gd")
@export var floor_size:=Vector2(10,8)
@export var wall_height:=3.5
const floor_level:=.08
var city:Node3D
var interior_weight:=0.
var inside:=false
var roof_cut:=false
var floodlights:Array[Node]=[]
var chapel_finish:ShaderMaterial
var night_glass:=false
var lantern_energy:=3.1
var cutaway_bodies:Array[RID]=[]

func camera_cutaway_bodies() -> Array[RID]:
	if cutaway_bodies.is_empty():
		for face in [$Front,$Rear,$West,$East]:
			for body in face.find_children("*","StaticBody3D",true,false):
				cutaway_bodies.append(body.get_rid())
	return cutaway_bodies

func _ready() -> void:
	# This lamp faces the pale wall immediately beside the upper square.
	if get_meta("house_id","")=="weave":
		lantern_energy=1.25
		var spill:=get_node_or_null("TwilightWindows/WallSpill") as MeshInstance3D
		if spill:spill.set_instance_shader_parameter("brightness",.43)

func contains_position(p: Vector3) -> bool:
	return camera_contains(p,false)

func camera_contains(p:Vector3,was_inside:bool) -> bool:
	var local:=p-global_position
	# Keep a room through small capsule corrections while standing on the threshold.
	var margin:=.14 if was_inside else 0.
	return absf(local.x)<floor_size.x*.5+margin and absf(local.z)<floor_size.y*.5+margin and local.y>-.65 and local.y<wall_height+.2
func update_lighting(day: float) -> void:
	var lights:=get_node_or_null("EveningGlow") as GeometryInstance3D
	if lights:lights.visible=day<.78
	night_glass=day<.96
	var windows:=get_node_or_null("TwilightWindows")
	if windows:windows.visible=night_glass and not inside
	if has_meta("house_id") and get_meta("house_id")=="chapel":
		if floodlights.is_empty():floodlights=find_children("SanctuaryLamp*","SpotLight3D",true,false)
		var glow:=1.-smoothstep(.10,.86,day)
		if chapel_finish==null:
			var basilica:MeshInstance3D=get_node("Roof/CampanileAndNave/CrossVaultAndBells")
			chapel_finish=preload("res://scripts/aegean/masonry.gd").landmark_material(basilica,2)
		chapel_finish.set_shader_parameter("evening_accents",glow)
		for lamp:SpotLight3D in floodlights:
			lamp.visible=glow>.01;lamp.light_energy=float(lamp.get_meta("watts"))*glow
	var lantern:=get_node_or_null("Lantern") as OmniLight3D
	if lantern:
		lantern.visible=day<.84
		lantern.light_energy=lantern_energy*(1.-smoothstep(.06,.84,day))
func _process(delta: float) -> void:
	if not is_instance_valid(city) or not is_instance_valid(city.camera):return
	var actor:Vector3=city.bunny.get_global_transform_interpolated().origin
	var next:=camera_contains(actor,inside)
	if not next and not inside and interior_weight<=0.:return
	inside=next
	interior_weight=move_toward(interior_weight,float(inside),delta*4.)
	var mode:=InteriorView.mode(city)
	var cut:=inside and mode!=InteriorView.FULL
	if has_node("TwilightWindows"):$TwilightWindows.visible=night_glass and not next
	var eye:Vector3=city.camera.global_position-global_position
	roof_cut=cut and (mode==InteriorView.AUTO or eye.y>wall_height-(.5 if roof_cut else .25))
	$Roof.visible=not roof_cut
	var half:=floor_size*.5-Vector2.ONE*.28
	$Front.visible=not cut or eye.z<half.y
	$Rear.visible=not cut or eye.z>-half.y
	$West.visible=not cut or eye.x>-half.x
	$East.visible=not cut or eye.x<half.x
