extends SceneTree
## Start with the shipped resources only, then mount test scripts in their own namespace.
func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	var fixture_path:=""
	var test_path:=""
	var companion:=""
	for arg:String in args:
		if arg.begins_with("--qa-fixtures="):fixture_path=arg.trim_prefix("--qa-fixtures=")
		if arg.begins_with("--qa-server-pack="):companion=arg.trim_prefix("--qa-server-pack=")
		if arg.begins_with("--qa-script="):test_path=arg.trim_prefix("--qa-script=")
	if not args.has("--test") or not test_path.begins_with("res://tests/") or FileAccess.file_exists(test_path):
		push_error("Expected a release pack without the QA script")
		quit(2);return
	var shipped:={}
	for resource:String in ["res://scripts/services/session.gd","res://scenes/title.tscn","res://scripts/spa/world.gd","res://scenes/aegean.tscn"]:
		shipped[resource]=ResourceLoader.exists(resource)
	print("PACK_GAME_RESOURCES_BEFORE_TEST_MOUNT ",JSON.stringify(shipped)," version=",ProjectSettings.get_setting("application/config/version"))
	if companion!="":
		var authority:="res://server/world_server.gd"
		var absent:=not ResourceLoader.exists(authority)
		if not absent or not ProjectSettings.load_resource_pack(companion,false) or not ResourceLoader.exists(authority) or not ResourceLoader.exists("res://server/spa_service.gd"):
			push_error("Expected separate client and dedicated server packages from the same release")
			quit(2);return
		print("PACK_SERVER_RESOURCES_BEFORE_TEST_MOUNT authority_was_absent=true server=true spa=true replaces_client_resources=false")
	var missing_spa:bool=test_path.begins_with("res://tests/spa_") and not shipped["res://scripts/spa/world.gd"]
	var missing_aegean:bool=test_path.begins_with("res://tests/aegean_") and not shipped["res://scenes/aegean.tscn"]
	if missing_spa or missing_aegean or not shipped["res://scripts/services/session.gd"] or not shipped["res://scenes/title.tscn"] or not ProjectSettings.load_resource_pack(fixture_path,false):
		push_error("Failed to mount isolated test fixtures over the release")
		quit(2);return
	var script:=ResourceLoader.load(test_path) as Script
	if script==null:
		push_error("Test script failed to load: "+test_path)
		quit(2);return
	set_script.call_deferred(script)
	call_deferred("_initialize")
