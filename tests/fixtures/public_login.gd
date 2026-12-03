extends RefCounted
## Repeat the ordinary login button only when the transport could not connect.
## Each failed attempt stays in the public acceptance log.
static func sign_in(player:Node, credentials:Dictionary, endpoint:String) -> Dictionary:
	var args:={"username":credentials.username,"password":credentials.password}
	var result:Dictionary={}
	for attempt in range(1,4):
		result=await player.login_online("login",args,endpoint)
		if result.get("ok",false) or player.remote.connected or not player.remote.required_version.is_empty():
			return result
		print("PUBLIC_LOGIN_CONNECTION_FAILED attempt=",attempt," message=",result.get("message",""))
		if attempt<3:await player.get_tree().create_timer(1.).timeout
	return result
