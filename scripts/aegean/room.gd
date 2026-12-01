extends Node3D
@export var floor_size:=Vector2(10,8)
@export var wall_height:=3.5
const floor_level:=.08
var city:Node3D
var interior_weight:=0.
var inside:=false
var floodlights:Array[Node]=[]
var night_glass:=false
var lantern_energy:=3.1

func _ready() -> void:
	# This lamp faces the pale wall immediately beside the upper square.
	if get_meta("house_id","")=="weave":
		lantern_energy=1.25
		var spill:=get_node_or_null("TwilightWindows/WallSpill") as MeshInstance3D
		if spill:spill.set_instance_shader_parameter("brightness",.43)

func contains_position(p: Vector3) -> bool:
	var local:=p-global_position
	return absf(local.x)<floor_size.x*.5 and absf(local.z)<floor_size.y*.5 and local.y>-.65 and local.y<wall_height+.2
func update_lighting(day: float) -> void:
	var lights:=get_node_or_null("EveningGlow") as GeometryInstance3D
	if lights:lights.visible=day<.78
	night_glass=day<.96
	var windows:=get_node_or_null("TwilightWindows")
	if windows:windows.visible=night_glass and not inside
	if has_meta("house_id") and get_meta("house_id")=="chapel":
		if floodlights.is_empty():floodlights=find_children("SanctuaryLamp*","SpotLight3D",true,false)
		var glow:=1.-smoothstep(.10,.86,day)
		var basilica:MeshInstance3D=get_node("Roof/CampanileAndNave/CrossVaultAndBells")
		basilica.set_instance_shader_parameter("landmark_lights",2)
		basilica.set_instance_shader_parameter("evening_accents",glow)
		for lamp:SpotLight3D in floodlights:
			lamp.visible=glow>.01;lamp.light_energy=float(lamp.get_meta("watts"))*glow
	var lantern:=get_node_or_null("Lantern") as OmniLight3D
	if lantern:
		lantern.visible=day<.84
		lantern.light_energy=lantern_energy*(1.-smoothstep(.06,.84,day))
func _process(_delta: float) -> void:
	if not is_instance_valid(city) or not is_instance_valid(city.camera):return
	var next:=contains_position(city.bunny.global_position)
	if not next and not inside:return
	inside=next;interior_weight=float(next)
	if has_node("TwilightWindows"):$TwilightWindows.visible=night_glass and not next
	$Roof.visible=not next
	var eye:Vector3=city.camera.global_position-global_position
	for face in ["Front","Rear","West","East"]:
		var normal:Vector3={"Front":Vector3.BACK,"Rear":Vector3.FORWARD,"West":Vector3.LEFT,"East":Vector3.RIGHT}[face]
		get_node(face).visible=not next or eye.dot(normal)<minf(floor_size.x,floor_size.y)*.40
