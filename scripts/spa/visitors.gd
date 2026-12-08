extends RefCounted
## A visit temporarily borrows an ordinary neighbor from the map's existing cast.
## The original body, identity and wardrobe stay on the island throughout.
const Catalog = preload("res://scripts/spa/catalog.gd")
const Paths = preload("res://scripts/spa/paths.gd")
const Rules = preload("res://scripts/spa/rules.gd")
const Sites = preload("res://scripts/spa/sites.gd")
const Routes = preload("res://scripts/spa/resident_routes.gd")
const Passing = preload("res://scripts/spa/resident_passing.gd")
const Driver = preload("res://scripts/city/npc_driver.gd")
const MAX_GUESTS := 3
var rng := RandomNumberGenerator.new()
var guests: Array[Dictionary] = []
var grid: Paths
var layout_revision := -1
var next_guest := 1.8
var elapsed := 0.
var trips := {}
var retry_after := {}
var host: WeakRef
var has_pool := false

func _init() -> void:
	rng.randomize()

func bind(city: Node3D) -> void:
	if host and host.get_ref() == city:return
	reset()
	host = weakref(city)
	next_guest = 1.3 + float(posmod(str(city.map_id).hash(),17))*.09

func reset() -> void:
	for guest in guests:
		release_resident(guest)
	guests.clear()
	host = null
	grid = null
	layout_revision = -1
	trips.clear()
	retry_after.clear()

func slot_busy(id: String, slot: int) -> bool:
	for guest in guests:
		if guest.id == id and guest.slot == slot:return true
	return false

func free_slot(row: Dictionary, uses: Dictionary) -> int:
	for slot in int(Catalog.ITEMS[row.kind].capacity):
		if slot_busy(row.id,slot):continue
		if not uses.values().any(func(u: Dictionary):return u.id == row.id and int(u.slot) == slot):
			return slot
	return -1

static func arr(p: Vector3) -> Array:
	return [p.x,p.y,p.z]

func packed() -> Array:
	var out := []
	for g in guests:
		if not is_instance_valid(g.actor):continue
		var p: Vector3 = g.actor.position
		out.append({"key":g.key,"resident_id":g.key,"name":g.name,"species":g.species,
			"position":arr(p),"origin":arr(g.origin),"x":p.x-g.center.x,"z":p.z-g.center.z,
			"yaw":g.actor.visual_heading(),"phase":g.phase,"id":g.id,"kind":g.kind,"water":g.water,
			"slot":g.slot,"action":g.action,"favorite":g.favorite,"service":g.service})
	return out

## New targets stay at their posts unless their actual map registers them as
## a free resident. Both solo and the dedicated server use this same contract.
static func is_ordinary(target:Dictionary)->bool:
	return target.get("kind","")=="npc" and target.get("resident_role","")=="neighbor"

func can_depart(city: Node3D, npc: CharacterBody3D) -> bool:
	if npc.has_meta("spa_visit") or npc.seated or npc.sleeping or not npc.action.is_empty() or not npc.emote.is_empty():return false
	if npc.get_meta("presence",1.) < .999 or not npc.get_meta("interaction_available",true):return false
	var id:=str(npc.name)
	var target:Dictionary=city.targets.get(id,{})
	return is_ordinary(target) and target.get("node")==npc and retry_after.get(id,0.)<=elapsed and not talking(city,id)

static func talking(city: Node3D, id: String) -> bool:
	if city.talking_npc == id:return true
	return city.has_method("chatting_with") and is_instance_valid(city.chatting_with(id))

