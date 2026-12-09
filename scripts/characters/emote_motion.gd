extends RefCounted

const Score := preload("res://scripts/characters/dance_score.gd")
const STAGE_KEYS := {KEY_F10: Score.BALLET, KEY_F11: Score.STREET, KEY_F12: Score.CLOUD}
# F1 through F9, in the same order as the controls shown in Settings.
const SOCIAL := ["wave", "cheer", "thanks", "love", "agree", "refuse", "snicker", "sweat", "shock"]
const ENCORES := ["listen", "beckon", "hush", "lookout", "savor", "proud", "shrug", "yawn", "applaud", "bashful"]
const ENCORE_NAMES := ["侧耳细听", "招爪过来", "悄悄保密", "踮脚张望", "闻闻香气", "得意挺胸", "摊爪无奈", "打个哈欠", "为你鼓掌", "害羞扭身"]
const BALLROOM_KEYS := {KEY_J: Score.CHA, KEY_K: Score.SAMBA, KEY_L: Score.WALTZ}
const SHORT_TIME := 2.0
const KEY_ORDER := ["laugh", "angry", "sad", "think", "lie", "sit", "point", "dance_1", "dance_2", "dance_3"]
const DANCES := {"dance_1": 12.0, "dance_2": 12.8, "dance_3": 14.4}
const EXPRESSIONS := ["laugh", "angry", "sad", "think"]

class Pose:
	var left_arm := Vector3.ZERO
	var right_arm := Vector3.ZERO
	var left_leg := Vector3.ZERO
	var right_leg := Vector3.ZERO
	var shift := Vector2.ZERO
	var lift := 0.0
	var lean := 0.0
	var roll := 0.0
	var head_roll := 0.0
	var head_pitch := 0.0
	var head_yaw := 0.0
	var ear_flick := 0.0
	var paw_to_cheek := 0.0
	var clap := 0.0
	var clap_height := 0.0
	var turn := 0.0
	var stretch := 0.0
	var grounded_pose := false

static func from_key(event: InputEventKey) -> String:
	if event.alt_pressed or event.ctrl_pressed or event.meta_pressed:
		return ""
	var key := event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if event.shift_pressed:
		if key >= KEY_0 and key <= KEY_9:
			return ENCORES[posmod(key - KEY_1, 10)]
		if key >= KEY_KP_0 and key <= KEY_KP_9:
			return ENCORES[posmod(key - KEY_KP_1, 10)]
		return ""
	if BALLROOM_KEYS.has(key):
		return BALLROOM_KEYS[key]
	if key >= KEY_F1 and key <= KEY_F9:
		return SOCIAL[key-KEY_F1]
	if key == KEY_G:
		return Score.STREET
	if STAGE_KEYS.has(key):
		return STAGE_KEYS[key]
	if key >= KEY_0 and key <= KEY_9:
		return KEY_ORDER[posmod(key - KEY_1, 10)]
	# Godot assigns the keypad digits a separate, contiguous range.
	if key >= KEY_KP_0 and key <= KEY_KP_9:
		return KEY_ORDER[posmod(key - KEY_KP_1, 10)]
	return ""

static func weight(id: String, age: float) -> float:
	var in_ := smoothstep(0.0, 0.30, age)
	if is_short(id):
		return in_ * (1.0 - smoothstep(1.67, SHORT_TIME, age))
	return in_

static func is_known(id: String) -> bool:
	return id in KEY_ORDER or id in SOCIAL or id in ENCORES or Score.DURATIONS.has(id)

static func is_dance(id: String) -> bool:
	return DANCES.has(id) or Score.DURATIONS.has(id)

static func is_short(id: String) -> bool:
	return is_expression(id) or id == "point"

static func is_expression(id: String) -> bool:
	return id in EXPRESSIONS or id in SOCIAL or id in ENCORES

