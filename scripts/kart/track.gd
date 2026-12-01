extends RefCounted
## Closed, arc-length indexed driving line. The renderer and both authorities use metres.
const ICE_LIMITS:=Vector2(.235,.465)
const ICE_RAMP_M:=5.0
const WIDTH := 7.0 # half the paved width
const MARSHAL := Vector3(4.8, .12, 9.0)
const Courses = preload("res://scripts/kart/courses.gd")
var id:String
var title:String
var bounds:=Rect2()
var points := PackedVector2Array()
var lengths := PackedFloat32Array()
var length := 0.0

func _init(course:String="coast") -> void:
	id=course if course in Courses.IDS else "coast"
	title=Courses.TITLES[id]
	var knots:Array=Courses.LINES[id]
	var curve := Curve2D.new()
	curve.bake_interval = 2.5
	for i in knots.size()+1:
		var k := i % knots.size()
		var handle: Vector2 = (knots[(k+1)%knots.size()] - knots[posmod(k-1,knots.size())]) / 6.0
		curve.add_point(knots[k], -handle, handle)
	var baked := curve.get_baked_points()
	for p in baked:
		if not points.is_empty():
			var span := p.distance_to(points[-1])
			if span < .01: continue
			length += span
		bounds=Rect2(p,Vector2.ZERO) if points.is_empty() else bounds.expand(p)
		points.append(p)
		lengths.append(length)

func at_distance(distance: float) -> Vector2:
	var s := fposmod(distance,length)
	var i := clampi(lengths.bsearch(s)-1,0,points.size()-2)
	return points[i].lerp(points[i+1], (s-lengths[i])/(lengths[i+1]-lengths[i]))

func tangent_at(s: float) -> Vector2:
	return (at_distance(s+.6)-at_distance(s-.6)).normalized()

func sample(p: Vector2, near_s: float=INF) -> Dictionary:
	var best := INF
	var index := 0
	var nearest := Vector2.ZERO
	# A moving kart stays within the adjacent baked segments during a physics step.
	# Full search remains available for an arbitrary point on the map.
	var segments:=points.size()-1
	var local_search:=is_finite(near_s)
	var start:=lengths.bsearch(fposmod(near_s,length))-6 if local_search else 0
	for n in (12 if local_search else segments):
		var i:=posmod(start+n,segments)
		var foot := Geometry2D.get_closest_point_to_segment(p,points[i],points[i+1])
		var d := foot.distance_squared_to(p)
		if d < best:
			best = d
			index = i
			nearest = foot
	var tangent := (points[index+1]-points[index]).normalized()
	return {"index":index,"point":nearest,"s":lengths[index]+nearest.distance_to(points[index]),"tangent":tangent,"side":tangent.cross(p-nearest)}

func elevation(p: Vector2) -> float:
	match id:
		"valley":
			var crest:=2.8*exp(-pow((p.x-24.)/9.6,2.))*smoothstep(18.,33.,p.y)
			var ridge:=2.1*exp(-pow((p.x+14.)/12.,2.))*(1.-smoothstep(-45.,-22.,p.y))
			return 2.7+5.8*smoothstep(-12.,64.,p.x)+2.6*sin(p.y*.035)+1.4*sin(p.x*.047)+crest+ridge
		"icefield":return .72+4.2*(1.-smoothstep(-70.,8.,p.x))+1.8*(1.-smoothstep(-44.,5.,p.y))*(1.-smoothstep(22.,57.,p.x))
		"jade":return 1.3+2.8*(1.-smoothstep(-66.,-22.,p.y))+1.6*(1.-smoothstep(5.,23.,absf(p.x+10.)))
	return .9 + 2.6 * smoothstep(12.,55.,-p.y) + .85 * sin(p.x*.045)

func podium_center() -> Vector2:
	return Vector2(-19.,19.) if id=="icefield" else Vector2.ZERO

func ice_amount(s:float) -> float:
	if id!="icefield":return 0.
	var distance_on_lap:=fposmod(s,length)
	return smoothstep(length*ICE_LIMITS.x,length*ICE_LIMITS.x+ICE_RAMP_M,distance_on_lap)*(1.-smoothstep(length*ICE_LIMITS.y-ICE_RAMP_M,length*ICE_LIMITS.y,distance_on_lap))

func xyz(p: Vector2, above: float=0.) -> Vector3:
	return Vector3(p.x,elevation(p)+above,p.y)

