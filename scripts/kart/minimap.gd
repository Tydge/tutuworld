extends Control
var heat:
	set(value):
		heat=value
		if is_instance_valid(road):road.queue_redraw()
var me:String
var road:Control

func _ready() -> void:
	road=Control.new()
	road.mouse_filter=Control.MOUSE_FILTER_IGNORE
	road.show_behind_parent=true
	add_child(road)
	road.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	road.draw.connect(draw_road)
	resized.connect(road.queue_redraw)

func xy(p:Vector2) -> Vector2:
	var bounds:Rect2=heat.track.bounds
	var fit:=minf((size.x-18.)/bounds.size.x,(size.y-18.)/bounds.size.y)
	return size*.5+(p-bounds.get_center())*fit

func draw_road() -> void:
	if heat==null:return
	var route:=PackedVector2Array()
	for p in heat.track.points:route.append(xy(p))
	road.draw_polyline(route,Color("86a5a9"),4.,true)
	var start:=xy(heat.track.at_distance(0))
	road.draw_line(start+Vector2(0,-5),start+Vector2(0,5),Color("ffdd90"),2.)

func _draw() -> void:
	if heat==null:return
	for id in heat.cars:
		var c:Dictionary=heat.cars[id]
		if id==me or c.out or c.get("away",false):continue
		draw_circle(xy(c.p),3.5,Color("f1c08a"))
	if heat.cars.has(me):
		var c:Dictionary=heat.cars[me]
		var pos:=xy(c.p)
		var dir:=Vector2.from_angle(c.heading)
		draw_circle(pos,6.,Color("164450"))
		draw_colored_polygon(PackedVector2Array([pos+dir*7.,pos-dir*4.+dir.orthogonal()*4.,pos-dir*4.-dir.orthogonal()*4.]),Color("9affdc"))

