extends RefCounted
## Garden coordinates are shared by the island terrain, maps, clients and server.
const WestRidge=preload("res://scripts/valley/spring_terrace.gd")
const SIZE := 40.0
const HALF := SIZE * .5
const BRIDGE_WIDTH := 4.6
const PORCH_WIDTH := 9.6
const PORCH_END := 25.5
const MAPS := {
	"city": {"name":"潮声海汤","center":Vector3(-18,.19,80),"shore":Vector3(-18,.075,38),"stone":"b1ab9e","trim":"357b79","wood":"9a7154","directions":"南滩长椅向西，沿海边木栈道"},
	"valley": {"name":"眠溪山汤","center":WestRidge.CENTER,"shore":WestRidge.TRAIL,"stone":"9b9d86","trim":"637b52","wood":"8b694d","directions":"从溪桥西岸沿古杉山径上行，在西岭观景台旁入园"},
	"icefield": {"name":"霜灯雪汤","center":Vector3(5,1.10,-12),"shore":Vector3(-32,1.403,-12),"stone":"b1b9ba","trim":"516f83","wood":"92735e","directions":"沿霜石工具铺门前的商街往东，从雪灯石径走上蓝冰湖畔"},
	"jade": {"name":"玉津兰汤","center":Vector3(129,8.20,-84),"shore":Vector3(129,6.035,-52),"stone":"b5aa92","trim":"854c40","wood":"8d6349","directions":"从东桥北口进藕香水榭，沿荷池东侧小径上行"},
	"aegean": {"name":"白崖星汤","center":Vector3(19.5,43.,-163),"shore":Vector3(19.5,41.59,-125),"stone":"d4c5af","trim":"477c9c","wood":"a67c55","directions":"穿过山城，到落日观测台东北的橄榄坡，循蓝白石径上行"}
}

static func center(map_id: String) -> Vector3:
	return MAPS[map_id].center

static func approach(map_id: String) -> Vector3:
	return MAPS[map_id].shore

static func shore_direction(map_id: String) -> Vector3:
	var offset := approach(map_id)-center(map_id)
	return Vector3(offset.x,0.,offset.z).normalized()

static func entrance(map_id: String) -> Vector3:
	return center(map_id) + shore_direction(map_id) * 22.0

## The garden grid begins just inside the timber gate. The reception desk and
## its tip box remain on the wider public porch where visitors can pass them.
static func garden_entry(map_id: String) -> Vector3:
	return center(map_id) + shore_direction(map_id) * (HALF - 1.)

static func outside(map_id: String, slot: int = 0) -> Vector3:
	var forward := shore_direction(map_id)
	var right := forward.cross(Vector3.UP)
	var col: int = [0,1,-1,2,-2][posmod(slot,5)]
	return center(map_id) + forward * (23.75 + floori(float(slot)/5.0)*.95) + right*col*.92 + Vector3.UP*.055

static func bounds(map_id: String) -> Rect2:
	var c := center(map_id)
	return Rect2(c.x-HALF, c.z-HALF, SIZE, SIZE)

static func within(map_id: String, p: Vector3, margin: float = 0.0) -> bool:
	return bounds(map_id).grow(margin).has_point(Vector2(p.x,p.z))

static func on_deck(map_id: String, p: Vector3) -> bool:
	var offset := p-center(map_id)
	if maxf(absf(offset.x),absf(offset.z)) <= HALF+.32:
		return true
	var forward := shore_direction(map_id)
	var along := offset.dot(forward)
	var across := absf(offset.dot(forward.cross(Vector3.UP)))
	if along < HALF or along > (approach(map_id)-center(map_id)).dot(forward)+.15:
		return false
	return across <= (PORCH_WIDTH*.5-.22 if along <= PORCH_END else BRIDGE_WIDTH*.5-.22)

static func floor_height(map_id: String, p: Vector3) -> float:
	var c := center(map_id)
	var shore := approach(map_id)
	var direction := shore_direction(map_id)
	var distance := (shore-c).dot(direction)
	return lerpf(c.y,shore.y,clampf(((p-c).dot(direction)-PORCH_END)/(distance-PORCH_END),0.,1.))

## Distance from the paving edge, used when landscaping and reserving undergrowth.
static func landscape_distance(map_id:String, point:Vector2) -> float:
	var c:=center(map_id)
	var offset:=Vector3(point.x-c.x,0.,point.y-c.z)
	var direction:=shore_direction(map_id)
	var distance:=(approach(map_id)-c).dot(direction)
	var along:=offset.dot(direction)
	var across:=absf(offset.dot(direction.cross(Vector3.UP)))
	var deck:=Vector2(absf(offset.x)-20.4,absf(offset.z)-20.4).max(Vector2.ZERO).length()
	var porch:=Vector2(across-PORCH_WIDTH*.5,maxf(HALF-along,along-PORCH_END)).max(Vector2.ZERO).length()
	var path:=Vector2(across-BRIDGE_WIDTH*.5,maxf(PORCH_END-along,along-distance)).max(Vector2.ZERO).length()
	return minf(deck,minf(porch,path))

## Baked ground and its physics receive the same gentle cut and fill. Leave
## clearance beneath paving and feather back to the original hillside outside.
static func landscaped_height(map_id:String, point:Vector2, natural:float) -> float:
	var c:=center(map_id)
	var end:=approach(map_id)
	var along:=shore_direction(map_id)
	var here:=Vector3(point.x,0.,point.y)
	var distance:=(end-c).dot(along)
	var offset:=(here-c).dot(along)
	var edge:=landscape_distance(map_id,point)
	var blend:=smoothstep(.8,6.5,edge)
	var cut:=lerpf(.36,.04,smoothstep(distance-4.,distance,offset))
	return lerpf(floor_height(map_id,here)-cut,natural,blend)

static func saved_position(map_id: String, p: Vector3) -> bool:
	return MAPS.has(map_id) and p.is_finite() and on_deck(map_id,p) and p.y>=floor_height(map_id,p)-.6 and p.y<=floor_height(map_id,p)+5.

static func from_row(map_id: String, row: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP,int(row.rot)*PI*.5),center(map_id)+Vector3(row.x,0,row.z))

## Draw in world X/Z coordinates so the bath, bridge and live player marker agree.
static func draw_map_site(map:Control, map_id:String) -> void:
	var area:=bounds(map_id)
	var p:=area.get_center()
	var land:=approach(map_id)
	map.draw_line(Vector2(land.x,land.z),p,Color("a88961"),BRIDGE_WIDTH,true)
	map.draw_rect(area,Color("add1c2"))
	map.draw_rect(area,Color("467e79"),false,.9)
	var ink:=Color("2e645f")
	map.draw_arc(p,7.,0.,PI,18,ink,1.3,true)
	map.draw_line(p-Vector2(7.,0),p+Vector2(7.,0),ink,.9,true)
	for x:float in [-3.6,0.,3.6]:
		var steam:=PackedVector2Array()
		for i in 8:
			var t:=i/7.
			steam.append(p+Vector2(x+sin(t*TAU)*.65,-1.5-t*6.2))
		map.draw_polyline(steam,ink,.85,true)
