extends RefCounted
## The west overlook trail continues onto a bench cut into the wooded ridge.
const CENTER := Vector3(-136.,48.,-8.)
const TRAIL := Vector3(-82.,33.96,-8.)
const PORCH_END := 25.5

static func ground(x:float,z:float,original:float) -> float:
	if x<CENTER.x-46. or x>TRAIL.x+5. or absf(z-CENTER.z)>45.:
		return original
	var relative:=Vector2(x-CENTER.x,z-CENTER.z)
	var outside:=Vector2(maxf(absf(relative.x)-22.,0.),maxf(absf(relative.y)-22.,0.)).length()
	var shoulder:=12.+2.4*sin(x*.139+z*.094)+1.8*sin(z*.22-x*.073)
	var graded:=lerpf(CENTER.y-.36,original,smoothstep(0.,shoulder,outside))
	if relative.x<17.:
		return graded
	var progress:=clampf((relative.x-PORCH_END)/(TRAIL.x-CENTER.x-PORCH_END),0.,1.)
	var grade:=lerpf(CENTER.y,TRAIL.y,progress)-.34
	var half_width:=lerpf(6.1,3.9,smoothstep(24.,34.,relative.x))
	var verge:=1.-smoothstep(half_width,half_width+5.,absf(relative.y))
	var end:=1.-smoothstep(TRAIL.x-1.3,TRAIL.x+1.8,x)
	return lerpf(graded,grade,verge*end)

static func clear_for_tree(p:Vector3) -> bool:
	return not (absf(p.x-CENTER.x)<24. and absf(p.z-CENTER.z)<24. or
		p.x>CENTER.x+17. and p.x<TRAIL.x+2. and absf(p.z-TRAIL.z)<6.)
