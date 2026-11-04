class_name PersistenceService
extends RefCounted
## Storage facade used by game logic. Game code never touches files directly, so the
## backend can be swapped (JSON files today; SQL later) without touching services.

var backend: Backend
var log: ServerLog

func _init(b: Backend, logger: ServerLog = null) -> void:
	backend = b
	log = logger

static func key(name: String) -> String:
	var k := name.strip_edges().to_lower()
	var out := ""
	for ch in k:
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
		elif ch == " " or ch == "_" or ch == "-":
			out += "_"
	return out

func load_account(name: String):
	return backend.load_doc("accounts", key(name))

func save_account(name: String, doc: Dictionary) -> bool:
	var ok := backend.save_doc("accounts", key(name), doc)
	if not ok and log: log.error("persist", "failed to save account %s" % name)
	return ok

func account_exists(name: String) -> bool:
	return backend.exists("accounts", key(name))

func load_character(name: String):
	return backend.load_doc("characters", key(name))

func save_character(name: String, doc: Dictionary) -> bool:
	var ok := backend.save_doc("characters", key(name), doc)
	if not ok and log: log.error("persist", "failed to save character %s" % name)
	return ok

## Removes the character's record (CharacterDeletion archives it first).
func delete_character(name: String) -> bool:
	var ok := backend.delete_doc("characters", key(name))
	if not ok and log: log.error("persist", "failed to delete character %s" % name)
	return ok

func character_exists(name: String) -> bool:
	return backend.exists("characters", key(name))

## Keys of every saved character (the ranking reads them all).
func character_keys() -> Array:
	return backend.keys("characters")

# ------------------------------------------------------------------------------
class Backend extends RefCounted:
	func load_doc(_col: String, _k: String): return null
	func save_doc(_col: String, _k: String, _doc: Dictionary) -> bool: return false
	func exists(_col: String, _k: String) -> bool: return false
	func keys(_col: String) -> Array: return []
	func delete_doc(_col: String, _k: String) -> bool: return false

class MemoryBackend extends Backend:
	var store := {}
	func load_doc(col: String, k: String):
		var d = store.get(col, {}).get(k)
		return d.duplicate(true) if d != null else null
	func save_doc(col: String, k: String, doc: Dictionary) -> bool:
		if not store.has(col): store[col] = {}
		store[col][k] = doc.duplicate(true)
		return true
	func exists(col: String, k: String) -> bool:
		return store.get(col, {}).has(k)
	func keys(col: String) -> Array:
		return store.get(col, {}).keys()
	func delete_doc(col: String, k: String) -> bool:
		return store.get(col, {}).erase(k)

## One JSON document per record, written atomically (tmp + rename, previous kept as .bak).
class JsonFileBackend extends Backend:
	var root := ""
	func _init(dir: String) -> void:
		root = dir.trim_suffix("/")
		for col in ["accounts", "characters"]:
			DirAccess.make_dir_recursive_absolute(root + "/" + col)
	func _path(col: String, k: String) -> String:
		return "%s/%s/%s.json" % [root, col, k]
	func exists(col: String, k: String) -> bool:
		return k != "" and FileAccess.file_exists(_path(col, k))
	func keys(col: String) -> Array:
		var out: Array = []
		for f in DirAccess.get_files_at(root + "/" + col):
			if f.ends_with(".json"):                 # not the .tmp / .bak copies
				out.append(f.trim_suffix(".json"))
		return out
	## The record and its .bak / .tmp copies.
	func delete_doc(col: String, k: String) -> bool:
		if not exists(col, k):
			return false
		for suffix in [".bak", ".tmp"]:
			if FileAccess.file_exists(_path(col, k) + suffix):
				DirAccess.remove_absolute(_path(col, k) + suffix)
		return DirAccess.remove_absolute(_path(col, k)) == OK
	func load_doc(col: String, k: String):
		if not exists(col, k):
			return null
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(_path(col, k)))
		if parsed is Dictionary:
			return parsed
		# Corrupt file: fall back to the last good copy.
		var bak := _path(col, k) + ".bak"
		if FileAccess.file_exists(bak):
			parsed = JSON.parse_string(FileAccess.get_file_as_string(bak))
			if parsed is Dictionary:
				return parsed
		return null
	func save_doc(col: String, k: String, doc: Dictionary) -> bool:
		if k == "":
			return false
		DirAccess.make_dir_recursive_absolute(root + "/" + col)
		var path := _path(col, k)
		var tmp := path + ".tmp"
		var f := FileAccess.open(tmp, FileAccess.WRITE)
		if f == null:
			return false
		f.store_string(JSON.stringify(doc, "\t"))
		f.close()
		if FileAccess.file_exists(path):
			DirAccess.copy_absolute(path, path + ".bak")
			DirAccess.remove_absolute(path)
		return DirAccess.rename_absolute(tmp, path) == OK

## Copies the data dir into <data_dir>_backups/[<sub>/]<timestamp>/ and prunes old backups of
## that same kind (only timestamped folders are counted, so "hourly" is never pruned with the
## start-up ones). Returns the backup folder, or "" when there is nothing to back up. A backup
## that could not be written completely is removed and reported as "!<reason>".
static func backup_dir(data_dir: String, keep: int, sub := "") -> String:
	var root := data_dir.trim_suffix("/")
	if not DirAccess.dir_exists_absolute(root):
		return ""
	var stamp := Time.get_datetime_string_from_system(true).replace(":", "-")
	var dest_root := root + "_backups" + ("/" + sub if sub != "" else "")
	var dest := dest_root + "/" + stamp
	if not _copy_tree(root, dest):
		if DirAccess.dir_exists_absolute(dest):
			_remove_tree(dest)
		return "!cannot write %s (the server's user needs write access to it)" % dest_root
	var dirs := Array(DirAccess.get_directories_at(dest_root)).filter(func(d): return str(d).substr(0, 1).is_valid_int())
	dirs.sort()
	while dirs.size() > keep:
		_remove_tree(dest_root + "/" + str(dirs.pop_front()))
	return dest

static func _copy_tree(src: String, dst: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(dst) != OK:
		return false
	var ok := true
	for f in DirAccess.get_files_at(src):
		if f.ends_with(".json"):
			ok = DirAccess.copy_absolute(src + "/" + f, dst + "/" + f) == OK and ok
	for d in DirAccess.get_directories_at(src):
		ok = _copy_tree(src + "/" + d, dst + "/" + d) and ok
	return ok

static func _remove_tree(path: String) -> void:
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path + "/" + f)
	for d in DirAccess.get_directories_at(path):
		_remove_tree(path + "/" + d)
	DirAccess.remove_absolute(path)
