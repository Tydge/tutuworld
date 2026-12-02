extends RefCounted
const Mason=preload("res://scripts/aegean/masonry.gd")
## Both the placed city houses and the building editor render the same Cycladic roof modules.
static func create(parent: Node3D,form: String,w: float,d: float,y: float) -> void:
	if form=="aegean_cathedral":
		preload("res://scripts/aegean/basilica.gd").build(parent,w,d,y)
		return
	var m:=Mason.new();var white:="fff1d8";var blue:="1759ac"
	m.box(Vector3(0,y+.08,0),Vector3(w+.36,.26,d+.36),white)
	if form=="aegean_dome":
		var r:=minf(w,d)*.36;var drum:=r*.63
		m.turned(Vector3(0,y,0),Vector2.ONE*r,[Vector2(1,0),Vector2(1,drum),Vector2(1.035,drum+.08),Vector2(1.035,drum+.22)],"f2e5ce",40)
		for i in 12:
			var a:=TAU*i/12.;var p:=Vector3(cos(a)*r,y+drum*.48,sin(a)*r)
			var norm:=Vector3(cos(a),0,sin(a));var tangent:=Vector3(-sin(a),0,cos(a))*.17
			m.polygon([p-tangent+norm*.04-Vector3.UP*.42,p+tangent+norm*.04-Vector3.UP*.42,p+tangent+norm*.04+Vector3.UP*.30,p+norm*.04+Vector3.UP*.48,p-tangent+norm*.04+Vector3.UP*.30],norm,Mason.ink("264571"))
		var profile:Array=[]
		for k in range(15):
			var a:=PI*.5*k/14.;profile.append(Vector2(maxf(.003,cos(a)),sin(a)*r*.94))
		m.turned(Vector3(0,y+drum+.22,0),Vector2.ONE*(r+.11),profile,blue,48)
		var cap_y:=y+drum+r*.94+.23
		m.ellipsoid(Vector3(0,cap_y+.06,0),Vector3.ONE*.19,"efe2bc")
		m.box(Vector3(0,cap_y+.42,0),Vector3(.10,.72,.12),white)
		m.box(Vector3(0,cap_y+.49,0),Vector3(.43,.09,.14),white)
		# A freestanding campanile occupies the front corner of the same roof plan.
		var anchor:=Vector3(-w*.38,y,d*.39);var spacing:=.65
		for post in [-1,1]:
			m.box(anchor+Vector3(post*spacing,1.12,0),Vector3(.33,2.30,.72),white)
			m.box(anchor+Vector3(post*spacing,.17,0),Vector3(.48,.29,.87),"e5d4b8")
		for k in 20:
			var a:=PI*k/20.;var b:=PI*(k+1)/20.
			var v:=Vector3(cos(a),sin(a),0);var u:=Vector3(cos(b),sin(b),0)
			for side:float in [-1.,1.]:
				var o:=anchor+Vector3(0,2.22,side*.36)
				m.face(o+v*.51,o+u*.51,o+u*.83,o+v*.83,Vector3.BACK*side,white)
			var p:=anchor+Vector3.UP*2.22
			m.face(p+v*.83+Vector3.FORWARD*.36,p+v*.83+Vector3.BACK*.36,p+u*.83+Vector3.BACK*.36,p+u*.83+Vector3.FORWARD*.36,(v+u).normalized(),white)
		m.box(anchor+Vector3.UP*2.60,Vector3(.06,.51,.07),"867355")
		m.turned(anchor+Vector3.UP*1.70,Vector2.ONE*.31,[Vector2(1,0),Vector2(.94,.07),Vector2(.55,.25),Vector2(.44,.39),Vector2(.14,.46)],"9b784b",20)
		m.ellipsoid(anchor+Vector3.UP*1.68,Vector3.ONE*.06,"806a48")
		m.box(anchor+Vector3.UP*3.25,Vector3(.09,.50,.10),white);m.box(anchor+Vector3.UP*3.31,Vector3(.33,.085,.12),white)
	elif form=="aegean_vault":
		var last:=Vector2.ZERO
		for i in range(25):
			var a:=PI*i/24.;var here:=Vector2(cos(a)*w*.475,sin(a)*w*.23)
			if i>0:
				m.face(Vector3(last.x,y+last.y,d*.49),Vector3(here.x,y+here.y,d*.49),Vector3(here.x,y+here.y,-d*.49),Vector3(last.x,y+last.y,-d*.49),Vector3(cos(a-.065),sin(a-.065)*2.,0).normalized(),white)
				for side:float in [-1.,1.]:
					m.polygon([Vector3(last.x,y,d*.49*side),Vector3(here.x,y,d*.49*side),Vector3(here.x,y+here.y,d*.49*side),Vector3(last.x,y+last.y,d*.49*side)],Vector3.BACK*side,Mason.ink("f4e5cb"))
			last=here
	else:
		for side in [-1,1]:
			m.box(Vector3(side*(w*.5-.10),y+.29,0),Vector3(.20,.45,d-.40),white)
			m.box(Vector3(0,y+.29,side*(d*.5-.1)),Vector3(w,.45,.20),white)
		m.box(Vector3(w*.30,y+.66,-d*.28),Vector3(.62,1.22,.62),"f4e2c6")
		m.box(Vector3(w*.30,y+1.30,-d*.28),Vector3(.82,.16,.82),white)
		if form=="aegean_loft":
			var c:=Vector3(-w*.20,y+.16,-d*.17);var span:=Vector3(w*.46,2.32,d*.54)
			m.box(c+Vector3.UP*1.16,span,"efe5d1");m.box(c+Vector3.UP*2.37,Vector3(span.x+.23,.16,span.z+.20),white)
			m.box(c+Vector3(.25,1.,span.z*.5+.035),Vector3(1.08,2.10,.10),"3a688d")
			m.box(c+Vector3(.25,2.09,span.z*.5+.08),Vector3(1.32,.12,.17),"ddcbb2")
			for step in 7:
				var size_y:float=(step+1)*.33
				m.box(c+Vector3(span.x*.5+.61,size_y*.5,span.z*.54-step*.39),Vector3(1.13,size_y,.39),"e0d4bf")
		elif form=="aegean_pergola":
			var c:=Vector3(-w*.18,y+.15,-d*.08)
			for side in [-1,1]:
				for corner in [-1,1]:m.box(c+Vector3(side*w*.24,1.05,corner*d*.23),Vector3(.14,2.12,.14),"a08260")
				m.box(c+Vector3(side*w*.24,2.15,0),Vector3(.16,.16,d*.52),"a08260")
			for i in range(8):
				var z:float=(i-3.5)*d*.067
				m.box(c+Vector3(0,2.26,z),Vector3(w*.55,.095,.12),"bca68a")
			var rng:=RandomNumberGenerator.new();rng.seed=9081
			for i in 15:
				var q:=c+Vector3(rng.randf_range(-w*.25,w*.25),rng.randf_range(2.10,2.34),rng.randf_range(-d*.24,d*.24))
				preload("res://scripts/aegean/flowers.gd").spray(m,rng,q,.31)
	m.build(parent,"CycladicRoof")
