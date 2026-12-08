extends SceneTree
const Checkpoint = preload("res://server/world_checkpoint.gd")
const Evidence = preload("res://tests/test_support.gd")

func _initialize() -> void:
	run.call_deferred()

func read_wallet(path:String) -> int:
	var record:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path))
	return int(record.world.coins)

func run() -> void:
	var path:=Evidence.output_dir().path_join("world.json")
	var checkpoint:=Checkpoint.new()
	var first:={"schema":1,"world":{"coins":500}}
	var pending:={"schema":1,"world":{"coins":455}}
	var purchase:={"schema":1,"world":{"coins":400}}
	var initialized:=checkpoint.write(path,first)
	checkpoint.begin(path,pending)
	var committed:=checkpoint.write(path,purchase)
	checkpoint.finish(path,true)
	var newer_preserved:=read_wallet(path)==400 and read_wallet(path+".bak")==500
	checkpoint.begin(path,pending)
	pending.world.coins=0
	checkpoint.finish(path,true)
	var measured_snapshot:=read_wallet(path)==455 and read_wallet(path+".bak")==400
	var ok:=initialized and committed and newer_preserved and measured_snapshot
	print("WORLD_CHECKPOINT_RESULT ","PASS" if ok else "FAIL",
		" durable_transaction_preserved=",newer_preserved," detached_periodic_snapshot=",measured_snapshot)
	quit(0 if ok else 1)
