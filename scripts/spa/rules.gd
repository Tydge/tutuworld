extends RefCounted
## Only persistent public data belongs here. Layouts, unplaced stock and tip jars are per island.
const Catalog = preload("res://scripts/spa/catalog.gd")
const Sites = preload("res://scripts/spa/sites.gd")
const Paths = preload("res://scripts/spa/paths.gd")
const Maps = preload("res://scripts/services/map_routes.gd")
const MAX_ITEMS := 180
const WALLET_LIMIT := 99999999
const SQUARE := Rect2(-20, -20, 40, 40)
# A little regional garden off one side of the entrance. Most of each 40 m terrace is open for the village to develop.
const STARTERS := {
	"city": ["pool_tile","yuzu","vending","bench","hydrangea","noren","wind_chime","stone_steps"],
	"valley": ["pool_rock","herbal","footbath","tea","bamboo","pine","raked_gravel","spring_deer"],
	"icefield": ["pool_cedar","milk","sauna","vending","stone_lantern","pine","lanterns","screen"],
	"jade": ["pool_lotus","sakura","tea","scrub","bamboo","maple","noren","raked_gravel"],
	"aegean": ["pool_marble","mineral","shower","lounger","hydrangea","lanterns","stone_lantern","hydrangea"],
}
const FURNISHINGS := [
	["spring",-8.,-9.,2], ["service",-14.,-15.,1], ["rest",-2.,-7.,2],
	["garden",-13.5,-5.,1], ["lantern",-7.,-3.,0], ["breeze",-2.5,-14.5,2], ["spring_garden",-13.5,-10.,0],
]

static func starter(map_id: String) -> Dictionary:
	var scheme: Array = STARTERS[map_id]
	var rows: Array = []
	var mirror := map_id in ["valley","jade"]
	var direction := Sites.shore_direction(map_id)
	var turns := roundi(atan2(-direction.x,-direction.z)/(PI*.5))
	for i in FURNISHINGS.size():
		var place: Array = FURNISHINGS[i]
		var point := Vector2(place[1],place[2])
		var rot := int(place[3])
		if mirror:
			point.x = -point.x
			rot = -rot
		point = point.rotated(-turns*PI*.5).snapped(Vector2(.5,.5))
		var kind: String = scheme[0] if i == 0 else scheme[i+1]
		var row := {"id":place[0],"kind":kind,"x":point.x,"z":point.y,"rot":posmod(rot+turns,4)}
		if i == 0:
			row.water = scheme[1]
			row.temperature = Catalog.default_temperature(row.water)
		rows.append(row)
	return {"elements":rows,"revision":0,"tips":0,"visits":0,"stock":{}}

static func defaults() -> Dictionary:
	var sites := {}
	for id: String in Maps.IDS:sites[id] = starter(id)
	return sites

static func counts(value: Variant) -> Dictionary:
	var out := {}
	if value is Dictionary:
		for kind in value:
			if Catalog.ITEMS.has(kind) and number(value[kind]) and value[kind] > 0:
				out[kind] = clampi(int(value[kind]), 0, 99999)
	return out

static func normalize(raw: Variant) -> Dictionary:
	var result := defaults()
	if not raw is Dictionary:return result
	for id: String in Maps.IDS:
		var saved: Variant = raw.get(id)
		if not saved is Dictionary:continue
		var site: Dictionary = result[id]
		# Persisted geometry gets the same checks as a publication. Avoid building navigation just to read a save.
		var checked := validate(id, saved.get("elements"), false)
		if checked.ok:site.elements = checked.elements
		site.stock = counts(saved.get("stock"))
		for key in ["revision", "tips", "visits"]:
			if number(saved.get(key)):site[key] = clampi(int(saved[key]), 0, 2147483646)
	return result

static func number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and absf(float(value)) < 2147483647.

static func fail(message: String) -> Dictionary:
	return {"ok":false, "message":message}

static func gate(map_id: String) -> Vector2:
	var p := Sites.garden_entry(map_id) - Sites.center(map_id)
	return Vector2(p.x,p.z)

static func validate(map_id: String, elements: Variant, check_paths := true) -> Dictionary:
	if not Maps.IDS.has(map_id) or not elements is Array or elements.size() > MAX_ITEMS:
		return fail("布局格式有误，或已到达温泉的摆放上限。")
	var rows: Array = []
	var used := {}
	var areas: Array[Rect2] = []
	for item in elements:
		if not item is Dictionary or not item.get("id") is String or not item.get("kind") is String:
			return fail("温泉物件记录不完整。")
		var id: String = item.id
		var kind: String = item.kind
		if id.is_empty() or id.length() > 64 or used.has(id) or not Catalog.ITEMS.has(kind) or Catalog.ITEMS[kind].group == "service":
			return fail("温泉目录里没有这件物品，或物件编号重复。")
		if not number(item.get("x")) or not number(item.get("z")) or not number(item.get("rot")):
			return fail("请选择地面上的位置和方向。")
		if item.rot < 0 or item.rot > 3 or float(item.rot) != floorf(item.rot):return fail("旋转方向无效。")
		var x := snappedf(item.x,.5)
		var z := snappedf(item.z,.5)
		if absf(item.x - x) > .003 or absf(item.z - z) > .003:return fail("请沿半米网格摆放设施。")
		var row := {"id":id, "kind":kind, "x":x, "z":z, "rot":int(item.rot)}
		if Catalog.ITEMS[kind].group == "pool":
			if not item.get("water", "clear") is String or not Catalog.WATERS.has(item.get("water", "clear")):
				return fail("请选择目录中已有的泉质。")
			row.water = item.get("water", "clear")
			if item.has("temperature") and item.temperature not in ["hot","cold"]:
				return fail("请选择热汤或冷泉。")
			row.temperature = Catalog.temperature_for(item)
		var area := Paths.footprint(row)
		if not SQUARE.encloses(area):return fail("请将整个物件放在 40 米温泉区域内。")
		for other in areas:
			if area.intersects(other):return fail("这里和已有的设施重叠了。")
		areas.append(area)
		used[id] = true
		rows.append(row)
	if check_paths:
		var issue := access_issue(map_id,rows)
		if not issue.is_empty():return fail(issue)
	return {"ok":true, "message":"", "elements":rows}

static func access_issue(map_id: String, rows: Array) -> String:
	if rows.is_empty():return ""
	var paths := Paths.new(rows)
	var entry := gate(map_id)
	if paths.grid.is_point_solid(Paths.to_cell(entry)):return "请在门厅与温泉之间留一条进出的路。"
	for row: Dictionary in rows:
		if not paths.doors.has(row.id):continue
		var door: Vector2 = paths.doors[row.id]
		if not SQUARE.has_point(door) or paths.path(entry, door).is_empty():
			return "客人走不到「%s」的正面，请调整方向或留出通路。" % Catalog.ITEMS[row.kind].name
	return ""

static func quote(site: Dictionary, elements: Array) -> Dictionary:
	var stock: Dictionary = site.stock.duplicate()
	for row in site.elements:stock[row.kind] = int(stock.get(row.kind,0)) + 1
	var cost := 0
	for row in elements:
		if not row is Dictionary or not Catalog.ITEMS.has(row.get("kind")):continue
		if int(stock.get(row.kind,0)) > 0:stock[row.kind] -= 1
		else:cost += int(Catalog.ITEMS[row.kind].price)
	for kind in stock.keys():
		if int(stock[kind]) == 0:stock.erase(kind)
	return {"cost":cost,"stock":stock}

static func find(site: Dictionary, id: String) -> Dictionary:
	for item in site.elements:
		if item.id == id:return item
	return {}