static func sample(id: String, age: float) -> Pose:
	var p := Pose.new()
	if DANCES.has(id):
		var bar := fposmod(age, DANCES[id]) * TAU / float(DANCES[id])
		match id:
			"dance_1": sway_and_hop(p, bar)
			"dance_2": step_and_clap(p, bar)
			"dance_3": shuffle_and_punch(p, bar)
		return p

	var t := minf(age, SHORT_TIME)
	if id in ENCORES:
		encore_pose(p,id,t)
		return p
	if id in SOCIAL:
		social_pose(p,id,t)
		return p
	match id:
		"laugh":
			var chuckle := sin(t * TAU * 3.0)
			p.right_arm = Vector3(-.88 + chuckle * .14, -.70, .30)
			p.left_arm = Vector3(-1.15 - chuckle * .33, .12, -.86)
			p.left_leg.x = .19 + .27 * maxf(0.0, chuckle)
			p.right_leg.x = -.19 - .22 * maxf(0.0, chuckle)
			p.lift = .15 * pow(maxf(0.0, chuckle), 1.7)
			p.lean = -.22 + chuckle * .13
			p.roll = .09 * sin(t * 5.8)
			p.head_pitch = -.21 + .13 * chuckle
			p.ear_flick = .19 * chuckle
			p.stretch = .055 * chuckle
		"angry":
			var stamp := pow(maxf(0.0, sin(t * TAU * 2.5)), 4.)
			p.left_arm = Vector3(-.82 - .54 * stamp, -.16, -.42)
			p.right_arm = Vector3(-.78 - .82 * (1.0 - stamp), -.58, .45)
			p.left_leg.x = -.57 * stamp
			p.right_leg.x = -.25 * (1.0 - stamp)
			p.lift = .10 * stamp
			p.lean = .20 + .08 * stamp
			p.roll = .065 * sin(t * 19.)
			p.head_pitch = .20
			p.ear_flick = -.26 + .08 * sin(t * 16.)
			p.stretch = -.045 + .105 * stamp
		"sad":
			var heave := sin(t * TAU * 1.6)
			p.left_arm = Vector3(-.30 + .11 * heave, .12, -.24)
			p.right_arm = Vector3(-.34 - .10 * heave, -.12, .20)
			p.left_leg = Vector3(-.32, 0., .11)
			p.right_leg = Vector3(.24, 0., -.10)
			p.shift.x = .035 * sin(t * 3.8)
			p.lift = -.11 + .027 * heave
			p.lean = .34 + .06 * heave
			p.head_pitch = .33 + .045 * heave
			p.head_roll = -.17
			p.ear_flick = -.32
			p.stretch = -.07 + .029 * heave
		"think":
			var ponder := sin(t * TAU * 1.2)
			p.left_arm = Vector3(-1.12, .40, .27)
			p.right_arm = Vector3(-1.97, -.40, .34)
			p.right_leg = Vector3(-.28, -.24, .09)
			p.shift.x = .05
			p.lean = -.075
			p.roll = -.10
			p.head_roll = .28 + .06 * ponder
			p.head_pitch = .10 + .05 * ponder
			p.paw_to_cheek = .95
			p.ear_flick = .10 * ponder
		"lie":
			var breath := sin(age * 2.5)
			p.grounded_pose = true
			p.lean = -PI * .5 + .026 * breath
			p.head_pitch = -.10
			p.left_arm = Vector3(-.13, .08, -.39)
			p.right_arm = Vector3(-.15, -.08, .39)
			p.left_leg = Vector3(-.12, .19, -.15)
			p.right_leg = Vector3(-.04, -.12, .13)
			p.ear_flick = .07 * breath
		"sit":
			var breath := sin(age * 2.9)
			p.grounded_pose = true
			p.lean = .09 + .02 * breath
			p.left_leg = Vector3(-1.42, .14, -.22)
			p.right_leg = Vector3(-1.42, -.14, .22)
			p.left_arm = Vector3(-.39, .15, -.28)
			p.right_arm = Vector3(-.43, -.14, .26)
			p.head_pitch = -.09
			p.head_roll = -.09 + .025 * breath
			p.ear_flick = .045 * breath
		"point":
			var cue := smoothstep(.20, .42, t) + .18 * exp(-pow((t - .47) * 13., 2))
			p.right_arm = Vector3(lerpf(-.30, -1.64, cue), -.16, .12)
			p.left_arm = Vector3(-.39, .13, -.36)
			p.right_leg = Vector3(-.32, -.11, .10)
			p.left_leg = Vector3(.27, .05, -.10)
			p.lean = .18 * cue
			p.roll = -.12 * cue
			p.shift.y = .095 * cue
			p.head_pitch = -.14 * cue
			p.head_roll = .10 * cue
			p.ear_flick = .2 * cue
	return p

