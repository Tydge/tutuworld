extends SceneTree
const Session = preload("res://scripts/services/session.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label_text: String) -> void:
	print("PASS " if ok else "FAIL ",label_text)
	if not ok:failures+=1

func run() -> void:
	var folder := preload("res://tests/test_support.gd").output_dir()
	var path := folder.path_join("preferences.json")
	var world := folder.path_join("old-world.json")
	var session := Session.new()
	session.name="Session"
	root.add_child(session)
	var environment := AudioServer.get_bus_index("Environment")
	var music := AudioServer.get_bus_index("Music")
	check(not AudioServer.is_bus_mute(environment) and not AudioServer.is_bus_mute(music),"Fresh installation starts with both buses audible")
	session.settings.merge({"sound":false,"music_enabled":false,"volume":0.,"music_volume":0.},true)
	session.save_path=world
	session.test_mode=false
	check(session.save_game(),"Create a muted legacy world in the test folder")
	session.test_mode=true
	for row in [
		[null,true,.55,true,.50,"No device preferences"],
		[{"language":"en"},true,.55,true,.50,"Partial device preferences"],
		[{"sound":null,"volume":"bad","music_enabled":0,"music_volume":-1},true,.55,true,.50,"Invalid audio fields"],
		[{"sound":false,"music_volume":.32},false,.55,true,.32,"Explicit effects mute and custom music volume"],
		[{"music_enabled":false,"volume":.52},true,.52,false,.50,"Explicit music mute and custom effects volume"],
		[{"volume":0,"music_volume":0},true,0.,true,0.,"Explicit zero levels"]
	]:
		if row[0]!=null:
			var file:=FileAccess.open(path,FileAccess.WRITE)
			file.store_string(JSON.stringify(row[0]))
			file.close()
		session.load_save()
		session.load_preferences(path)
		session.apply_audio_settings()
		var s:=session.settings
		check(s.sound==row[1] and is_equal_approx(s.volume,row[2]) and s.music_enabled==row[3] and is_equal_approx(s.music_volume,row[4]),row[5])
		check(AudioServer.is_bus_mute(environment)==(not row[1] or row[2]==0.) and AudioServer.is_bus_mute(music)==(not row[3] or row[4]==0.),"Mixer matches preferences")
	quit(int(failures>0))
