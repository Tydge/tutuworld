extends Node
## Local driver feedback uses the same muted/volume-controlled bus as the engine.
var skid:=AudioStreamPlayer.new()
var boost:=AudioStreamPlayer.new()
var crowd:=AudioStreamPlayer.new()
var skid_gain:=0.
var next_boost_ms:=0

func _init() -> void:
	for player in [skid,boost,crowd]:
		player.bus="Environment"
		add_child(player)
	var loop:AudioStreamOggVorbis=preload("res://assets/audio/kart/skid.ogg").duplicate()
	loop.loop=true
	skid.stream=loop
	boost.stream=preload("res://assets/audio/kart/nitro.ogg")
	crowd.stream=preload("res://assets/audio/kart/crowd.mp3")
	crowd.volume_db=-13.

func driving(c:Dictionary,dt:float,active:bool) -> void:
	var target:=0.
	if active and c.drifting and c.speed>4. and float(c.get("air",0.))<.025:
		target=clampf(float(c.speed)/25.,.28,1.)
	skid_gain=move_toward(skid_gain,target,dt*(5. if target>skid_gain else 7.))
	if skid_gain>.01:
		skid.volume_db=linear_to_db(skid_gain)-18.
		skid.pitch_scale=lerpf(.82,1.13,clampf(float(c.speed)/27.,0.,1.))
		if not skid.playing:skid.play()
	elif skid.playing:skid.stop()

func surge(kind:String) -> void:
	var now:=Time.get_ticks_msec()
	if now<next_boost_ms:return
	next_boost_ms=now+390
	boost.pitch_scale=1.24 if kind=="mini" else .98
	boost.volume_db=-19. if kind=="mini" else -13.
	boost.play()

func awards(sound:bool) -> void:
	reset()
	if sound:crowd.play()

func reset() -> void:
	for player in [skid,boost,crowd]:player.stop()
	skid_gain=0.
	next_boost_ms=0