# A short anticipation, a readable silhouette and a smaller follow-through.
# Paw directions are relative to the shoulder (+Z is towards the audience).
static func paw(direction: Vector3) -> Vector3:
	return Quaternion(Vector3.DOWN,direction.normalized()).get_euler()

static func accent(t: float, begin: float, peak: float, release: float) -> float:
	return smoothstep(begin,peak,t)*(1.-smoothstep(peak,release,t))

static func hop(t: float, begin: float, end: float) -> float:
	var f := clampf((t-begin)/(end-begin),0.,1.)
	return 4.*f*(1.-f)

static func social_pose(p: Pose,id: String,t: float) -> void:
	match id:
		"wave":
			var sweep := sin((t-.31)*TAU*2.25)*(1.-smoothstep(1.25,1.52,t))
			var encore := accent(t,1.42,1.55,1.81)
			p.right_arm = Vector3(-.35,.06,1.92+.36*sweep+.31*encore)
			p.left_arm = Vector3(-.28,0,-.38)
			p.roll = .13+.035*sweep
			p.head_roll = -.24
			p.right_leg.x = -.31
			p.ear_flick = .12*sweep
		"cheer":
			var air := hop(t,.29,.76)+.65*hop(t,.94,1.30)
			var dip := accent(t,.05,.22,.32)+accent(t,.74,.84,.97)+.55*accent(t,1.28,1.38,1.52)
			p.left_arm = paw(Vector3(-1.,.17+.29*air-.94*dip,.28))
			p.right_arm = paw(Vector3(.98,.21+.26*air-.82*dip,.32))
			p.left_leg = Vector3(-.47*air,0,-.49*air)
			p.right_leg = Vector3(.88*air,0,.26*air)
			p.lift = .36*air-.075*dip
			p.lean = .19*dip-.09*air
			p.head_pitch = -.21*air
			p.ear_flick = -.26*air+.15*dip
		"thanks":
			var bow := smoothstep(.25,.67,t)*(1.-smoothstep(1.00,1.46,t))
			p.left_arm = paw(Vector3(.54,-.22,.83))
			p.right_arm = paw(Vector3(-.54,-.22,.83))
			p.lean = .46*bow
			p.head_pitch = .11*bow-.08
			p.head_roll = -.10*smoothstep(1.15,1.55,t)
			p.ear_flick = .26*bow
			p.grounded_pose = true
		"love":
			var send := smoothstep(.57,.98,t)
			p.left_arm = paw(Vector3(.59,-.12,.80)).lerp(Vector3(-.58,.06,-.85),send)
			p.right_arm = paw(Vector3(-.59,-.12,.80)).lerp(Vector3(-1.23,.20,1.03),send)
			p.roll = -.10+.22*send
			p.lean = -.15+.33*send
			p.head_roll = -.26
			p.right_leg.x = .42*send
			p.ear_flick = .20*accent(t,.63,.91,1.34)
		"agree":
			var nod := accent(t,.23,.42,.69)+.80*accent(t,.71,.92,1.25)
			p.left_arm = Vector3(-.17,0,-.27)
			p.right_arm = paw(Vector3(-.37,.02,.92))
			p.head_pitch = -.16+.68*nod
			p.lean = .09*nod
			p.ear_flick = -.31*nod
		"refuse":
			var cross_arms := smoothstep(.22,.50,t)
			var shake := sin((t-.35)*TAU*1.78)*smoothstep(.24,.41,t)*(1.-smoothstep(1.26,1.46,t))
			p.left_arm = Vector3(-.45,0,-1.).lerp(paw(Vector3(.84,.06,.55)),cross_arms)
			p.right_arm = Vector3(-.53,0,1.).lerp(paw(Vector3(-.71,.22,.67)),cross_arms)
			p.head_yaw = .49*shake+.24*smoothstep(1.36,1.63,t)
			p.lean = -.15
			p.head_pitch = -.10
			p.left_leg.z = -.16
			p.right_leg.z = .16
		"snicker":
			var giggle := accent(t,.61,.70,.81)+accent(t,.84,.93,1.06)+.63*accent(t,1.09,1.16,1.31)
			var peek := smoothstep(1.17,1.53,t)
			p.right_arm = paw(Vector3(-.30,.28,.88)).lerp(paw(Vector3(.75,-.30,.60)),peek)
			p.left_arm = paw(Vector3(-.28,-.87,-.40))
			p.turn = -.43+.12*peek
			p.head_yaw = .28+.31*peek
			p.head_roll = -.19-.045*giggle
			p.head_pitch = .08-.20*peek
			p.lean = .19+.09*giggle
			p.roll = .12
			p.lift = .052*giggle
			p.ear_flick = -.12*giggle
		"sweat":
			var sag := smoothstep(.46,1.27,t)
			p.right_arm = paw(Vector3(.95,.18,.24)).lerp(Vector3(-.18,0,.27),sag)
			p.left_arm = Vector3(-.18,0,-.18)
			p.lean = .23*sag
			p.roll = -.14*sag
			p.head_roll = -.21*sag
			p.head_yaw = -.28
			p.lift = -.055*sag
			p.ear_flick = -.36*sag
		"shock":
			var air := hop(t,.25,.71)
			var flinch := accent(t,.08,.22,.34)
			var spread := smoothstep(.22,.32,t)*(1.-smoothstep(.76,.98,t))
			var tremble := sin(t*TAU*8.)*accent(t,.75,.87,1.29)
			p.left_arm = Vector3(-.24,0,-.15-1.65*spread)
			p.right_arm = Vector3(-.28,0,.15+1.65*spread)
			p.left_leg = Vector3(-.62*air,0,-.48*air)
			p.right_leg = Vector3(-.62*air,0,.48*air)
			p.lift = .44*air-.06*flinch
			p.lean = .18*flinch-.20*spread
			p.head_pitch = -.23*spread
			p.roll = .030*tremble
			p.ear_flick = -.34*air+.14*tremble

