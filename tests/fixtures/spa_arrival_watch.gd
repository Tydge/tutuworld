extends RefCounted
## Read the actual resident's assigned street, including any active passing lane.
const MAX_EXTRA_SECONDS := 90.
var world: Node3D
var clock_: RefCounted
var samples: Array[Dictionary] = []
var previous_positions := {}
var measured_lengths := {}

func _init(island: Node3D) -> void:
	world = island
	clock_ = island.session.local_baths.clock(island.map_id)

static func token(trip: Dictionary, visit_number: int) -> String:
	return "%s/%s/%d" % [trip.key, str(trip.actor.get_instance_id()), visit_number]

static func remaining_street(trip: Dictionary) -> float:
	var p: Vector3 = trip.actor.position
	var remaining := 0.
	var cursor: int = trip.cursor
	var passing: Dictionary = trip.get("passing", {})
	if not passing.is_empty():
		for i in range(passing.cursor, passing.points.size()):
			var shoulder: Vector3 = passing.points[i]
			remaining += p.distance_to(shoulder)
			p = shoulder
		cursor = passing.resume
	for i in range(cursor, trip.track.size()):
		var point: Vector3 = trip.track[i]
		remaining += p.distance_to(point)
		p = point
	return remaining

func sample(seconds: float, force := false) -> Dictionary:
	# One measurement per second, outside the camera benchmark.
	if not samples.is_empty() and seconds - float(samples[-1].seconds) < (0.001 if force else 1.):
		return samples[-1]
	var residents := {}
	for trip: Dictionary in clock_.guests:
		var actor: CharacterBody3D = trip.actor
		if not is_instance_valid(actor):continue
		var key := token(trip, int(clock_.trips.get(trip.key, 0)))
		var here := actor.position
		var last: Vector3 = previous_positions.get(key, here)
		measured_lengths[key] = float(measured_lengths.get(key, 0.)) + here.distance_to(last)
		previous_positions[key] = here
		residents[key] = {
			"id":trip.key, "name":trip.name, "visit":key, "phase":trip.phase,
			"original_map_body":world.targets.get(trip.key, {}).get("node") == actor and actor in world.npcs,
			"visible":actor.is_visible_in_tree(), "origin":trip.origin, "position":here,
			"street_cursor":trip.cursor, "assigned_waypoints":trip.track.size(),
			"remaining_street_m":remaining_street(trip) if trip.phase == "approach" else null,
			"sampled_body_travel_m":measured_lengths[key], "instantaneous_speed_mps":actor.velocity.length()
		}
	var current := {"seconds":seconds, "residents":residents}
	samples.append(current)
	while samples.size()>1 and seconds - float(samples[1].seconds) > 31.:
		samples.pop_front()
	return current

func at_or_before(seconds: float) -> Dictionary:
	for i in range(samples.size()-1,-1,-1):
		if float(samples[i].seconds) <= seconds+.001:return samples[i]
	return {}

# Compare the same visit and the same original body at the two endpoints. Net
# street progress rejects pacing in place. The final five seconds reject a
# resident who made progress early in the window and then stopped at an obstacle.
func evaluate(current: Dictionary) -> Dictionary:
	var previous := at_or_before(float(current.seconds)-30.)
	var recent := at_or_before(float(current.seconds)-5.)
	var rows := {}
	var selected := {}
	var shortest_eta := INF
	for key: String in current.residents:
		var row: Dictionary = current.residents[key].duplicate()
		rows[key] = row
		row.eligible = false
		var old: Dictionary = previous.get("residents", {}).get(key, {})
		var last: Dictionary = recent.get("residents", {}).get(key, {})
		if not row.original_map_body or not row.visible or row.phase != "approach":continue
		if old.get("phase","") != "approach" or last.get("phase","") != "approach":continue
		var period := float(current.seconds)-float(previous.seconds)
		var recent_period := float(current.seconds)-float(recent.seconds)
		if period > 32. or recent_period > 7.:continue
		row.window_seconds = period
		row.route_progress_m = float(old.remaining_street_m)-float(row.remaining_street_m)
		row.body_travel_m = float(row.sampled_body_travel_m)-float(old.sampled_body_travel_m)
		row.recent_route_progress_m = float(last.remaining_street_m)-float(row.remaining_street_m)
		row.recent_seconds = recent_period
		row.measured_speed_mps = minf(row.route_progress_m, row.body_travel_m)/period
		if row.measured_speed_mps < .2 or row.recent_route_progress_m < .2*recent_period:continue
		if row.instantaneous_speed_mps < .1:continue
		row.eligible = true
		row.eta_seconds = float(row.remaining_street_m)/float(row.measured_speed_mps)
		if row.eta_seconds < shortest_eta:
			shortest_eta = row.eta_seconds
			selected = row
	var extra := 0.
	if not selected.is_empty():
		extra = minf(MAX_EXTRA_SECONDS, ceilf(shortest_eta*1.35 + 2.))
	return {"elapsed_seconds":current.seconds, "residents":rows, "selected":selected, "extension_seconds":extra}
