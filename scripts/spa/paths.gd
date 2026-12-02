extends RefCounted
## Navigation for a guest's feet. Grid and anchors use metres relative to the 40 m square.
const Catalog = preload("res://scripts/spa/catalog.gd")
const CELLS := Rect2i(-19, -19, 39, 39)
var grid := AStarGrid2D.new()
var doors: Dictionary = {}

static func position(row: Dictionary) -> Vector2:
	return Vector2(row.x, row.z)

static func transform_point(row: Dictionary, offset: Vector3) -> Vector3:
	return Vector3(row.x, 0, row.z) + offset.rotated(Vector3.UP, int(row.rot) * PI / 2.0)

static func footprint(row: Dictionary) -> Rect2:
	var size: Vector2 = Catalog.ITEMS[row.kind].size
	if int(row.rot) % 2: size = Vector2(size.y, size.x)
	return Rect2(position(row) - size * .5, size)

static func to_cell(p: Vector2) -> Vector2i:
	return Vector2i(roundi(p.x), roundi(p.y)).clamp(CELLS.position, CELLS.end - Vector2i.ONE)

func _init(elements: Array) -> void:
	grid.region = CELLS
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	for row: Dictionary in elements:
		var bounds := footprint(row).grow(.38)
		var first := Vector2i(ceili(bounds.position.x), ceili(bounds.position.y))
		var last := Vector2i(floori(bounds.end.x), floori(bounds.end.y))
		if row.kind not in ["stone_steps", "noren", "lanterns"]:
			grid.fill_solid_region(Rect2i(first, last-first+Vector2i.ONE).intersection(CELLS), true)
		if int(Catalog.ITEMS[row.kind].capacity) > 0:
			var p := transform_point(row, Catalog.approach(row.kind) + Vector3.BACK*.65)
			doors[row.id] = Vector2(p.x, p.z)

func path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var start := to_cell(from)
	var end := to_cell(to)
	if grid.is_point_solid(start) or grid.is_point_solid(end):return PackedVector2Array()
	var points := grid.get_point_path(start, end)
	if not points.is_empty():
		if points[0].distance_to(from) < .05:points.remove_at(0)
		if points.is_empty() or points[-1].distance_to(to) > .05:points.append(to)
	return points
