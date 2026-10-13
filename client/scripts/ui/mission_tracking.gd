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
		if follows_story():
			_save_follow(false)          # the player chose: story quests are no longer added
	if character.is_empty():
		return
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value("mission_tracking", character, selected)
	cfg.save(path)

## Story tracking (D-083). A brand-new character (its first story quest not handed in yet)
## that never chose what to track follows the story: each active story quest is tracked as
## it begins. Decided once per character and saved; existing characters, and anyone who
## already picked quests, keep exactly their own choices. Untracking a quest stops it.
const STORY_SECTION := "mission_story"

func follows_story() -> bool:
	var cfg := ConfigFile.new()
	cfg.load(path)
	return not character.is_empty() and cfg.has_section_key(STORY_SECTION, character) and bool(cfg.get_value(STORY_SECTION, character))

func _save_follow(on: bool) -> void:
	if character.is_empty():
		return
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value(STORY_SECTION, character, on)
	cfg.save(path)

## A character whose first story quest (onboarding.json story_quest) is not done.
static func is_newcomer(state: ClientState) -> bool:
	var first := str(Onboarding.data().get("story_quest", ""))
	for q in state.quests:
		if str(q.get("id", "")) == first:
			return str(q.get("state", "")) != "done"
	return false

## Called with each quest log: true when a story quest was added to the tracked list.
func follow_story(state: ClientState) -> bool:
	if character.is_empty():
		return false
	var cfg := ConfigFile.new()
	cfg.load(path)
	if not cfg.has_section_key(STORY_SECTION, character):
		_save_follow(not cfg.has_section_key("mission_tracking", character) and is_newcomer(state))
	if not follows_story():
		return false
	var added := false
	for q in state.quests:
		var key := "quest:" + str(q.get("id", ""))
		if str(q.get("kind", "")) == "story" and str(q.get("state", "")) == "active" and not selected.has(key):
			selected.append(key)
			added = true
	if added:
		cfg.load(path)
		cfg.set_value("mission_tracking", character, selected)
		cfg.save(path)
	return added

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
