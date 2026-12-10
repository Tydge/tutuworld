extends SceneTree
const Checkpoint = preload("res://server/world_checkpoint.gd")
const Evidence = preload("res://tests/test_support.gd")

func _initialize() -> void:
	run.call_deferred()

func read_wallet(path:String) -> int:
	var record:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path))
	return int(record.world.coins)

func replace_primary(path:String, data:Dictionary) -> void:
	var file:=FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()

func run() -> void:
	var path:=Evidence.output_dir().path_join("world.json")
	var checkpoint:=Checkpoint.new()
	var first:={"schema":1,"epoch":123.,"world":{"time":1.,"coins":500}}
	var pending:={"schema":1,"epoch":123.,"world":{"time":1.,"coins":455}}
	var purchase:={"schema":1,"epoch":123.,"world":{"time":1.,"coins":400}}
	var initialized:=checkpoint.write(path,first)
	checkpoint.begin(path,pending)
	var committed:=checkpoint.write(path,purchase)
	checkpoint.finish(path,true)
	var newer_preserved:=read_wallet(path)==400 and read_wallet(path+".bak")==500
	checkpoint.begin(path,pending)
	pending.world.coins=0
	checkpoint.finish(path,true)
	var measured_snapshot:=read_wallet(path)==455 and read_wallet(path+".bak")==400
	# A recovery tool may replace the file behind the running writer. Validate
	# those bytes before deciding whether they are safe to copy to the backup.
	replace_primary(path,{"unrecognized":true})
	var repaired:=checkpoint.write(path,purchase) and read_wallet(path)==400 and read_wallet(path+".bak")==400
	replace_primary(path,first)
	checkpoint.begin(path,purchase)
	checkpoint.finish(path,true)
	var restored_backup:=read_wallet(path)==400 and read_wallet(path+".bak")==500
	var host=preload("res://server/world_server.gd").new()
	host.save_path=path
	var malformed := {"schema":1,"world":{"time":1.},"characters":[]}
	replace_primary(path,malformed)
	var recovered:bool=host.load_world() and host.state().coins==500
	var repaired_world:bool=host.save_world() and read_wallet(path+".bak")==500
	replace_primary(path,malformed)
	replace_primary(path+".bak",{"schema":1,"epoch":42,"world":{"time":1.},"characters":{"x":{"player_position":[1,2]}}})
	var originals:=[FileAccess.get_file_as_bytes(path),FileAccess.get_file_as_bytes(path+".bak")]
	var protected:bool=not host.load_world() and originals==[FileAccess.get_file_as_bytes(path),FileAccess.get_file_as_bytes(path+".bak")]
	host.save_path=path+".new"
	var fresh:bool=host.load_world()
	host.free()
	var ok:=fresh and recovered and repaired_world and protected and initialized and committed and newer_preserved and measured_snapshot and repaired and restored_backup
	print("WORLD_CHECKPOINT_RESULT ","PASS" if ok else "FAIL",
		" fallback=",recovered," backup_preserved=",repaired_world," corrupt_pair_safe=",protected," fresh=",fresh," durable_transaction_preserved=",newer_preserved," detached_periodic_snapshot=",measured_snapshot,
		" invalid_primary_preserves_backup=",repaired," valid_restored_primary_is_backed_up=",restored_backup)
	quit(0 if ok else 1)
