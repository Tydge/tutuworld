extends RefCounted
## Explicit map registry shared by loading, ferries, persistence and the server.
const IDS=["city","valley","icefield","jade","aegean"]
static func title(id: String) -> String:return {"city":"海岛城","valley":"眠风山谷","icefield":"冰原岛","jade":"玉京城","aegean":"蓝穹海城"}.get(id,"海岛城")
static func scene(id: String) -> String:return "res://scenes/"+id+".tscn"
static func scenery(id: String) -> String:return {"city":"res://scenes/city_map.tscn","valley":"res://scenes/valley_map.scn","icefield":"res://scenes/icefield_map.scn","jade":"res://scenes/jade_map.scn","aegean":"res://scenes/aegean_map.scn"}.get(id,"res://scenes/city_map.tscn")
static func dock(id: String) -> Vector2:
	if id=="aegean":return preload("res://scripts/aegean/layout.gd").dock()
	if id=="jade":return preload("res://scripts/jade/layout.gd").DOCK
	return preload("res://scripts/icefield/icefield_layout.gd").DOCK if id=="icefield" else preload("res://scripts/valley/valley_layout.gd").dock(id)
static func boarding_distance(id: String,p: Vector3) -> float:
	if not p.is_finite() or (id=="aegean" and absf(p.y-1.15)>1.8):return INF
	if id=="jade":
		const Jade=preload("res://scripts/jade/layout.gd")
		if absf(p.y-Jade.DOCK_HEIGHT)>1.7:return INF
		if Jade.DOCK_DECK.has_point(Vector2(p.x,p.z)):return 0.
	if id=="icefield":
		const Ice=preload("res://scripts/icefield/icefield_layout.gd")
		if absf(p.y-Ice.DOCK_HEIGHT)>1.7:return INF
		if Ice.on_dock(p):return 0.
	return Vector2(p.x,p.z).distance_to(dock(id))
static func arrival(id: String) -> Array:
	if id=="aegean":return preload("res://scripts/aegean/layout.gd").arrival()
	if id=="jade":return preload("res://scripts/jade/layout.gd").arrival()
	return preload("res://scripts/icefield/icefield_layout.gd").arrival() if id=="icefield" else preload("res://scripts/valley/valley_layout.gd").arrival(id)
static func allowed(origin: String,destination: String) -> bool:return (origin=="city" and destination in ["valley","icefield","jade","aegean"]) or (origin in ["valley","icefield","jade","aegean"] and destination=="city")
