extends Node
## Entry point. `-- --server` starts the headless authoritative server; otherwise the
## client starts. Server code is loaded dynamically so client exports can exclude it.

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--server") or DisplayServer.get_name() == "headless" and not args.has("--client"):
		var host_script = load("res://server/scripts/server_main.gd")
		var host: Node = host_script.new()
		host.name = "ServerHost"
		add_child(host)
	else:
		var client_script = load("res://client/scripts/game_client.gd")
		var client: Node = client_script.new()
		client.name = "GameClient"
		add_child(client)