# Use overlapping eases for the different phrases. Every offset returns to
# the opening pose and the pirouette ends one full revolution from its start.
static func sway_and_hop(p: Pose, bar: float) -> void:
	var fraction := bar / TAU
	var swing := sin(bar * 8.)
	var step := cos(bar * 8.)
	var twirl := smoothstep(.41,.57,fraction)
	var spinning := smoothstep(.38,.45,fraction) * (1.-smoothstep(.55,.62,fraction))
	var bow := smoothstep(.79,.86,fraction) * (1.-smoothstep(.88,.98,fraction))
	var overhead := (.5 - .5 * cos(bar)) * (1.-bow)
	var hop := pow(maxf(0., sin(bar * 16.)), 2.) * (1.-bow)
	p.turn = twirl * TAU + (.33 * swing) * (1.-.78*spinning)
	p.shift = Vector2(.24 * step * (1.-.52*bow), .077 * sin(bar * 4.) * (1.-bow))
	p.lift = (.085 + .15 * overhead) * hop - .085 * bow
	p.left_arm = Vector3(-.35 - overhead * 1.27 - swing * .48, .22 * swing, -.66 - .89 * overhead)
	p.right_arm = Vector3(-.35 - overhead * 1.27 + swing * .48, .22 * swing, .66 + .89 * overhead)
	p.left_arm = p.left_arm.lerp(Vector3(-.55,.12,-1.13),bow)
	p.right_arm = p.right_arm.lerp(Vector3(-1.12,-.48,-.23),bow)
	p.left_leg = Vector3(-swing * .57, .12, -.24 - .19 * step) * (1.-.67*bow)
	p.right_leg = Vector3(swing * .57, -.12, .24 - .19 * step) * (1.-.67*bow)
	p.roll = -.22 * step * (1.-.77*bow)
	p.lean = -.10 * overhead + .52 * bow
	p.head_pitch = .30 * bow
	p.head_roll = .17 * step * (1.-bow)
	p.ear_flick = .18 * hop + .19*spinning
	p.stretch = .065 * hop - .071 * bow