func launch(city: Node3D, map_id: String) -> bool:
	# Uniform random order within a generation. Residents who have taken fewer
	# trips go first, including eligible new arrivals and people finishing work.
	var candidates := []
	for npc: CharacterBody3D in city.npcs:
		if can_depart(city,npc):
			candidates.append({"actor":npc,"priority":float(trips.get(str(npc.name),0))+rng.randf()})
	candidates.sort_custom(func(a: Dictionary,b: Dictionary):return a.priority < b.priority)
	# Limit A* work per frame. Unreachable rooms are reconsidered after traffic
	# or a building edit changes the survey, without excluding anybody by ID.
	for candidate in candidates.slice(0,2):
		var actor: CharacterBody3D = candidate.actor
		var id := str(actor.name)
		var street := Routes.street(city,actor.position)
		if street.is_empty():
			retry_after[id] = elapsed + 26.
			continue
		var routines := []
		for child in actor.get_children():
			if child is Driver and child.is_physics_processing():
				routines.append(child)
				child.set_physics_process(false)
		actor.set_meta("spa_visit",true)
		actor.set_meta("spa_action","")
		var favorite: String = Catalog.WATERS.keys()[posmod((map_id+id).hash(),Catalog.WATERS.size())]
		var facilities := Catalog.ITEMS.keys().filter(func(k):return Catalog.ITEMS[k].group == "facility")
		var service: String = facilities[posmod((id+"spa").hash(),facilities.size())]
		var center := Sites.center(map_id)
		guests.append({"key":id,"actor":actor,"name":city.targets[id].get("name",id),"species":actor.rig_profile.species_id,
			"center":center,"origin":actor.position,"heading":actor.visual_heading(),"routines":routines,"street":street,
			"favorite":favorite,"service":service,"pos":Vector2(actor.position.x-center.x,actor.position.z-center.z),
			"visited":[],"pleased":false,"track":street,"cursor":1,"entry":PackedVector3Array(),
			"id":"","kind":"","water":"","slot":-1,"action":"","phase":"approach","stay":0.,
			"door":Rules.gate(map_id),"speed":rng.randf_range(2.25,2.75)*actor.rig_profile.walk_speed_scale})
		trips[id] = int(trips.get(id,0))+1
		return true
	return false

func release_resident(g: Dictionary) -> void:
	if not is_instance_valid(g.actor):return
	var actor: CharacterBody3D = g.actor
	actor.seated = false
	actor.velocity = Vector3.ZERO
	actor.walking = false
	actor.remove_meta("spa_visit")
	actor.remove_meta("spa_action")
	actor.set_visual_heading(g.heading)
	for driver in g.routines:
		if is_instance_valid(driver):driver.set_physics_process(true)

func close_gate() -> void:
	for g in guests:
		if g.phase == "return":continue
		# Ordinary construction evacuation moves anybody already inside to a
		# verified berth on the porch. People still on the street turn in place.
		var last: int = int(g.cursor)-1 if g.phase == "approach" else g.street.size()-2
		head_home(g,last)

func head_home(g: Dictionary, last: int) -> void:
	g.erase("passing")
	g.erase("porch_detour")
	g.erase("blocked_for")
	g.next_passing_check=elapsed
	var reverse: PackedVector3Array = g.street.slice(0,maxi(1,last+1))
	reverse.reverse()
	g.track = reverse
	g.cursor = 0
	g.phase = "return"
	g.id = ""; g.kind = ""; g.water = ""; g.slot = -1; g.action = ""
	g.actor.seated = false
	g.actor.set_meta("spa_action","")

func step(map_id: String, site: Dictionary, uses: Dictionary, delta: float, open := true) -> bool:
	var city: Node3D = host.get_ref() if host else null
	if not is_instance_valid(city) or not is_instance_valid(city.navigation) or not city.navigation.ready_for_paths:return false
	elapsed += delta
	if layout_revision != int(site.revision):
		grid = Paths.new(site.elements)
		layout_revision = int(site.revision)
		has_pool = site.elements.any(func(r: Dictionary):return Catalog.ITEMS[r.kind].group == "pool")
	if open and has_pool and guests.size() < MAX_GUESTS:
		next_guest -= delta
		if next_guest <= 0.:
			next_guest = rng.randf_range(11.,19.) if launch(city,map_id) else 1.7
	if guests.is_empty():return false
	var settled := false
	var players:Array=city.online_players() if city.has_method("online_players") else [city.bunny]
	var street_bodies:=players.duplicate()
	for visit:Dictionary in guests:
		if visit.phase in ["approach","return"] and is_instance_valid(visit.actor):
			street_bodies.append(visit.actor)
	for i in range(guests.size()-1,-1,-1):
		var g := guests[i]
		var actor: CharacterBody3D = g.actor
		if not is_instance_valid(actor):
			guests.remove_at(i)
			continue
		if talking(city,g.key):
			actor.walking = false
			actor.velocity = Vector3.ZERO
			continue
		if g.phase == "use":
			g.stay -= delta
			if g.stay > 0.:continue
			g.visited.append(g.id)
			if g.visited.size() < 2 and choose(g,site,uses,map_id):continue
			leave(g,map_id)
			continue
		var obstacles:=players
		if guests.size()>1 and g.phase in ["approach","return"]:
			# Other residents constrain a player's passing lane. On an unwatched
			# stretch they keep their own street schedules and routes.
			for player:CharacterBody3D in players:
				if is_instance_valid(player) and actor.position.distance_squared_to(player.position)<144.:
					obstacles=street_bodies
					break
		if not advance(g,delta,city,players,obstacles):continue
		match g.phase:
			"approach":
				if not open or not choose(g,site,uses,map_id):head_home(g,g.street.size()-1)
			"walk":
				g.phase = "use"
				actor.set_meta("spa_action","spa_"+str(g.action))
				actor.seated = g.kind in Catalog.SURFACE_SEATS or Catalog.ITEMS[g.kind].group == "pool"
				actor.set_visual_heading(g.seat_yaw)
				g.stay = rng.randf_range(6.5,11.)
			"exit":
				if not g.visited.is_empty():
					site.visits = mini(2147483646,int(site.visits)+1)
					var chance := .58 + (.16 if g.pleased else 0.) + (.12 if g.visited.size()>1 else 0.)
					if rng.randf() < chance:
						site.tips = mini(Rules.WALLET_LIMIT,int(site.tips)+rng.randi_range(3,9)+(2 if g.pleased else 0))
					settled = true
				head_home(g,g.street.size()-2)
			"return":
				release_resident(g)
				guests.remove_at(i)
	return settled

