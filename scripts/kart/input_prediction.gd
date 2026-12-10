extends RefCounted
## Sequence numbers count local physics ticks, even when a held key needs no packet.
## The server uses them to pace controls, never to advance the race clock.
const Heat = preload("res://scripts/kart/heat.gd")
const STEP := 1.0 / 60.0
const HISTORY := 180
var sequence := 0
var samples := PackedByteArray()

func _init() -> void:
	samples.resize(HISTORY)

func record(bits: int) -> void:
	sequence += 1
	samples[sequence % HISTORY] = bits

func replay(model: Heat, id: String, packet: Dictionary) -> void:
	var car: Dictionary = model.cars[id]
	if car.finished >= 0. or car.out or car.get("away",false):return
	var ack := int(packet.get("input_ack",0))
	# The first racing snapshot can arrive before our first input reaches
	# the server (notably on reconnect). Nothing has been consumed yet.
	if ack < 0 or ack > sequence or sequence - ack >= HISTORY:return
	# The authority repeats a held key between packets. Skip only that same
	# run, never a newer press/release that is still travelling upstream.
	var through := ack
	var repeated := mini(sequence,ack + int(packet.get("input_held",0)))
	while through < repeated and samples[(through+1) % HISTORY] == samples[ack % HISTORY]:
		through += 1
	for tick in range(through+1,sequence+1):
		model.drive(car,samples[tick % HISTORY],STEP,false)
