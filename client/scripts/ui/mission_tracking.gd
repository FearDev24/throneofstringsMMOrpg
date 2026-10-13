class_name MissionTracking
extends RefCounted
## Local display preferences only. Progress always comes from the authoritative server.
## Prefixes keep quest IDs separate from repeatable Hunters' Lodge task IDs.
var selected: Array[String] = []
var path: String
var character: String

func _init(p_path: String, p_character: String) -> void:
	path = p_path
	character = p_character.to_lower()
	var cfg := ConfigFile.new()
	if cfg.load(path) == OK:
		var saved = cfg.get_value("mission_tracking", character, [])
		if saved is Array:
			for key in saved:
				if key is String and (key.begins_with("quest:") or key.begins_with("hunt:")) and not selected.has(key):
					selected.append(key)

func has(key: String) -> bool:
	return selected.has(key)

func set_tracked(key: String, enabled: bool) -> void:
	if enabled and not selected.has(key):
		selected.append(key)
	elif not enabled:
		selected.erase(key)
	if character.is_empty():
		return
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value("mission_tracking", character, selected)
	cfg.save(path)

static func entries(state: ClientState, completed := false) -> Array:
	var result: Array = []
	for q in state.quests:
		if (str(q.get("state", "")) == "done") != completed:
			continue
		result.append({"key": "quest:" + str(q.get("id", "")), "source": "quest", "name": q.get("name", ""),
			"description": q.get("description", ""), "complete": q.get("complete", false), "done": completed,
			"status": "Return to %s" % q.get("giver", "") if q.get("complete", false) else "",
			"objectives": q.get("objectives", [])})
	if not completed:
		for task in state.hunt.get("tasks", []):
			if not bool(task.get("active", false)):
				continue
			var current := int(task.get("progress", 0))
			var need := maxi(1, int(task.get("kills", 1)))
			result.append({"key": "hunt:" + str(task.get("id", "")), "source": "hunt", "name": task.get("name", ""),
				"description": "", "complete": current >= need, "done": false,
				"status": "Ready to report" if current >= need else "",
				"objectives": [{"text": ", ".join(task.get("monsters", [])), "cur": current, "need": need}]})
	return result

func visible_entries(state: ClientState) -> Array:
	return entries(state).filter(func(e): return has(e["key"]))