static func step_and_clap(p: Pose, bar: float) -> void:
	var step := sin(bar * 8.)
	var phrase := sin(bar)
	var double_step := sin(bar * 16.) * pow(maxf(0., -phrase), 2.)
	var bounce := .5 - .5 * cos(bar * 16.)
	var clap := pow(maxf(0., cos(bar * 8.)), 7.)
	var high := .5 + .5 * sin(bar * 3.)
	var reach := lerpf(-.91, -1.86, high)
	p.turn = .51 * step * (.5 + .5 * cos(bar))
	p.shift = Vector2(.32 * step, .14 * sin(bar * 4.))
	p.lift = (.08 + .075 * high) * bounce - .047 * clap
	p.left_arm = Vector3(lerpf(-.55 + .42 * step, reach, clap), lerpf(.12, .67, clap), lerpf(-.95, .36, clap))
	p.right_arm = Vector3(lerpf(-.55 - .42 * step, reach, clap), lerpf(-.12, -.67, clap), lerpf(.95, -.36, clap))
	p.clap = clap
	p.clap_height = high
	p.left_leg = Vector3(-.93 * maxf(0., step) - .36*maxf(0., double_step),.19,-.30*maxf(0., -step))
	p.right_leg = Vector3(-.93 * maxf(0., -step) - .36*maxf(0., -double_step),-.19,.30*maxf(0., step))
	p.lean = .22 * clap - .11 * bounce
	p.roll = .19 * step
	p.head_pitch = .14 * clap
	p.head_roll = -.12 * step
	p.ear_flick = .24 * bounce
	p.stretch = .055 * bounce - .075 * clap

static func shuffle_and_punch(p: Pose, bar: float) -> void:
	var fraction := bar / TAU
	var shuffle := sin(bar * 12.)
	var transfer := cos(bar * 6.)
	var cross := sin(bar * 4.)
	var big_jump := smoothstep(.21,.27,fraction) * (1.0-smoothstep(.32,.40,fraction))
	big_jump += smoothstep(.67,.73,fraction) * (1.0-smoothstep(.78,.86,fraction))
	var accent := pow(maxf(0., sin(bar * 6.)), 4.)
	var jump := maxf(big_jump * .88, accent * .55)
	var windup := pow(maxf(0., -sin(bar * 6.)), 4.)
	p.turn = .66 * cross * (1.-big_jump)
	p.shift = Vector2(.27 * transfer, .14 * cross) * (1.-.50*big_jump)
	p.lift = .036 + .33*jump - .073*windup
	p.left_arm = Vector3(-.89 - 1.03 * cross, .39 + .42 * cross, -.53 + .40 * shuffle).lerp(Vector3(-1.05,.22,-2.12),big_jump)
	p.right_arm = Vector3(-.89 + 1.03 * cross, -.39 + .42 * cross, .53 + .40 * shuffle).lerp(Vector3(-1.05,-.22,2.12),big_jump)
	p.left_leg = Vector3(-.34 - .53 * shuffle, .35 * transfer, .26 * cross - .23).lerp(Vector3(-.45,.27,-.72),big_jump)
	p.right_leg = Vector3(-.34 + .53 * shuffle, .35 * transfer, .26 * cross + .23).lerp(Vector3(-.52,-.27,.72),big_jump)
	p.lean = .20 * windup - .21 * jump
	p.roll = .25 * transfer * (1.-.68*big_jump)
	p.head_pitch = -.24 * jump
	p.head_roll = -.20 * transfer * (1.-.65*big_jump)
	p.ear_flick = .21 * shuffle + .19 * jump
	p.stretch = .095*jump - .095*windup

