extends RefCounted
## Alternating sole contacts. Each row gives beat, floor X/Z in leg lengths,
## and the foot's facing at touchdown. The last row repeats the first.
const CHA := "dance_cha"
const SAMBA := "dance_samba"
const WALTZ := "dance_viennese"
const CHA_STEPS := [
	# Side chassés (4 & 1), checked forward break, then the reverse break.
	[0,0,0,0],[1,.14,.58,24],[2,0,.02,-8],[3,.56,.05,-12],[3.5,.68,.05,-4],
	[4,1.10,.05,12],[5,.94,-.56,-26],[6,1.10,.05,12],[7,.50,.06,18],[7.5,.36,.06,8],
	[8,0,0,0],[9,-.28,.52,-42],[10,-.09,.04,-20],[11,-.61,-.08,7],[11.5,-.72,-.03,18],
	[12,-1.05,.08,31],[13,-.69,.63,56],[14,-.95,.09,26],[15,-.48,.03,5],[15.5,-.34,.02,-9],
	# Spot turn across two bars, check the last side line and close.
	[16,0,0,-20],[17,.21,.32,36],[18,.25,.24,105],[19,.24,.16,162],[19.5,.24,.16,201],
	[20,.26,.08,248],[21,.18,.03,311],[22,0,0,354],[23,-.38,-.08,341],[23.5,-.25,0,350],[24,0,0,360],
]
const SAMBA_STEPS := [
	# Whisks, side-cross-side with the cross delayed to the 'a' of the beat.
	[0,0,0,0],[1,.52,.10,20],[1.75,.70,-.25,35],[2,.56,.10,18],
	[3,-.12,.04,-19],[3.75,-.28,-.29,-35],[4,-.12,.04,-16],
	[5,.52,.22,22],[5.75,.72,-.10,38],[6,.54,.20,21],
	[7,-.10,.12,-14],[7.75,-.28,-.23,-31],[8,-.12,.12,-17],
	# Travelling botafogos along opposing diagonals.
	[9,.26,.70,32],[9.75,.67,.89,50],[10,.27,.69,29],
	[11,-.20,1.25,-33],[11.75,-.60,1.39,-47],[12,-.22,1.24,-25],
	[13,.22,.77,38],[13.75,.67,.90,52],[14,.26,.76,28],
	[15,-.17,.27,-27],[15.75,-.63,.39,-46],[16,-.18,.23,-24],
	# A volta travelling across the front, then turn it back home.
	[17,-.52,.45,-49],[17.75,-.70,.19,-61],[18,-.84,.37,-45],
	[19,-1.06,.51,-32],[19.75,-1.22,.24,-12],[20,-1.05,.37,18],
	[21,-.64,.14,43],[21.75,-.51,-.15,53],[22,-.36,.06,35],
	[23,.05,.12,18],[23.75,.15,-.11,8],[24,0,0,0],
]
const WALTZ_STEPS := [
	# Natural turns travel around an oval, a change step opens the frame,
	# then the reverse turns unwind around the other side.
	[0,0,0,0],[1,.12,.47,48],[2,.55,.83,105],[3,.76,.89,167],
	[4,1.10,.60,225],[5,1.29,.16,293],[6,1.22,-.08,354],
	[7,1.03,-.54,409],[8,.61,-.82,472],[9,.34,-.82,531],
	[10,-.10,-.62,592],[11,-.41,-.22,656],[12,-.44,.02,716],
	[13,-.63,.45,747],[14,-.91,.74,761],[15,-1.01,.76,757],
	[16,-1.18,.52,730],[17,-1.26,.24,705],[18,-1.20,.13,685],
	[19,-.96,-.25,634],[20,-.55,-.48,573],[21,-.29,-.46,512],
	[22,.14,-.24,447],[23,.43,.18,385],[24,.46,.41,326],
	[25,.34,.87,269],[26,-.08,1.14,205],[27,-.32,1.15,146],
	[28,-.73,.94,87],[29,-.93,.52,23],[30,-.92,.28,-35],
	[31,-.69,-.08,-52],[32,-.33,-.29,-65],[33,-.14,-.31,-60],
	[34,.05,-.29,-34],[35,.12,-.10,-12],[36,0,0,0],
]
const STEPS := {CHA:CHA_STEPS, SAMBA:SAMBA_STEPS, WALTZ:WALTZ_STEPS}

