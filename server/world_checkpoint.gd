extends RefCounted
## Prepare periodic snapshots off the game thread. Transactions still use a
## synchronous durable commit and supersede any snapshot already being prepared.
const AtomicFile = preload("res://scripts/services/atomic_file.gd")

var generation := 0
var worker: Thread
var committed_bytes: PackedByteArray

# Loading and backup rotation must agree on which files are recoverable.
# Very early maps can omit the character table and newer island-specific keys.
static func valid_save(data: Variant) -> bool:
	if not data is Dictionary or data.get("schema") != 1 or not data.get("world") is Dictionary:return false
	if not positive_number(data.get("epoch")) or not nonnegative_number(data.world.get("time")):return false
	for key in ["characters","care_history","doors","clock_alignment"]:
		if data.has(key) and not data[key] is Dictionary:return false
	if data.has("clock_alignment") and not data.has("characters"):return false
	for key in ["plots","resources","spa_sites","land_parcels","build_layout","icefield_build_layout","jade_build_layout","aegean_build_layout","winter_outfits"]:
		if data.world.has(key) and not data.world[key] is Dictionary:return false
	for row in data.get("characters",{}).values():
		if not row is Dictionary or not row.get("player_position") is Array or row.player_position.size()!=3:return false
		for coordinate in row.player_position:
			if not (coordinate is int or coordinate is float) or not is_finite(coordinate) or absf(coordinate)>1e6:return false
		for field in ["equipment","inventory","seen"]:
			if row.has(field) and not row[field] is Dictionary:return false
		for receipt in row.get("seen",{}).values():
			if not receipt is Dictionary:return false
	return true

static func nonnegative_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and value>=0

static func positive_number(value: Variant) -> bool:
	return nonnegative_number(value) and value>0


func is_idle() -> bool:
	return worker==null

func write(path:String, data:Dictionary) -> bool:
	var contents:=JSON.stringify(data,"",false,true).to_utf8_buffer()
	if not AtomicFile.stage(path+".tmp",contents):return false
	var previous:=read_valid_primary(path,committed_bytes)
	if not previous.is_empty():
		if not AtomicFile.stage(path+".bak.tmp",previous):return false
		if DirAccess.rename_absolute(path+".bak.tmp",path+".bak")!=OK:return false
	if DirAccess.rename_absolute(path+".tmp",path)!=OK:return false
	committed_bytes=contents
	generation+=1
	return true

func begin(path:String,data:Dictionary) -> void:
	if worker!=null:return
	worker=Thread.new()
	if worker.start(prepare.bind(path,data.duplicate(true),generation,committed_bytes),Thread.PRIORITY_LOW)!=OK:
		worker=null
		push_warning("Could not start the periodic world checkpoint.")

func finish(path:String, wait:=false) -> void:
	if worker==null or (not wait and worker.is_alive()):return
	var result:Dictionary=worker.wait_to_finish()
	worker=null
	var pending:=path+".checkpoint"
	if result.generation==generation:
		var ready:bool=result.ok
		if ready and result.backup:
			ready=DirAccess.rename_absolute(pending+".bak",path+".bak")==OK
		if ready:ready=DirAccess.rename_absolute(pending,path)==OK
		if ready:
			committed_bytes=result.contents
			generation+=1
		else:push_warning("Could not commit the periodic world checkpoint.")
	for temp in [pending,pending+".bak",pending+".bak.tmp"]:
		if FileAccess.file_exists(temp):DirAccess.remove_absolute(temp)

static func read_valid_primary(path:String,known:PackedByteArray) -> PackedByteArray:
	if not FileAccess.file_exists(path):return PackedByteArray()
	var bytes:=FileAccess.get_file_as_bytes(path)
	# A save produced by this writer can be reused only if the file still matches
	# it byte for byte. Imported or restored primaries still go through validation.
	if bytes.is_empty() or bytes==known:return bytes
	var data:Variant=JSON.parse_string(bytes.get_string_from_utf8())
	return bytes if valid_save(data) else PackedByteArray()

static func prepare(path:String, data:Dictionary, revision:int, known:PackedByteArray) -> Dictionary:
	var pending:=path+".checkpoint"
	var contents:=JSON.stringify(data,"",false,true).to_utf8_buffer()
	if not AtomicFile.stage(pending,contents):
		return {"generation":revision,"ok":false}
	var previous:=read_valid_primary(path,known)
	var backup:=not previous.is_empty()
	var ok:=not backup or AtomicFile.stage(pending+".bak",previous)
	return {"generation":revision,"ok":ok,"backup":backup,"contents":contents}
