extends SceneTree
## Simulate the silk on the actual dancers at 60 Hz, then store one seamless
## period at 30 Hz. Remote spectators can enter at any beat without a warm-up.
const Animals := preload("res://scripts/characters/animal_factory.gd")
const Clip := preload("res://scripts/characters/sleeve_clip.gd")
const R := Clip.ROWS
const N := Clip.FRAMES*2
const DT := 1./60.
const PERIOD := 16.8
const LENGTH := 1.69
# Beat, signed wrist flick on each side. A narrow crest travels down the
# cloth after each throw; the opposite hand gathers before its own cast.
const FLICKS := preload("res://scripts/characters/yujing_score.gd").SLEEVE_CASTS
var transforms: Array[Transform3D]=[]
var wrists: Array[PackedVector3Array]=[]
var heads: Array[Transform3D]=[]

func _initialize() -> void: call_deferred("run")

func run() -> void:
	for species in Animals.Catalog.ids():
		var actor := Animals.create(species)
		root.add_child(actor)
		actor.set_physics_process(false)
		actor.network_replica=true
		actor.trigger_emote("jade_sleeves")
		actor.animate_pose(DT)
		transforms.clear()
		heads.clear()
		wrists=[PackedVector3Array(),PackedVector3Array()]
		for k in N:
			actor.dance_rig.apply("jade_sleeves",PERIOD+(k*DT))
			transforms.append(actor.visual.transform)
			heads.append(actor.visual.transform*actor.head.transform)
			for i in 2:
				wrists[i].append(actor.visual.transform*actor.dance_rig.arms[i].tip)
		var clip:=Clip.new()
		clip.centers.resize(Clip.FRAMES*2*R)
		clip.widths.resize(clip.centers.size())
		for i in 2: simulate(clip, actor.rig_profile, i)
		finish_edges(clip,actor.rig_profile)
		var path := "res://assets/dance/sleeves_%s.res"%species
		if ResourceSaver.save(clip,path,ResourceSaver.FLAG_COMPRESS) != OK: quit(1);return
		actor.stop_emote()
		actor.free()
		print("BAKED ",species)
	quit()

func pulse(beat: float, hand: int) -> float:
	var value:=0.
	for key in FLICKS:
		if key[1]!=hand: continue
		var t:=fposmod(beat-float(key[0])+12.,24.)-12.
		value+=exp(-pow((t-.10)/.52,2.))*2.15-exp(-pow((t-1.09)/.55,2.))*.72
	return value