# Shoulder elevation, elbow bend and forward sweep. Keep a readable diagonal
# even on the panda's short arms and give each phrase a different silhouette.
const HIP := Vector3(-54,110,48)
const LINE := Vector3(11,9,12)
const CROWN := Vector3(31,-20,33)
const OFFER := Vector3(-16,36,66)
const LOW := Vector3(-64,21,15)
const FRAME_L := Vector3(6,25,18)
const FRAME_R := Vector3(-13,51,47)
const Z := Vector3.ZERO
const CHA_ARMS := [
	[0,HIP,LINE,Vector3(0,8,-14),Vector3(-5,-4,14)],
	[1,HIP,OFFER,Vector3(10,-13,22),Vector3(-4,7,19)],
	[2,LINE,HIP,Vector3(-7,13,-23),Vector3(-9,-6,-21)],
	[3.5,OFFER,HIP,Vector3(8,-9,15),Z],[4,CROWN,LINE,Vector3(-9,17,-24),Vector3(-13,-8,-25)],
	[5,OFFER,HIP,Vector3(8,9,-23),Z],[6,HIP,LINE,Vector3(-4,-12,25),Vector3(-6,8,24)],
	[7.5,HIP,OFFER,Vector3(7,8,-10),Z],[8,LINE,CROWN,Vector3(-8,-15,26),Vector3(-12,8,24)],
	[9,LINE,HIP,Vector3(8,12,-26),Vector3(-8,-8,-19)],[10,HIP,OFFER,Vector3(4,-8,12),Z],
	[12,CROWN,HIP,Vector3(-10,17,-31),Vector3(-11,-10,-18)],
	[13,HIP,LINE,Vector3(5,-16,28),Vector3(-9,8,22)],[14,HIP,OFFER,Z,Z],
	[16,LINE,CROWN,Vector3(-8,-15,24),Vector3(-12,8,21)],
	[17,OFFER,OFFER,Vector3(7,0,13),Vector3(-6,0,-19)],[19,HIP,CROWN,Vector3(-5,5,0),Vector3(-8,0,24)],
	[21,LINE,LINE,Vector3(-7,-9,18),Vector3(-10,5,19)],[22.5,LINE,HIP,Vector3(-10,17,-28),Vector3(-12,-8,-21)],
	[23.5,LOW,OFFER,Z,Z],[24,HIP,LINE,Vector3(0,8,-14),Vector3(-5,-4,14)],
]
const SAMBA_ARMS := [
	[0,LOW,LINE,Z,Z],[1,HIP,CROWN,Vector3(-6,-13,24),Vector3(-9,9,16)],
	[2,OFFER,LINE,Vector3(8,7,-12),Z],[3,CROWN,HIP,Vector3(-6,14,-23),Vector3(-7,-9,-17)],
	[4,LINE,OFFER,Vector3(9,-6,12),Z],[5,LOW,CROWN,Vector3(-8,-17,29),Vector3(-11,9,19)],
	[6,HIP,LINE,Vector3(7,8,-17),Z],[7,CROWN,LOW,Vector3(-8,16,-29),Vector3(-11,-9,-19)],
	[8,LINE,HIP,Vector3(8,-8,15),Z],[9,OFFER,CROWN,Vector3(-10,-13,28),Vector3(-9,7,19)],
	[10,LINE,OFFER,Vector3(9,8,-14),Z],[11,CROWN,OFFER,Vector3(-9,15,-27),Vector3(-9,-9,-19)],
	[12,OFFER,LINE,Vector3(10,-7,17),Z],[13,HIP,CROWN,Vector3(-9,-16,24),Z],[14,LINE,HIP,Z,Z],
	[15,CROWN,LINE,Vector3(-9,16,-25),Vector3(-8,-6,-18)],[16,HIP,HIP,Vector3(10,0,0),Z],
	[18,CROWN,CROWN,Vector3(-11,12,-18),Vector3(-14,-7,-20)],[20,LINE,OFFER,Vector3(10,-9,24),Z],
	[22,OFFER,CROWN,Vector3(-11,-15,27),Vector3(-12,8,14)],[23,LINE,LOW,Vector3(6,10,-18),Z],[24,LOW,LINE,Z,Z],
]
const WALTZ_ARMS := [
	[0,FRAME_L,FRAME_R,Z,Vector3(-8,0,-15)],[3,FRAME_L,FRAME_R,Vector3(-4,13,8),Vector3(-11,-7,-19)],
	[6,FRAME_L,FRAME_R,Vector3(-5,-13,-7),Vector3(-10,8,-17)],[9,FRAME_L,FRAME_R,Vector3(-6,15,8),Vector3(-10,-9,-18)],
	[12,FRAME_L,FRAME_R,Vector3(-4,-11,-6),Vector3(-8,7,-14)],[15,LINE,CROWN,Vector3(-11,-18,14),Vector3(-14,12,26)],
	[18,FRAME_L,FRAME_R,Z,Vector3(-8,0,-16)],[21,FRAME_L,FRAME_R,Vector3(-5,-13,-8),Vector3(-11,7,-20)],
	[24,FRAME_L,FRAME_R,Vector3(-5,14,9),Vector3(-9,-8,-17)],[27,FRAME_L,FRAME_R,Vector3(-6,-14,-8),Vector3(-11,8,-18)],
	[30,FRAME_L,FRAME_R,Vector3(-4,13,7),Vector3(-9,-7,-17)],[33,CROWN,LINE,Vector3(-10,17,-17),Vector3(-14,-9,-28)],
	[35,OFFER,OFFER,Vector3(8,0,5),Vector3(3,0,-4)],[36,FRAME_L,FRAME_R,Z,Vector3(-8,0,-15)],
]

