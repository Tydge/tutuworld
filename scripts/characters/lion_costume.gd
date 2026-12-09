extends Node3D
## A single-dancer festival lion. The hinged jaw, eyelids and greens follow
## the percussion phrase; the embroidered bib follows the chest, not the jaw.
const G := preload("res://scripts/geometry.gd")
var mask := Node3D.new()
var jaw := Node3D.new()
var brows: Array[Node3D] = []
var greens := Node3D.new()
var beard := Node3D.new()
var bib := Node3D.new()
var head_height: float
var scarlet := G.mat("bb2928")
var orange := G.mat("e87532")
var gold := G.mat("f4bd4f",.46)
var navy := G.mat("24363d")
var cream := G.mat("fff1cd")
var black := G.mat("201d24",.35)

func ball(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	return G.ball(parent,at,size,mat)

func setup(profile) -> void:
	head_height=profile.head_center.y
	add_child(mask)
	mask.position=profile.head_center
	mask.scale=Vector3.ONE*maxf(.99,profile.head_radii.x/.73)
	ball(mask,Vector3(0,.06,-.08),Vector3(.73,.54,.57),scarlet)
	ball(mask,Vector3(0,.10,.20),Vector3(.59,.39,.37),orange)
	for side in [-1.,1.]:
		var s:float=side
		var ear:=ball(mask,Vector3(s*.69,.31,-.12),Vector3(.24,.18,.13),gold)
		ear.rotation.z=s*.38
		ball(mask,Vector3(s*.72,.34,-.02),Vector3(.13,.095,.055),scarlet)
		for i in 6:
			var a:=i*.63
			ball(mask,Vector3(s*(.55+.069*cos(a)),.24-.076*i,.04+.16*sin(a)),Vector3(.14,.13,.13),cream)
		# Concentric painted eye plates, a dark pupil and a white catchlight.
		var eye:=Node3D.new()
		mask.add_child(eye)
		eye.position=Vector3(s*.37,.23,.40)
		eye.rotation.z=-s*.20
		eye.rotation.y=s*.25
		ball(eye,Vector3.ZERO,Vector3(.298,.296,.115),navy)
		ball(eye,Vector3(0,.004,.069),Vector3(.260,.250,.086),gold)
		ball(eye,Vector3(0,.007,.113),Vector3(.210,.205,.078),cream)
		ball(eye,Vector3(-s*.014,-.018,.164),Vector3(.152,.159,.064),G.mat("30756c"))
		ball(eye,Vector3(-s*.014,-.025,.202),Vector3(.106,.117,.051),black)
		ball(eye,Vector3(-s*.066,.040,.245),Vector3.ONE*.042,cream)
		# Painted crescents and a long raised outside corner frame each eye.
		var sweep := []
		for j in 12:
			var arc:=PI*(.06+.88*j/11.)
			sweep.append(Vector3(.271*cos(arc),.256*sin(arc),.124))
		G.line(eye,sweep,.020,scarlet)
		var brow:=Node3D.new()
		eye.add_child(brow)
		brow.position=Vector3(0,.15,.16)
		brows.append(brow)
		for i in 7:
			var x:float=(i-3)*.077
			ball(brow,Vector3(x,.09-.9*x*x+s*.20*x,0),Vector3(.075,.055,.06),cream)
		# Curled cheek ornaments follow the lacquered shell toward the ears.
		var curl := []
		for j in 14:
			var theta := j*.35
			var radius := .138*(1.-j/19.)
			curl.append(Vector3(s*(.546+radius*cos(theta)),.003+radius*sin(theta),.355-.050*cos(theta)))
		G.line(mask,curl,.031,gold)
		for j in 5:
			var mane:=ball(mask,Vector3(s*(.54+.03*sin(j*.8)),.005-j*.058,.22),Vector3(.107,.12,.102),cream)
			mane.rotation.z=s*.4
		ball(mask,Vector3(s*.184,-.067,.58),Vector3(.247,.133,.15),orange)
		ball(mask,Vector3(s*.18,-.107,.675),Vector3(.203,.049,.085),gold)
		ball(mask,Vector3(s*.10,.024,.673),Vector3(.074,.051,.039),scarlet)
	# A small forehead mirror and horn are recognizable even from the side.
	ball(mask,Vector3(0,.37,.38),Vector3(.142,.155,.059),gold)
	ball(mask,Vector3(0,.38,.427),Vector3(.099,.109,.033),G.mat("95b8af",.28))
	for s:float in [-1.,1.]:
		G.line(mask,[Vector3(s*.095,.485,.313),Vector3(s*.16,.498,.272),Vector3(s*.26,.47,.25),Vector3(s*.29,.413,.282)],.023,gold)
		G.line(mask,[Vector3(s*.14,.439,.365),Vector3(s*.19,.456,.335),Vector3(s*.23,.438,.316)],.017,navy)
	G.cylinder(mask,Vector3(0,.57,-.026),.101,.25,gold,.026)
	ball(mask,Vector3(0,.72,-.026),Vector3.ONE*.045,scarlet)
	mask.add_child(jaw)
	jaw.position=Vector3(0,-.23,.08)
	ball(jaw,Vector3(0,0,.23),Vector3(.45,.117,.38),scarlet)
	ball(jaw,Vector3(0,.05,.29),Vector3(.402,.09,.29),G.mat("683536"))
	ball(jaw,Vector3(0,-.055,.48),Vector3(.38,.059,.095),gold)
	for i in 8:
		var x:float=(i-3.5)*.083
		ball(mask,Vector3(x,-.126,.548-.6*x*x),Vector3(.048,.058,.058),cream)
	jaw.add_child(beard)
	beard.position=Vector3(0,-.08,.58)
	for i in 9:
		var x:float=(i-4)*.056
		var strand:=ball(beard,Vector3(x,-.101+.15*absf(x),-.007),Vector3(.031,.182-.19*absf(x),.037),cream)
		strand.rotation.z=x*.44
	jaw.add_child(greens)
	greens.position=Vector3(0,.075,.57)
	for i in 5:
		var leaf:=ball(greens,Vector3((i-2)*.062,.051,0),Vector3(.055,.13,.030),G.mat("68a454" if i%2 else "498354"))
		leaf.rotation.z=(2-i)*.43
	add_child(bib)
	# A flared brocade cape reaches the collar and covers the dancer's outfit.
	# Its back is longer and kicks outward when the lion bounds.
	bib.position.y=profile.body_center.y
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var colors:=[Color("bf292b"),Color("ba2830"),Color("ef963e"),Color("f5ca62"),Color("27675d"),Color("c33532"),Color("e86c35"),Color("fff0c6")]
	var bands:=[0.,.24,.43,.50,.55,.63,.84,1.]
	for j in range(bands.size()-1):
		for i in 48:
			for c:Vector2i in [Vector2i(0,0),Vector2i(1,1),Vector2i(1,0),Vector2i(0,0),Vector2i(0,1),Vector2i(1,1)]:
				var a:=TAU*(i+c.x)/48.
				var u:float=bands[j+c.y]
				var scallop:=.5+.5*cos(a*12.)
				var back:=maxf(-cos(a),0.)
				var x:float=sin(a)*(profile.body_radii.x+.15+.093*u+.032*scallop*u)
				var z:float=cos(a)*(profile.body_radii.z+.13+.09*u+.33*back*u)
				var y:float=lerpf(head_height-profile.body_center.y-.23,-profile.body_radii.y*.71,u)-(.12*back+.07*scallop)*u*u
				st.set_uv(Vector2((i+c.x)/48.,u))
				st.set_color(colors[j+c.y])
				st.set_normal(Vector3(sin(a),.19,cos(a)).normalized())
				st.add_vertex(Vector3(x,y,z))
	var brocade:=ShaderMaterial.new()
	brocade.shader=preload("res://assets/dance/lion_brocade.gdshader")
	G.mesh(bib,st.commit(),Vector3.ZERO,brocade,"ScallopedBrocade")

func pose(beat: float) -> void:
	var sniff:=smoothstep(3.8,4.8,beat)-smoothstep(6.7,7.5,beat)
	var shake:=smoothstep(18.4,19.1,beat)-smoothstep(21.3,22.4,beat)
	var bite:=smoothstep(16.8,17.7,beat)-smoothstep(18.2,18.65,beat)
	var lift:=smoothstep(8.2,9.2,beat)-smoothstep(9.3,10.45,beat)+smoothstep(14.1,15.35,beat)-smoothstep(15.6,17.,beat)
	mask.position.y=head_height+.07*lift-.095*sniff
	mask.rotation_degrees=Vector3(13.*sniff-14.*lift+6.*sin(PI*beat),24.*sin(PI*beat*.5)*sniff+19.*sin(PI*beat)*shake,7.*sin(PI*beat*.5))
	jaw.rotation.x=deg_to_rad(6.+10.*pow(sin(PI*beat*.5),2.)+23.*bite+16.*lift)
	beard.rotation.x=deg_to_rad(10.*sin(PI*beat*.5-.7)+16.*lift)
	for i in brows.size(): brows[i].rotation.z=(1. if i==0 else -1.)*.20*sin(PI*beat)
	greens.visible=beat>=18.15 and beat<21.5
	var toss:=smoothstep(19.8,21.5,beat)
	greens.position=Vector3(.24*toss,.075+.78*sin(PI*toss)-.34*toss,.57+.56*toss)
	greens.rotation.z=toss*3.1
	bib.rotation.z=.08*sin(PI*beat*.5)
