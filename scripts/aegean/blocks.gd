extends Node3D
## The ferry streams this single resource, then the main thread attaches the
## streets a few houses at a time. Server hosts build all rooms on entry.
@export var houses: Array[PackedScene] = []
var staged := false
var next_house := 0

func _ready() -> void:
	if not staged:
		while next_house < houses.size():
			add_next_house()

func add_next_house() -> void:
	var house := houses[next_house].instantiate()
	next_house += 1
	add_child(house)

func open_houses() -> void:
	var end_of_slice := Time.get_ticks_usec() + 3500
	while next_house < houses.size():
		add_next_house()
		if Time.get_ticks_usec() >= end_of_slice:
			await get_tree().process_frame
			end_of_slice = Time.get_ticks_usec() + 3500
