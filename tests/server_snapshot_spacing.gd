extends SceneTree
## Exercise the dedicated server scheduler without opening sockets or encoding test packets.

class ObservedServer extends "res://server/world_server.gd":
	var frame_number := 0
	var visits: Dictionary = {}
	var in_frame := 0

	func send_snapshot(peer_id: int) -> void:
		in_frame += 1
		if not visits.has(peer_id): visits[peer_id] = []
		visits[peer_id].append(frame_number)

func _initialize() -> void:
	var ok := true
	for active: int in [1, 6, 32]:
		if not verify(active): ok = false
	print("SERVER_SNAPSHOT_SPACING_RESULT ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)

func verify(active: int) -> bool:
	var server := ObservedServer.new()
	for id in range(1, active + 1):
		server.peers[id] = {"character": "resident_%d" % id}
	if active < 32:
		server.peers[100] = {"character": ""}
		server.peers[101] = {"character": "racing"}
		server.peers[102] = {"character": "building"}
		server.kart.membership["racing"] = true
		server.building.leases["parcel"] = {"owner": "building"}
	var peak := 0
	for frame in 180:
		server.frame_number = frame
		server.in_frame = 0
		server.snapshot_timer += 1.0 / 30.0
		server.send_periodic_snapshots()
		peak = maxi(peak, server.in_frame)
	var ok := server.visits.size() == active and peak <= ceili(active / 22.5)
	for id in range(1, active + 1):
		var visits: Array = server.visits.get(id, [])
		if visits.size() < 7 or visits.size() > 8: ok = false
		for i in range(1, visits.size()):
			var gap: int = visits[i] - visits[i - 1]
			if gap < 21 or gap > 24: ok = false
	print("SNAPSHOT_SPACING players=", active, " max_in_one_frame=", peak, " passed=", ok)
	server.free()
	return ok