func advance(g: Dictionary, delta: float, city:Node3D, players:Array, obstacles:Array) -> bool:
	var actor: CharacterBody3D = g.actor
	var before: Vector3 = actor.position
	var passage:Dictionary=g.get("passing",{})
	if passage.is_empty() and not g.has("porch_detour") and elapsed>=float(g.get("next_passing_check",0.)):
		g.next_passing_check=elapsed+Passing.RETRY
		passage=Passing.plan(city,g,players,obstacles)
		if not passage.is_empty():g.passing=passage
	var p := before
	var speed:float=g.speed
	if not passage.is_empty() and passage.cursor==0:speed=5.7 if passage.get("retreat",false) else maxf(speed,3.7)
	var remaining:float=speed*delta
	var track:PackedVector3Array=g.track if passage.is_empty() else passage.points
	var cursor:int=g.cursor if passage.is_empty() else passage.cursor
	while cursor < track.size():
		var to := track[cursor]
		var distance := p.distance_to(to)
		if distance > remaining and distance > .0001:
			p = p.move_toward(to,remaining)
			break
		p = to
		remaining = maxf(0.,remaining-distance)
		cursor += 1
	var blocker:=Passing.blocking_body(actor,before,p,obstacles)
	if blocker!=null:
		actor.velocity=Vector3.ZERO
		actor.walking=false
		if passage.is_empty():
			g.blocked_for=float(g.get("blocked_for",0.))+delta
			if g.blocked_for>=1.1 and not g.has("porch_detour") and elapsed>=float(g.get("next_porch_search",0.)):
				var search:=Passing.porch_detour(city,g)
				g.next_porch_search=elapsed+2.0
				if not search.is_empty():g.porch_detour=search
			if g.has("porch_detour"):
				var detour:=Passing.step_porch_detour(city,g,g.porch_detour,obstacles)
				if detour.get("done",false):g.erase("porch_detour")
				if detour.has("path"):g.passing=detour.path
				return false
		if not passage.is_empty():
			passage.blocked_for=float(passage.get("blocked_for",0.))+delta
			if passage.blocked_for>=Passing.RETRY:
				g.erase("passing")
				g.next_passing_check=elapsed
		if blocker.has_meta("spa_visit") and g.phase in ["approach","return"] and Passing.flat(blocker.velocity).length_squared()<.12:
			# Stable IDs break ties. If the first side is obstructed by scenery,
			# the other resident can take a safe shoulder one retry later.
			if g.get("merge_peer","")!=blocker.name:
				g.merge_peer=blocker.name
				g.merge_wait=0.
			g.merge_wait=float(g.get("merge_wait",0.))+delta
			var wait:=Passing.RETRY if str(actor.name)<str(blocker.name) else Passing.RETRY*2.
			if g.merge_wait>=wait and elapsed>=float(g.get("next_merge",0.)):
				g.next_merge=elapsed+Passing.RETRY
				var merge:=Passing.staggered_merge(city,g,blocker,obstacles)
				if not merge.is_empty():g.passing=merge
		else:
			g.erase("merge_peer")
		return false
	g.erase("merge_peer")
	g.erase("blocked_for")
	g.erase("porch_detour")
	if not passage.is_empty():passage.erase("blocked_for")
	if passage.is_empty():
		g.cursor=cursor
	elif cursor>=track.size():
		g.cursor=passage.resume
		g.erase("passing")
	else:
		passage.cursor=cursor
	actor.position = p
	var motion := p-before
	var horizontal := Vector2(motion.x,motion.z)
	actor.walking = horizontal.length_squared() > .000001 and g.cursor < g.track.size()
	actor.velocity = motion/maxf(.0001,delta) if actor.walking else Vector3.ZERO
	if horizontal.length_squared() > .000001:
		actor.set_visual_heading(lerp_angle(actor.visual_heading(),atan2(motion.x,motion.z),1.-exp(-delta*14.)))
		if not actor.server_resident:actor.step_phase += delta*7.
	g.pos = Vector2(p.x-g.center.x,p.z-g.center.z)
	return g.cursor >= g.track.size()

