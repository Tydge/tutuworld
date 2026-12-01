extends RefCounted
## One small atomic file per local character. A normal exit clears it after the
## worker has drained. World saves and multiplayer credentials stay independent.
const Atomic = preload("res://scripts/services/atomic_file.gd")
var write_task:=-1
var path:String

static func filename(session:Node) -> String:
	if session.active_character_id=="" or session.is_online():return ""
	if session.test_mode and session.save_path==session.SAVE:return ""
	return session.save_path+".kart-"+str(session.active_character_id).sha256_text().left(20)+".json"

static func read_ticket(session:Node) -> Dictionary:
	var target:=filename(session)
	if target=="" or not FileAccess.file_exists(target):return {}
	var record=JSON.parse_string(FileAccess.get_file_as_string(target))
	if not record is Dictionary or record.get("driver")!=session.active_character_id:return {}
	var course: String=preload("res://scripts/kart/registration.gd").course_for_map(session.state().map_id)
	var state=record.get("snapshot")
	if not valid_state(state) or state.course!=course or not state.cars.has(record.driver):return {}
	var residents=record.get("residents",[])
	if not residents is Array or residents.size()<3 or not residents.all(valid_resident):
		residents=[]
		for car in state.cars.values():
			if car.bot and valid_resident(car):residents.append(car)
	return {"course":course,"layout":int(state.get("layout",0)),"snapshot":state,"residents":residents if residents.size()>=3 else [],"recovered":true}

static func valid_resident(row:Variant) -> bool:
	return row is Dictionary and row.get("name") is String and row.get("species") is String and row.get("npc") is String and row.get("equipment") is Dictionary

static func valid_state(state:Variant) -> bool:
	if not state is Dictionary or state.get("course") not in preload("res://scripts/kart/courses.gd").IDS:return false
	if not preload("res://scripts/kart/courses.gd").valid_layout(state.get("layout",0)):return false
	if state.get("phase") not in ["countdown","racing","results"] or not state.get("cars") is Dictionary or state.cars.size()!=4:return false
	for key in ["clock","countdown","cutoff"]:
		if not (state.get(key) is float or state.get(key) is int) or not is_finite(state[key]):return false
	for id in state.cars:
		if not id is String:return false
		var car=state.cars[id]
		if not car is Dictionary or not car.get("p") is Array or car.p.size()!=2:return false
		for key in ["heading","course","speed","s","progress","lap","lap_start","best","last_lap","finished","turn","drift_time","mini_window","boost","charge","tanks","prev","reset_cd","impact","steer","slot"]:
			if not (car.get(key) is float or car.get(key) is int) or not is_finite(car[key]):return false
		for key in ["pinned_time","air","vertical_speed","landing","hit_seq","hit_pitch","hit_roll","hit_cd","skill"]:
			if car.has(key) and (not (car[key] is float or car[key] is int) or not is_finite(car[key])):return false
		if car.has("equipment") and not car.equipment is Dictionary:return false
		for value in car.p:
			if not (value is float or value is int) or not is_finite(value):return false
		for key in ["bot","out","drifting","drift_armed","wrong"]:
			if not car.get(key) is bool:return false
		if not car.get("species") is String or not car.get("name") is String or not car.get("boost_kind") is String:return false
	return true

func save(race:Node,immediate:bool=false) -> void:
	if path.is_empty():return
	if write_task>=0:
		if not immediate and not WorkerThreadPool.is_task_completed(write_task):return
		WorkerThreadPool.wait_for_task_completion(write_task)
		write_task=-1
	var record:={"driver":race.self_id,"snapshot":race.model.pack_state(),"residents":race.resident_pool}
	if immediate:write(path,record)
	else:write_task=WorkerThreadPool.add_task(write.bind(path,record))

static func write(target:String,record:Dictionary) -> void:
	if not Atomic.write(target,JSON.stringify(record,"",false,true),false):
		push_warning("未能保存本场赛车进度。")

func clear() -> void:
	if write_task>=0:
		WorkerThreadPool.wait_for_task_completion(write_task)
		write_task=-1
	if path!="" and FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	path=""

