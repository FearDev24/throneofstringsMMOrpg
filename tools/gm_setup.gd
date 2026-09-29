extends SceneTree
## GM security setup, run ON THE SERVER MACHINE by the owner (docs/SECURITY.md).
## It writes <data_dir>/security/gm.json, which the running server re-reads on every GM request.
##
##   godot --headless --path . --script res://tools/gm_setup.gd -- --account=admin --init
##       Makes the account a GM: a new phone secret (for the authenticator app) and 12 new
##       recovery words, shown ONCE. Keeps authorized computers (--reset-devices drops them).
##   ... -- --account=admin --list            authorized computers
##   ... -- --account=admin --revoke=<id>     remove one computer
##   ... -- --account=admin --revoke-all      remove every computer
##   ... -- --account=admin --remove          the account is no longer a GM
##   add --data-dir=<path> for a server that runs with another data folder.

func _init() -> void:
	var o := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		o[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var cfg := Configs.make(Configs.ServerConfig, DefUtil.load_json(GameData.DATA_DIR + "server_config.json")) as Configs.ServerConfig
	var data_dir := ProjectSettings.globalize_path(str(o.get("data-dir", cfg.data_dir)))
	var acc := str(o.get("account", "")).to_lower()
	if acc == "":
		print("Usage: --account=<name> --init | --list | --revoke=<id> | --revoke-all | --remove  [--data-dir=<path>]")
		quit(1)
		return
	var backend := PersistenceService.JsonFileBackend.new(data_dir)
	DirAccess.make_dir_recursive_absolute(data_dir + "/security")
	var d = backend.load_doc("security", "gm")
	var doc: Dictionary = d if d is Dictionary else {"accounts": {}}
	if not doc.get("accounts") is Dictionary:
		doc["accounts"] = {}
	var e: Dictionary = doc["accounts"].get(acc, {"devices": []})
	print("")
	print("=== Throne of Strings - GM security (%s) ===" % data_dir)
	if o.has("init"):
		if not backend.exists("accounts", acc):
			print("WARNING: account '%s' does not exist on this server yet." % acc)
		var secret := Totp.new_secret()
		var words := RecoveryWords.generate()
		e["totp"] = secret
		e["recovery"] = PasswordHasher.hash_password(words, 20000)
		if o.has("reset-devices"):
			e["devices"] = []
		doc["accounts"][acc] = e
		backend.save_doc("security", "gm", doc)
		print("")
		print("Account '%s' is a GM. Powers need: an authorized computer + the phone code." % acc)
		print("")
		print("1) PHONE: in Google Authenticator / Authy / Microsoft Authenticator choose")
		print("   'Enter a setup key' (Inserir chave de configuracao) and type:")
		print("")
		print("      Account: Throne of Strings - %s" % acc)
		print("      Key:     %s" % _group(secret))
		print("      Type:    time based (baseado no tempo)")
		print("")
		print("   (or open this link on the phone: %s )" % Totp.otpauth_uri(secret, acc))
		print("")
		print("2) RECOVERY WORDS - write them on paper, keep them offline. Shown only now:")
		print("")
		var ws := words.split(" ")
		for i in ws.size():
			print("      %2d. %s" % [i + 1, ws[i]])
		print("")
		print("   They authorize a new computer if you lose the phone. Nobody else may see them.")
		print("")
		print("3) In the game: log in, press GM, authorize this computer, then unlock.")
		print("   Current phone code check: the app should now show a code; the server accepts it.")
	elif o.has("list"):
		for dv in e.get("devices", []):
			print("  %s  %-24s added %s  last used %s" % [dv.get("id", ""), dv.get("name", ""),
				Time.get_datetime_string_from_unix_time(int(dv.get("added_at", 0))),
				Time.get_datetime_string_from_unix_time(int(dv.get("last_used", 0))) if int(dv.get("last_used", 0)) > 0 else "never"])
		if e.get("devices", []).is_empty():
			print("  (no authorized computers)")
	elif o.has("revoke"):
		var keep: Array = []
		for dv in e.get("devices", []):
			if str(dv.get("id", "")) != str(o["revoke"]):
				keep.append(dv)
		print("Removed %d computer(s)." % (e.get("devices", []).size() - keep.size()))
		e["devices"] = keep
		doc["accounts"][acc] = e
		backend.save_doc("security", "gm", doc)
	elif o.has("revoke-all"):
		e["devices"] = []
		doc["accounts"][acc] = e
		backend.save_doc("security", "gm", doc)
		print("Every computer removed. Authorize again from the game.")
	elif o.has("remove"):
		doc["accounts"].erase(acc)
		backend.save_doc("security", "gm", doc)
		print("'%s' is no longer a GM." % acc)
	print("")
	quit(0)

static func _group(s: String) -> String:
	var out: PackedStringArray = []
	for i in range(0, s.length(), 4):
		out.append(s.substr(i, 4))
	return " ".join(out)