static func offset(row: Array) -> Vector3:
	return Vector3(row[1],0,row[2])

static func feet(p, id: String, beat: float, i: int, track: Array) -> void:
	var before: Array = track[posmod(i-1,track.size()-1)]
	var support: Array = track[i]
	var landing: Array = track[i+1]
	var t := inverse_lerp(support[0],landing[0],beat)
	var smooth := smoothstep(0.,1.,t)
	var swing := offset(before).lerp(offset(landing),smooth)
	var arch := sin(PI*t)
	var left_support := i % 2 == 0
	var weight := -1. if left_support else 1.
	var support_angle := deg_to_rad(support[3])
	var previous_angle := deg_to_rad(before[3])
	var next_angle := deg_to_rad(landing[3])
	var swing_angle := lerp_angle(previous_angle,next_angle,smooth)
	p.spin = lerp_angle(lerp_angle(previous_angle,support_angle,.5),lerp_angle(support_angle,next_angle,.5),t)
	p.weight = weight*.85*arch
	p.floor_angles = Vector2(support_angle,swing_angle) if left_support else Vector2(swing_angle,support_angle)
	swing.y = .22*arch
	match id:
		CHA:
			swing.y = .24*arch
			p.extension = .86+.10*arch-.10*sin(PI*smooth)
			p.torso.y += weight*11.*arch
		SAMBA:
			swing.y = .35*arch
			# Ankle/knee compression into the beat, then rebound through the 'a'.
			var bounce := .5-.5*cos(TAU*(beat-.08))
			p.extension = .58+.39*bounce
			p.torso.x += 7.*(1.-bounce)
			p.torso.y += weight*12.*arch
			p.gaze.y -= weight*5.*arch
		WALTZ:
			swing.y = .16*arch
			var bar := fposmod(beat,3.)
			p.extension = .67+.31*sin(PI*bar/3.)
			p.torso.y += 4.*sin(PI*beat/3.)
	p.left_step = offset(support) if left_support else swing
	p.right_step = swing if left_support else offset(support)
