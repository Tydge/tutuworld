extends RefCounted
## Authority advances these visitors only while the venue is observed. A visit pays on walking back to the gate.
const Catalog = preload("res://scripts/spa/catalog.gd")
const Paths = preload("res://scripts/spa/paths.gd")
const Rules = preload("res://scripts/spa/rules.gd")
const VISITORS := [
	["棉铃","bunny","milk","massage"], ["阿栗","cat_teacher","herbal","tea"],
	["竹卷","panda","clear","sauna"], ["柚圆","bunny","yuzu","vending"],
	["花梨","cat_teacher","sakura","lounger"], ["石青","panda","mineral","waterfall"],
	["小澄","bunny","soda","footbath"], ["星苓","cat_teacher","lavender","steam"],
]
var rng := RandomNumberGenerator.new()
var guests: Array = []
var grid: RefCounted
var layout_revision := -1
var next_guest := 2.6
var serial := 0

func _init() -> void:
	rng.randomize()

func slot_busy(id: String, slot: int) -> bool:
	for guest: Dictionary in guests:
		if guest.get("id", "") == id and guest.get("slot",-1) == slot:return true
	return false

func is_occupied(uses: Dictionary, id: String, slot: int) -> bool:
	if slot_busy(id,slot):return true
	for use: Dictionary in uses.values():
		if use.id == id and int(use.slot) == slot:return true
	return false

func free_slot(row: Dictionary, uses: Dictionary) -> int:
	for slot in int(Catalog.ITEMS[row.kind].capacity):
		if not is_occupied(uses,row.id,slot):return slot
	return -1

func packed() -> Array:
	var out := []
	for g: Dictionary in guests:
		out.append({"key":g.key,"name":g.name,"species":g.species,"x":g.pos.x,"z":g.pos.y,"yaw":g.yaw,"phase":g.phase,"id":g.id,"kind":g.kind,"water":g.water,"slot":g.slot,"action":g.action})
	return out

func reset() -> void:
	guests.clear()
	next_guest = 2.6

func step(map_id: String, site: Dictionary, uses: Dictionary, delta: float) -> bool:
	if layout_revision != int(site.revision):
		grid = Paths.new(site.elements)
		layout_revision = int(site.revision)
		reset()
	if grid.doors.is_empty():return false
	var has_pool: bool = site.elements.any(func(r: Dictionary):return Catalog.ITEMS[r.kind].group == "pool")
	if not has_pool:return false
	var gate := Rules.gate(map_id)
	next_guest -= delta
	if next_guest <= 0. and guests.size() < 3:
		next_guest = rng.randf_range(14.,23.)
		var profile: Array = VISITORS[(serial + absi(map_id.hash())) % VISITORS.size()]
		serial += 1
		var g := {"key":"%s_%d" % [map_id,serial],"name":profile[0],"species":profile[1],"favorite":profile[2],"service":profile[3],"pos":gate,"yaw":0.,"visited":[],"pleased":false,"points":PackedVector2Array(),"way":0,"id":"","kind":"","water":"","slot":-1,"action":"","phase":"walk","stay":0.,"door":gate}
		if choose(g,site,uses,gate):guests.append(g)
	var settled := false
	for i in range(guests.size()-1,-1,-1):
		var g: Dictionary = guests[i]
		if g.phase == "use":
			g.stay -= delta
			if g.stay > 0.:continue
			g.visited.append(g.id)
			if g.visited.size() < 2 and choose(g,site,uses,gate):continue
			leave(g,gate)
		elif advance(g,delta):
			if g.phase == "exit":
				if not g.visited.is_empty():
					site.visits = mini(2147483646, int(site.visits) + 1)
					var chance := .58 + (.16 if g.pleased else 0.) + (.12 if g.visited.size()>1 else 0.)
					if rng.randf() < chance:site.tips = mini(Rules.WALLET_LIMIT, int(site.tips) + rng.randi_range(3,9) + (2 if g.pleased else 0))
					settled = true
				guests.remove_at(i)
			else:
				g.phase = "use"
				g.yaw = g.get("seat_yaw", g.yaw)
				g.stay = rng.randf_range(6.5,11.)
	return settled

func advance(g: Dictionary, delta: float) -> bool:
	var travel := 2.55 * delta
	while g.way < g.points.size():
		var next: Vector2 = g.points[g.way]
		var distance: float = g.pos.distance_to(next)
		if distance > .015:
			var vector: Vector2 = next-g.pos
			g.yaw = atan2(vector.x, vector.y)
			g.pos = g.pos.move_toward(next,travel)
			if travel < distance:return false
			travel -= distance
		g.way += 1
	return true

func choose(g: Dictionary, site: Dictionary, uses: Dictionary, gate: Vector2) -> bool:
	var selected := {}
	var score := -INF
	for row: Dictionary in site.elements:
		if row.id == g.id or row.id in g.visited or not grid.doors.has(row.id):continue
		var slot := free_slot(row,uses)
		if slot < 0:continue
		var is_pool: bool = Catalog.ITEMS[row.kind].group == "pool"
		var preferred: bool = row.get("water", "") == g.favorite or row.kind == g.service
		var score_: float = rng.randf() + (1.8 if preferred else 0.)
		if g.visited.is_empty() == is_pool:score_ += 2.2
		if score_ > score:
			selected = {"row":row,"slot":slot,"pleased":preferred}
			score = score_
	if selected.is_empty():return false
	var row: Dictionary = selected.row
	var next_door: Vector2 = grid.doors[row.id]
	var from: Vector2 = g.door if not g.id.is_empty() else gate
	var steps: PackedVector2Array = grid.path(from, next_door)
	if steps.is_empty():return false
	if not g.id.is_empty():steps.insert(0,from)
	var anchors: Array = Catalog.slots(row.kind)
	var foot := Paths.transform_point(row,anchors[selected.slot])
	steps.append(Vector2(foot.x,foot.z))
	g.points=steps; g.way=0; g.phase="walk"; g.door=next_door
	g.id=row.id; g.kind=row.kind; g.slot=selected.slot; g.water=row.get("water","")
	g.action=Catalog.ITEMS[row.kind].action; g.seat_yaw=int(row.rot)*PI/2. + Catalog.slot_yaw(row.kind, selected.slot)
	g.pleased=g.pleased or selected.pleased
	return true

func leave(g: Dictionary, gate: Vector2) -> void:
	var route: PackedVector2Array = grid.path(g.door,gate)
	route.insert(0,g.door)
	g.points=route; g.way=0; g.phase="exit"; g.id=""; g.kind=""; g.slot=-1; g.water=""; g.action=""