func simulate(clip: Clip,profile,hand: int) -> void:
	var sign_:= -1. if hand==0 else 1.
	var strand:=PackedVector3Array()
	var previous:=PackedVector3Array()
	var goals:=PackedVector3Array()
	strand.resize(R)
	previous.resize(R)
	goals.resize(R)
	var step_len:=LENGTH/(R-1)
	# The guide represents the air entrained by each cuff. Gravity, inertia,
	# fixed segment lengths and floor contact determine the final centerline.
	for tick in range(2*N):
		var k:=tick%N
		var at:=wrists[hand][k]
		var body:=transforms[k]
		var head:=heads[k]
		var to_head:=head.affine_inverse()
		goals[0]=at
		for j in range(1,R):
			var u:=j/float(R-1)
			var past:=posmod(k-roundi(54.*u),N)
			var v:Vector3=(wrists[hand][past]-wrists[hand][posmod(past-4,N)])/(4.*DT)
			var past_beat:=past*24./N
			var lift:=pulse(past_beat,hand)
			var source:=transforms[past].basis.orthonormalized()
			var whirl:=smoothstep(9.8,10.65,past_beat)-smoothstep(12.05,12.9,past_beat)
			var crest:=smoothstep(3.2,4.,past_beat)-smoothstep(4.8,5.5,past_beat) if hand==1 else smoothstep(15.7,16.5,past_beat)-smoothstep(17.6,18.5,past_beat)
			var launch:=source*Vector3(sign_*(.92-.22*u+.58*whirl),.08+.77*whirl+.84*crest, .32+.37*sin(past_beat*PI/4.+hand)-.46*whirl)
			launch+=Vector3.UP*(lift*(1.15+.64*u)-.34-.62*u)
			launch+=v.limit_length(4.)*(.20-.44*u)
			# A cast carries the outer hem around the body on a longer delay.
			goals[j]=goals[j-1]+launch.normalized()*step_len
		if tick==0:
			strand=goals.duplicate()
			previous=goals.duplicate()
		for j in range(1,R):
			var old:=strand[j]
			var u:=j/float(R-1)
			var restore:float=lerpf(210.,70.,u)
			var force:Vector3=(goals[j]-old)*restore+Vector3.DOWN*2.0
			strand[j]=old+(old-previous[j])*.919+force*DT*DT
			previous[j]=old
		strand[0]=at
		for iteration in 8:
			for j in range(1,R):
				var d:=strand[j]-strand[j-1]
				var correction:=d.normalized()*(d.length()-step_len)
				var share:=1. if j==1 else .52
				strand[j]-=correction*share
				strand[j-1]+=correction*(1.-share)
				# Keep silk out of the face and leave room for its lower fold at the floor.
				var radii:Vector3=profile.head_radii+Vector3.ONE*lerpf(.075,.23,smoothstep(0.,.42,j/float(R-1)))
				var h:Vector3=(to_head*strand[j])/radii
				if h.length_squared()<1.: strand[j]=head*(h.normalized()*radii)
				strand[j].y=maxf(.095,strand[j].y)
			for j in range(2,R):
				var chord:=strand[j]-strand[j-2]
				if chord.length() < 1.76*step_len:
					var open:=chord.normalized()*(1.76*step_len-chord.length())*.38
					strand[j]+=open
					if j>2: strand[j-2]-=open
		if tick<N or k%2!=0:continue
		var inv:=body.basis.inverse()
		for j in R:
			var u:=j/float(R-1)
			var tangent:Vector3=(strand[mini(R-1,j+1)]-strand[maxi(0,j-1)]).normalized()
			# The weft turns with the cuff, with a delayed twist toward the hem.
			# A compliant projection leaves the cloth width continuous even
			# when an edge-on fold points directly along the warp.
			var wave:=TAU*k/N*4.-3.6*u+hand*1.7
			var roll:=.49+.69*sin(wave)*(.4+.6*u)+.41*sin(2.*wave+.8)*u
			var preferred:Vector3=(body.basis*Vector3(sign_*.13*sin(wave+.3),cos(roll),sin(roll))).normalized()
			var across:=(preferred-tangent*(.69*preferred.dot(tangent))).normalized()
			var width:=lerpf(.058,.188,smoothstep(0.,.56,u))*(1.+.045*sin(PI*u))
			var p:=strand[j]
			# When the cloth reaches the stage, lay its broad face down.
			# Use the local forward direction to preserve the weft at tight curls.
			var ground:=1.-smoothstep(.13,.36,p.y)
			var flat:=body.basis*Vector3(sign_*.14,0,1.)
			flat.y=0.
			across=across.slerp(flat.normalized(),.83*ground).normalized()
			p.y=maxf(p.y,.015+absf(across.y)*width)
			if j>0:
				var radii:Vector3=profile.head_radii+Vector3.ONE*.052
				var h:Vector3=(to_head*p)/radii
				var w:Vector3=(to_head.basis*(across*width))/radii
				var along:=clampf(-h.dot(w)/maxf(.00001,w.length_squared()),-1.,1.)
				var closest:=h+along*w
				if closest.length()<1.:
					p+=head.basis*(radii*(closest.normalized()-closest))
			var index:=(floori(k/2.)*2+hand)*R+j
			clip.centers[index]=inv*(p-at) if j>0 else Vector3.ZERO
			clip.widths[index]=inv*(across*width)

func finish_edges(clip: Clip, profile) -> void:
	# Filter the weft over the circular seam before compensating both edges
	# against the moving head and floor. The cuff stays attached at row zero.
	var raw:=clip.widths.duplicate()
	for frame in Clip.FRAMES:
		var body:=transforms[frame*2]
		var head:=heads[frame*2]
		var inv:=head.affine_inverse()
		for side in 2:
			var wrist:=wrists[side][frame*2]
			for j in R:
				var index:=(frame*2+side)*R+j
				var w:=Vector3.ZERO
				for off in range(-3,4):
					var other:=(posmod(frame+off,Clip.FRAMES)*2+side)*R+j
					w+=raw[other]*(4.-absf(off))
				w=w.normalized()*raw[index].length()
				clip.widths[index]=w
				if j==0:continue
				var p:=body.basis*clip.centers[index]+wrist
				var width:=body.basis*w
				p.y=maxf(p.y,.053+absf(width.y))
				var radii:Vector3=profile.head_radii+Vector3.ONE*.056
				var h:Vector3=(inv*p)/radii
				var d:Vector3=(inv.basis*width)/radii
				var closest:=h+d*clampf(-h.dot(d)/maxf(.00001,d.length_squared()),-1.,1.)
				if closest.length()<1.:p+=head.basis*(radii*(closest.normalized()-closest))
				clip.centers[index]=body.basis.inverse()*(p-wrist)
