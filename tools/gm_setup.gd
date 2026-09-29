extends SceneTree
## GM security setup, run ON THE SERVER MACHINE by the owner (docs/SECURITY.md).
## It writes <data_dir>/security/gm.json, which the running server re-reads on every GM request.
##
## There is ONE owner. Their phone secret and 12 recovery words are made ONCE, by --init, and
## never again: --init refuses while an owner exists. Every later change asks for the owner's
## current phone code (or the 12 words), typed in this window:
##   --init [--account=admin]      create the owner (only when there is none)
##   --rotate                      new phone secret + new 12 words (the old ones stop working)
##   --grant=<account>             make another account a GM (it unlocks with the OWNER's code)
##   --revoke-gm=<account>         take GM away from an account
##   --list                        owner, GM accounts and their authorized computers
##   --revoke=<device id>          remove one authorized computer
##   --revoke-all [--account=x]    remove every computer of an account (default: the owner)
##   --data-dir=<path>             for a server with another data folder

var backend: PersistenceService.JsonFileBackend
var doc := {}

func _init() -> void:
	var o := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		o[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var cfg := Configs.make(Configs.ServerConfig, DefUtil.load_json(GameData.DATA_DIR + "server_config.json")) as Configs.ServerConfig
	var data_dir := ProjectSettings.globalize_path(str(o.get("data-dir", cfg.data_dir)))
	backend = PersistenceService.JsonFileBackend.new(data_dir)
	DirAccess.make_dir_recursive_absolute(data_dir + "/security")
	var d = backend.load_doc("security", "gm")
	doc = d if d is Dictionary else {"accounts": {}}
	if not doc.get("accounts") is Dictionary:
		doc["accounts"] = {}
	if str(doc.get("owner", "")) == "":            # older file: the account with a secret is the owner
		for acc in doc["accounts"]:
			if str(doc["accounts"][acc].get("totp", "")) != "":
				doc["owner"] = acc
	var owner := str(doc.get("owner", ""))
	print("")
	print("=== Throne of Strings - GM security (%s) ===" % data_dir)
	print("")
	if o.has("init"):
		if owner != "":
			print("The owner already exists ('%s'). The phone key and the 12 words are made only once." % owner)
			print("To replace them use --rotate (asks for your current phone code or your 12 words).")
		else:
			var acc := str(o.get("account", "admin")).to_lower()
			if not backend.exists("accounts", acc):
				print("WARNING: account '%s' does not exist on this server yet." % acc)
			doc["owner"] = acc
			var e: Dictionary = doc["accounts"].get(acc, {"devices": []})
			doc["accounts"][acc] = e
			_new_secrets(acc, e)
	elif o.has("rotate"):
		if owner == "":
			print("There is no owner yet. Use --init.")
		elif _confirm(owner):
			_new_secrets(owner, doc["accounts"][owner])
	elif o.has("grant"):
		var g := str(o["grant"]).to_lower()
		if owner == "":
			print("There is no owner yet. Use --init.")
		elif doc["accounts"].has(g):
			print("'%s' is already a GM." % g)
		elif not backend.exists("accounts", g):
			print("Account '%s' does not exist." % g)
		elif _confirm(owner):
			doc["accounts"][g] = {"devices": [], "granted_at": int(Time.get_unix_time_from_system())}
			_save()
			print("'%s' is a GM. To use the powers, it authorizes its computer and unlocks" % g)
			print("with YOUR phone code each time (you approve every session).")
	elif o.has("revoke-gm"):
		var r := str(o["revoke-gm"]).to_lower()
		if r == owner:
			print("The owner cannot be removed here.")
		elif not doc["accounts"].has(r):
			print("'%s' is not a GM." % r)
		elif _confirm(owner):
			doc["accounts"].erase(r)
			_save()
			print("'%s' is no longer a GM." % r)
	elif o.has("list"):
		print("Owner: %s" % (owner if owner != "" else "(none - use --init)"))
		for acc in doc["accounts"]:
			print("GM %s%s" % [acc, "  (owner)" if acc == owner else ""])
			var devs: Array = doc["accounts"][acc].get("devices", [])
			for dv in devs:
				print("    %s  %-24s added %s  last used %s" % [dv.get("id", ""), dv.get("name", ""),
					Time.get_datetime_string_from_unix_time(int(dv.get("added_at", 0))),
					Time.get_datetime_string_from_unix_time(int(dv.get("last_used", 0))) if int(dv.get("last_used", 0)) > 0 else "never"])
			if devs.is_empty():
				print("    (no authorized computers)")
	elif o.has("revoke"):
		var n := 0
		for acc in doc["accounts"]:
			var keep: Array = []
			for dv in doc["accounts"][acc].get("devices", []):
				if str(dv.get("id", "")) != str(o["revoke"]):
					keep.append(dv)
				else:
					n += 1
			doc["accounts"][acc]["devices"] = keep
		_save()
		print("Removed %d computer(s)." % n)
	elif o.has("revoke-all"):
		var acc2 := str(o.get("account", owner)).to_lower()
		if doc["accounts"].has(acc2):
			doc["accounts"][acc2]["devices"] = []
			_save()
			print("Every computer of '%s' removed. Authorize again from the game." % acc2)
	else:
		print("Options: --init | --rotate | --grant=<account> | --revoke-gm=<account> | --list | --revoke=<id> | --revoke-all")
	print("")
	quit(0)

func _save() -> void:
	backend.save_doc("security", "gm", doc)

## Asks for the owner's current phone code or the 12 words, in this window.
func _confirm(owner: String) -> bool:
	var e: Dictionary = doc["accounts"].get(owner, {})
	print("Type your current phone code (6 digits) or your 12 recovery words, then Enter:")
	var answer := OS.read_string_from_stdin(512).strip_edges()
	var now := int(Time.get_unix_time_from_system())
	if answer.length() == Totp.DIGITS and Totp.match_step(str(e.get("totp", "")), answer, now) >= 0:
		return true
	var norm := RecoveryWords.normalize(answer)
	if norm != "" and e.get("recovery") is Dictionary and PasswordHasher.verify(norm, e["recovery"]):
		return true
	print("Not confirmed: the code or the words do not match. Nothing was changed.")
	return false

func _new_secrets(acc: String, e: Dictionary) -> void:
	var secret := Totp.new_secret()
	var words := RecoveryWords.generate()
	e["totp"] = secret
	e["recovery"] = PasswordHasher.hash_password(words, 20000)
	e["created_at"] = int(Time.get_unix_time_from_system())
	_save()
	print("OWNER '%s'. Everything GM needs your phone code (or these words)." % acc)
	print("")
	print("1) PHONE: first DELETE every old 'Throne of Strings' entry in the authenticator app.")
	print("   Then choose 'Enter a setup key' (Inserir chave de configuracao) and type:")
	print("")
	print("      Account: Throne of Strings")
	print("      Key:     %s" % _group(secret))
	print("      Type:    time based (baseado no tempo)")
	print("")
	print("2) RECOVERY WORDS - write them on paper, keep them offline. Shown only now:")
	print("")
	var ws := words.split(" ")
	for i in ws.size():
		print("      %2d. %s" % [i + 1, ws[i]])
	print("")
	print("   This window shows them ONCE. Running the setup again will NOT show or make new ones.")

static func _group(s: String) -> String:
	var out: PackedStringArray = []
	for i in range(0, s.length(), 4):
		out.append(s.substr(i, 4))
	return " ".join(out)
