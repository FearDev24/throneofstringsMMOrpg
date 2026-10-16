class_name ProtoFlags
extends RefCounted
## Feasibility prototypes (docs/STRINGS_TIBIA_IMPLEMENTATION_ROADMAP.md, "Prototypes"): each is
## off unless the client starts with --proto=<name>[,<name>...]. Production clients never pass
## it, so nothing here changes the released game until a prototype is approved and promoted.
##   minimap   explored-area fog, map marks (right-click), wheel zoom on the minimap
##   presets   three action-bar presets per character, Ctrl+J cycles them
##   pm        (server) "@Name message" private messages and an ignore list

static var _flags := {}
static var _read := false

static func on(name: String) -> bool:
	if not _read:
		_read = true
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--proto="):
				for n in a.get_slice("=", 1).split(",", false):
					_flags[n.strip_edges()] = true
	return _flags.has(name)

## Tests only: switch a prototype on or off without command-line arguments.
static func force(name: String, enabled: bool) -> void:
	on(name)                       # read the command line first, so it does not overwrite this
	if enabled:
		_flags[name] = true
	else:
		_flags.erase(name)
