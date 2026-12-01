extends RefCounted
const M=preload("res://scripts/aegean/masonry.gd")
static func twig(m:RefCounted,a:Vector3,b:Vector3,rad:float,tint:String) -> void:
	var tangent:=(b-a).normalized();var u:=tangent.cross(Vector3.BACK)
	if u.length_squared()<.1:u=tangent.cross(Vector3.UP)
	u=u.normalized()*rad;var v:=u.cross(tangent)
	for j in 5:
		var start:=u*cos(TAU*j/5.)+v*sin(TAU*j/5.);var end:=u*cos(TAU*(j+1)/5.)+v*sin(TAU*(j+1)/5.)
		m.face(a+start,a+end,b+end*.65,b+start*.65,(start+end).normalized(),tint)
static func leaf(m:RefCounted,p:Vector3,dir:Vector3,width_:float,tint:String) -> void:
	var side:=dir.cross(Vector3.FORWARD).normalized()*width_
	var base:=p-dir*.38;var tip:=p+dir*.69
	var left:=p-side;var right:=p+side
	var ridge:=p+Vector3.BACK*.036
	for tri in [[base,left,ridge],[left,tip,ridge],[tip,right,ridge],[right,base,ridge]]:
		m.polygon(tri,Vector3.BACK,M.ink(tint));m.polygon(tri,Vector3.FORWARD,M.ink(tint))
static func spray(m:RefCounted,rng:RandomNumberGenerator,p:Vector3,rad:float) -> void:
	var rotation:=Vector3(rng.randf_range(-.28,.28),rng.randf_range(-.88,.88),rng.randf_range(-.60,.60))
	var size_:=rad*rng.randf_range(1.9,2.72)
	var across:=size_ if rng.randf()>.5 else -size_
	var basis_:=Basis.from_euler(rotation)*Basis.from_scale(Vector3(across,size_,size_))
	m.flowering_stems.append(Transform3D(basis_,p+Vector3.BACK*.095))
	# Solid leaves under the cutout preserve volume from the side and at distance.
	for j in 4:
		var point:=p+Vector3(rng.randf_range(-1,1)*rad,rng.randf_range(-1,1)*rad*.79,rng.randf_range(-.40,.55)*rad)
		var angle:=rng.randf_range(0,TAU)
		var direction:=Vector3(sin(angle),cos(angle),rng.randf_range(-.30,.65)).normalized()
		leaf(m,point,direction*rng.randf_range(.21,.36),rng.randf_range(.048,.087),["476b42","608546","728f43","5b8044"][j%4])
		if j%3!=0:
			point+=Vector3.BACK*.07
			var dye:String=["c32975","cd3286","dd4489","e966a0","c4418b"][rng.randi_range(0,4)]
			for k in 3:
				var az:=angle+TAU*k/3.
				leaf(m,point+Vector3(sin(az)*.043,cos(az)*.043,.02),Vector3(sin(az),cos(az),.18)*.15,.049,dye)
			m.polygon([point+Vector3(-.018,-.018,.052),point+Vector3(.014,-.012,.052),point+Vector3(.004,.019,.052)],Vector3.BACK,M.ink("efd98a"))
static func espalier(m:RefCounted,rng:RandomNumberGenerator,p:Vector3,side:float) -> void:
	var last:=p
	for i in range(1,20):
		var t:=i/19.;var q:=p+Vector3(side*(maxf(0.,t-.48)*5.2+.13*sin(t*9.)),minf(t*1.8,1.)*3.48+.17*sin(t*11.),.07+.055*sin(t*17.))
		twig(m,last,q,.045*(1.-t*.69),"826651");last=q
		for j in 2:
			var v:=q+Vector3(rng.randf_range(-.46,.48),rng.randf_range(-.38,.27),rng.randf_range(.06,.24))
			twig(m,q,v,.021,"798051");spray(m,rng,v,.26 if i<8 else .36)