static func encore_pose(p: Pose, id: String, t: float) -> void:
	var arrive := smoothstep(.16,.58,t)
	var settle := smoothstep(1.14,1.58,t)
	match id:
		"listen":
			p.right_arm = paw(Vector3(.84,.46,.39))
			p.left_arm.z = -.27
			p.head_roll = -.31*arrive
			p.head_yaw = -.42*arrive+.12*settle
			p.roll = .14*arrive
			p.ear_flick = .30*accent(t,.16,.53,1.62)
		"beckon":
			var curl := accent(t,.36,.57,.86)+accent(t,.88,1.09,1.42)
			p.right_arm = paw(Vector3(.40,-.02+.71*curl,.95-.60*curl))
			p.left_arm = paw(Vector3(-.49,-.81,.22))
			p.lean = .17-.25*curl
			p.head_pitch = .13*curl
			p.shift.y = .08*curl
		"hush":
			p.right_arm = paw(Vector3(-.18,.22,.96))
			p.paw_to_cheek = .79*arrive
			p.left_arm = paw(Vector3(-.75,-.48,.43))
			p.lean = .23*arrive
			p.head_yaw = .27-.57*settle
			p.head_roll = -.13
			p.ear_flick = -.20*arrive
		"lookout":
			p.right_arm = paw(Vector3(.36,.74,.57))
			p.left_arm = paw(Vector3(-.52,-.60,-.37))
			p.left_leg.x = .37
			p.turn = -.41+.86*smoothstep(.46,1.44,t)
			p.head_yaw = -.26+.53*smoothstep(.36,1.27,t)
			p.lean = .19
			p.lift = .07*arrive
			p.ear_flick = .21*arrive
		"savor":
			var sniff := accent(t,.24,.47,.67)+.77*accent(t,.70,.92,1.15)
			p.left_arm = paw(Vector3(.48,-.26,.85))
			p.right_arm = paw(Vector3(-.44,-.13,.89))
			p.lean = .29*sniff-.18*settle
			p.head_pitch = .19*sniff-.24*settle
			p.head_roll = .17*settle
			p.ear_flick = .16*sniff
		"proud":
			p.left_arm = paw(Vector3(-.81,-.43,.22))
			p.right_arm = paw(Vector3(-.65,-.08,.77))
			p.turn = -.36*arrive
			p.lean = -.25*arrive
			p.head_pitch = -.32*arrive+.12*settle
			p.roll = .14
			p.right_leg.x = -.37
			p.stretch = .047*arrive
		"shrug":
			var up := accent(t,.16,.57,1.69)
			p.left_arm = paw(Vector3(-.95,-.40+.85*up,.34))
			p.right_arm = paw(Vector3(.89,-.38+.70*up,.42))
			p.head_roll = -.31*up
			p.head_yaw = .23*up
			p.ear_flick = -.24*up
			p.lift = .066*up
		"yawn":
			var stretch_ := accent(t,.18,.88,1.67)
			p.left_arm = paw(Vector3(-.63,-.27+1.10*stretch_,-.26))
			p.right_arm = paw(Vector3(-.33,.12,.94))
			p.paw_to_cheek = .68*stretch_
			p.head_pitch = -.30*stretch_+.19*settle
			p.lean = -.20*stretch_
			p.ear_flick = -.33*stretch_
			p.right_leg.x = .45*stretch_
		"applaud":
			var strike := accent(t,.22,.43,.63)+accent(t,.64,.84,1.05)+accent(t,1.06,1.26,1.55)
			p.left_arm = paw(Vector3(-.92,-.16,.48))
			p.right_arm = paw(Vector3(.92,-.16,.48))
			p.clap = strike
			p.clap_height = .72
			p.lean = .19*strike
			p.head_pitch = .16*strike
			p.ear_flick = .23*strike
		"bashful":
			p.left_arm = paw(Vector3(.58,-.42,.68))
			p.right_arm = paw(Vector3(-.67,-.32,.68))
			p.turn = -.53*arrive
			p.head_yaw = -.18*arrive+.61*settle
			p.head_pitch = .26*arrive
			p.head_roll = -.25
			p.roll = .13
			p.right_leg = Vector3(.44*arrive,0,.16)
			p.ear_flick = -.22*arrive
