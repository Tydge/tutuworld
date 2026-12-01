extends RefCounted
const G=preload("res://scripts/geometry.gd")
const Shell=preload("res://scripts/appearance/winter_outfit.gd")
static func fit(root: Node3D,rig: Resource,item: Dictionary,cloth: Material) -> void:
	var style:String=item.style;var trim:=G.mat(item.accent,.48)
	if item.slot=="head":
		root.position=rig.hat_offset;root.scale=rig.headwear_scale
		var y:=.0
		G.mesh(root,Shell.shell(style,[Vector3(y-.05,.48,.40),Vector3(y+.015,.48,.40),Vector3(y+.05,.46,.38)]),Vector3.ZERO,cloth)
		if style=="aegean_laurel":
			for k in range(16):
				var a:=TAU*k/16.;var leaf:=G.ball(root,Vector3(sin(a)*.46,.05+cos(a)*.018,cos(a)*.38),Vector3(.045,.11,.025),cloth if k%4 else trim)
				leaf.rotation=Vector3(.25,a,.75 if k<8 else -.75)
		else:
			for side in [-1,1]:
				G.ball(root,Vector3(side*.43,-.13,-.09),Vector3(.037,.18,.033),cloth)
				G.ball(root,Vector3(side*.43,-.28,-.09),Vector3(.045,.052,.042),trim)
	elif item.slot=="neck":
		root.position=rig.neck_center
		var r:Vector2=rig.neck_radii
		G.mesh(root,Shell.shell(style+rig.species_id,[Vector3(-.032,r.x+.033,r.y+.035),Vector3(.009,r.x+.035,r.y+.036)]),Vector3.ZERO,cloth)
		var front:=maxf(r.y+.04,rig.body_radii.z+.046)
		for k in 9:
			var t:float=(k-4)/4.;var p:=Vector3(t*.23,-.11*(1.-t*t),front-.07*t*t)
			G.ball(root,p,Vector3(.027,.025,.019) if style=="aegean_coin" else Vector3(.043,.046,.035),trim if k%2==0 else cloth)
		if style=="aegean_coin":
			G.ball(root,Vector3(0,-.17,front),Vector3(.092,.09,.022),trim)
			for side in [-1,1]:G.ball(root,Vector3(side*.031,-.15,front+.021),Vector3(.016,.021,.008),cloth)
	else:
		root.position=rig.body_center;var r:Vector3=rig.body_radii
		var rings:Array=[Vector3(-r.y*.91,r.x*1.11+.03,r.z*1.10+.03),Vector3(-r.y*.3,r.x*1.08+.02,r.z*1.08+.03),Vector3(r.y*.06,r.x+.035,r.z+.035),Vector3(r.y*.60,r.x*.91+.035,r.z*.9+.03),Vector3(r.y*.91,r.x*.63,r.z*.65)]
		G.mesh(root,Shell.shell(style+rig.species_id,rings),Vector3.ZERO,cloth,"LinenPleats")
		var waist:=Vector3(r.y*.04,r.x+.049,r.z+.05)
		G.mesh(root,Shell.shell(style+"belt"+rig.species_id,[waist-Vector3(.043,0,0),waist+Vector3(.036,0,0)]),Vector3.ZERO,trim)
		for i in 7:
			var a:float=(i-3)*.30;var upper:=Vector3(sin(a)*r.x*.97,-r.y*.03,cos(a)*(r.z+.04));var lower:=Vector3(sin(a)*(r.x*1.1+.02),-r.y*.83,cos(a)*(r.z*1.1+.04))
			G.capsule(root,upper,lower,.017,cloth)
		var side:=1. if style=="aegean_peplos" else -1.
		var pin:=Vector3(side*r.x*.57,r.y*.62,r.z*.74+.045)
		G.capsule(root,pin,Vector3(-side*r.x*.61,r.y*.03,r.z*.92+.05),.045,trim)
		G.ball(root,pin,Vector3.ONE*.056,trim)
