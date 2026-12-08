extends SceneTree
## Exercise the dedicated server scheduler without opening sockets or encoding test packets.

class ObservedServer extends "res://server/world_server.gd":
	var frame_number := 0
	var visits: Dictionary = {}
	var in_frame := 0
	var motion_frames: Dictionary = {}
	var results := 0
	var active_islands: Array[String] = []

	func send(_peer: int, _data: Dictionary) -> void:
		results += 1

	func broadcast_motion(islands: Array[String] = []) -> void:
		for island: String in islands:
			if island not in active_islands:
				continue
			if not motion_frames.has(island):
				motion_frames[island] = []
			motion_frames[island].append(frame_number)

	func send_snapshot(peer_id: int) -> void:
		in_frame += 1
		if not visits.has(peer_id): visits[peer_id] = []
		visits[peer_id].append(frame_number)

func _initialize() -> void:
	var ok := true
	for active: int in [1, 6, 32]:
		if not verify(active): ok = false
	if not verify_motion(["city"]): ok = false
	if not verify_motion(["city", "valley", "icefield", "jade", "aegean"]): ok = false
	if not verify_motion(["city", "valley", "icefield", "jade", "aegean"],6): ok = false
	if not verify_join(): ok = false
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

func verify_join() -> bool:
	var server := ObservedServer.new()
	server.peers[1] = {"character":"a"}
	server.peers[2] = {"character":"b"}
	server.snapshot_timer = .75
	server.answer(1,{"id":"join","verb":"join"},{"ok":true})
	server.send_periodic_snapshots()
	var ok := server.in_frame == 1 and server.results == 1
	server.send_periodic_snapshots()
	ok = ok and server.in_frame == 2
	server.answer(2,{"id":"tip","verb":"spa_collect"},{"ok":true})
	ok = ok and server.in_frame == 3 and server.results == 2
	print("IMMEDIATE_JOIN_AND_ECONOMY_SNAPSHOT passed=",ok)
	server.free()
	return ok

func verify_motion(islands: Array[String], slots:=3) -> bool:
	var server := ObservedServer.new()
	server.active_islands = islands
	server.motion_slots = slots
	var delivered := {}
	var peak := 0
	var ok := true
	for frame in 60*slots:
		server.frame_number = frame
		server.send_due_motion(.1 / slots)
		var count := 0
		for island in islands:
			var history: Array = server.motion_frames.get(island, [])
			if not history.is_empty() and history.back() == frame:
				count += 1
		peak = maxi(peak, count)
	for island in islands:
		var history: Array = server.motion_frames.get(island, [])
		if history.size() != 60: ok = false
		for i in range(1, history.size()):
			if history[i] - history[i-1] != slots: ok = false
		delivered[island] = history.size()
	server.frame_number = 60*slots
	server.send_due_motion(.26)
	var after_stall := 0
	for island in islands:
		if server.motion_frames[island].back() == server.frame_number: after_stall += 1
	var max_batch:=ceili(5./slots)
	ok = ok and peak <= max_batch and after_stall <= max_batch
	print("MOTION_SPACING slots=",slots," islands=",islands.size()," packets_per_island=",delivered," peak=",peak," passed=",ok)
	server.free()
	return ok
