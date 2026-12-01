extends Node3D
## Local presentation of the fixed registration point used by both authorities.
const Conversation = preload("res://scripts/city/conversation_access.gd")
var city: Node
var marshal: CharacterBody3D
var rest_heading: float
var greeted := false

func _physics_process(dt: float) -> void:
	if not is_instance_valid(marshal) or not is_instance_valid(city.bunny):return
	var distance := global_position.distance_to(city.bunny.global_position)
	if distance < 4.5:
		Conversation.face_listener(marshal, city.bunny, dt)
		if not greeted:
			marshal.play_dialogue_gesture("wave")
			greeted = true
	elif distance > 6.0:
		greeted = false
		marshal.set_visual_heading(lerp_angle(marshal.visual_heading(), rest_heading, 1.0-exp(-dt*2.5)))