func garden_path(g: Dictionary, from: Vector2, to: Vector2) -> PackedVector3Array:
	var route := PackedVector3Array()
	for p in grid.path(from,to):route.append(g.center+Vector3(p.x,.025,p.y))
	return route

func leave_seat(g: Dictionary) -> PackedVector3Array:
	g.actor.seated = false
	g.actor.set_meta("spa_action","")
	var back: PackedVector3Array = g.entry.duplicate()
	back.reverse()
	return back

func choose(g: Dictionary, site: Dictionary, uses: Dictionary, map_id: String) -> bool:
	var selected := {}
	var score := -INF
	for row: Dictionary in site.elements:
		if row.id == g.id or row.id in g.visited or not grid.doors.has(row.id):continue
		var slot := free_slot(row,uses)
		if slot < 0:continue
		var pool: bool = Catalog.ITEMS[row.kind].group == "pool"
		var preferred: bool = row.get("water","") == g.favorite or row.kind == g.service
		var rating := rng.randf() + (1.8 if preferred else 0.) + (2.2 if g.visited.is_empty() == pool else 0.)
		if rating > score:
			selected = {"row":row,"slot":slot,"pleased":preferred}
			score = rating
	if selected.is_empty():return false
	var row: Dictionary = selected.row
	var door: Vector2 = grid.doors[row.id]
	var path := garden_path(g,g.door,door)
	if path.is_empty():return false
	var route := leave_seat(g)
	route.append_array(path)
	var place := Sites.from_row(map_id,row)
	var seat: Vector3 = place*Catalog.slots(row.kind)[selected.slot]
	var approach := Catalog.approach(row.kind)
	var entry := PackedVector3Array([g.center+Vector3(door.x,.025,door.y),place*(approach+Vector3.UP*.025)])
	if Catalog.ITEMS[row.kind].group == "pool":
		# Enter the real front opening before spreading out to the individual seats.
		var front := -INF
		for p: Vector2 in Catalog.pool_polygon(row.kind):
			if absf(p.x)<1.13:front=maxf(front,p.y)
		var crest := Catalog.surface_height(row.kind)+.039
		entry.append(place*Vector3(0.,.025,front+1.24))
		entry.append(place*Vector3(0.,crest+.025,front+.04))
		entry.append(place*Vector3(0.,crest+.025,front-.15))
		entry.append(place*Vector3(0.,.025,front-1.48))
	elif row.kind in Catalog.SURFACE_SEATS:
		seat.y -= g.actor.rig_profile.body_center.y-g.actor.rig_profile.body_radii.y-.018
	entry.append(seat)
	route.append_array(entry)
	g.erase("passing")
	g.next_passing_check=elapsed
	g.track = route; g.cursor = 0; g.entry = entry; g.phase = "walk"; g.door = door
	g.id = row.id; g.kind = row.kind; g.slot = selected.slot; g.water = row.get("water","")
	g.action = Catalog.ITEMS[row.kind].action
	g.seat_yaw = int(row.rot)*PI/2. + Catalog.slot_yaw(row.kind,selected.slot)
	g.pleased = g.pleased or selected.pleased
	return true

func leave(g: Dictionary, map_id: String) -> void:
	g.erase("passing")
	g.next_passing_check=elapsed
	var route := leave_seat(g)
	route.append_array(garden_path(g,g.door,Rules.gate(map_id)))
	g.track = route; g.cursor = 0; g.phase = "exit"
	g.id = ""; g.kind = ""; g.slot = -1; g.water = ""; g.action = ""
