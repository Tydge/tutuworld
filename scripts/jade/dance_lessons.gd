extends RefCounted
## Stable lesson IDs are shared by the dance score, saved repertoire and NPC.
const SLEEVE := "jade_sleeves"
const DRUM := "jade_waist_drum"
const PIPA := "jade_pipa"
const YANGGE := "jade_yangge"
const PARASOL := "jade_parasol"
const LION := "jade_lion"
const PREVIOUS := {"jade_peacock": PARASOL, "jade_fish_lantern": LION}
const COURSES := {
	SLEEVE: ["流云水袖", 68, "拂袖贴水，转腰抛出双弧，再把长袖拢回怀中。"],
	DRUM: ["安塞腰鼓", 88, "左右槌轮击，蹬地腾跃，落脚后以一串密鼓收势。"],
	PIPA: ["敦煌反弹琵琶", 96, "抱琴引步，拧身背琴，屈膝勾足亮出壁画中的剪影。"],
	YANGGE: ["东北双花秧歌", 58, "踩着十字步扭身逗花，两方彩巾一高一低翻腕对转。"],
	PARASOL: ["烟雨纸伞", 78, "伞沿拂过肩头，侧步探雨，独脚旋身后回眸收伞。"],
	LION: ["岭南醒狮", 76, "闻鼓醒狮，低伏试青，纵身一跃，抖鬃吐青。"],
}
const TEACHER := "JadeDanceTeacher"
const POSITION_IN_THEATRE := Vector3(-2.55, .12, 1.75)
const REACH := 2.65
const LOCKED := "先去玉京城枕河戏楼，跟绫音学会这支舞。"
const COME_CLOSER := "请到枕河戏楼里，站到舞师绫音面前。"

static func valid_repertoire(raw: Variant) -> Array:
	var learned := []
	if raw is Array:
		var owned := {}
		for entry in raw:
			if entry is String: owned[PREVIOUS.get(entry,entry)] = true
		for id in COURSES:
			if owned.has(id): learned.append(id)
	return learned

static func may_perform(state: Dictionary, id: String) -> bool:
	return not COURSES.has(id) or id in valid_repertoire(state.get("learned_dances", []))

static func at_teacher(city, actor: CharacterBody3D) -> bool:
	if city.map_id != "jade" or not city.targets.has(TEACHER): return false
	var hall := city.scenery.get_node("Hall_stage") as Node3D
	return hall.contains_position(actor.global_position) and preload("res://scripts/city/conversation_access.gd").can_talk(city, actor, city.targets[TEACHER])

static func learn(authority, id: Variant) -> Dictionary:
	if not id is String or not COURSES.has(id): return authority.fail("请选择舞谱里的一支舞。")
	var state: Dictionary = authority.state
	var layout := preload("res://scripts/jade/layout.gd")
	var post := layout.point(24, 28) + POSITION_IN_THEATRE
	var at: Array = state.player_position
	if state.map_id != "jade" or Vector3(at[0], at[1], at[2]).distance_to(post) > REACH + .15:
		return authority.fail(COME_CLOSER)
	if not authority.job.is_empty() or state.get("rest_mode","") != "" or not state.get("net_pose",{}).is_empty():
		return authority.fail("请先结束当前互动。")
	var known := valid_repertoire(state.get("learned_dances", []))
	if id in known: return authority.fail("你已经学过这支舞了。")
	var fee: int = COURSES[id][1]
	if state.coins < fee: return authority.fail("贝壳币还不够。")
	state.coins -= fee
	known.append(id)
	state.learned_dances = known
	return {"ok":true, "message":"舞步学会了！按 Y 打开舞谱。"}

