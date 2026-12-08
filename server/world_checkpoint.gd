extends RefCounted
## Prepare periodic snapshots off the game thread. Transactions still use a
## synchronous durable commit and supersede any snapshot already being prepared.
const AtomicFile = preload("res://scripts/services/atomic_file.gd")

var generation := 0
var worker: Thread

func write(path:String, data:Dictionary) -> bool:
	if not AtomicFile.write(path,JSON.stringify(data,"",false,true),valid_primary(path)):return false
	generation+=1
	return true

func begin(path:String,data:Dictionary) -> void:
	if worker!=null:return
	worker=Thread.new()
	if worker.start(prepare.bind(path,data.duplicate(true),generation),Thread.PRIORITY_LOW)!=OK:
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
		if ready:generation+=1
		else:push_warning("Could not commit the periodic world checkpoint.")
	for temp in [pending,pending+".bak",pending+".bak.tmp"]:
		if FileAccess.file_exists(temp):DirAccess.remove_absolute(temp)

static func valid_primary(path:String) -> bool:
	if not FileAccess.file_exists(path):return false
	var data:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	return data is Dictionary and data.get("schema",0)==1 and data.get("world") is Dictionary

static func prepare(path:String, data:Dictionary, revision:int) -> Dictionary:
	var pending:=path+".checkpoint"
	var ok:=AtomicFile.stage(pending,JSON.stringify(data,"",false,true).to_utf8_buffer())
	var backup:=ok and valid_primary(path)
	if backup:ok=AtomicFile.copy_verified(path,pending+".bak")
	return {"generation":revision,"ok":ok,"backup":backup}
