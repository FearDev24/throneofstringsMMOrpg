class_name SkillProgressionService
extends RefCounted
## Skill progression by USE. The only place the skill curve is computed:
##   required_tries(level) = base_tries * vocation_rate ^ (level - base_level)
## For Magic Level the "tries" are mana points validly spent.

var gs: GameServer

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func ensure_skills(p: ServerPlayer) -> void:
	for sid in gs.data.skills:
		if not p.skills.has(sid):
			p.skills[sid] = {"level": gs.data.skills[sid].start_level, "tries": 0.0}

func required_tries(voc: Defs.VocationDefinition, skill_id: String, level: int) -> float:
	var sd: Defs.SkillDefinition = gs.data.skills.get(skill_id)
	if sd == null:
		return INF
	return sd.base_tries * pow(voc.skill_rate(skill_id), maxi(0, level - sd.base_level))

func percent(p: ServerPlayer, skill_id: String) -> int:
	var s = p.skills.get(skill_id)
	if s == null:
		return 0
	var req := required_tries(p.voc, skill_id, int(s["level"]))
	return clampi(int(floor(100.0 * float(s["tries"]) / req)), 0, 99)

## Adds training tries. Returns number of levels gained.
func add_tries(p: ServerPlayer, skill_id: String, amount: float) -> int:
	if amount <= 0.0 or not p.skills.has(skill_id):
		return 0
	var s: Dictionary = p.skills[skill_id]
	s["tries"] = float(s["tries"]) + amount
	var gained := 0
	var req := required_tries(p.voc, skill_id, int(s["level"]))
	while float(s["tries"]) >= req and gained < 50:
		s["tries"] = float(s["tries"]) - req
		s["level"] = int(s["level"]) + 1
		gained += 1
		req = required_tries(p.voc, skill_id, int(s["level"]))
	if gained > 0:
		var sd: Defs.SkillDefinition = gs.data.skills[skill_id]
		gs.system_msg(p, "You advanced to %s level %d." % [sd.name, int(s["level"])])
		gs.fx(p.map_id, "skill_up", p.id, p.id, int(s["level"]), {"skill": skill_id})
	p.dirty_self = true
	return gained

func add_mana_spent(p: ServerPlayer, mana: float) -> int:
	return add_tries(p, "magic", mana)

func set_level(p: ServerPlayer, skill_id: String, level: int) -> void:
	if p.skills.has(skill_id):
		p.skills[skill_id] = {"level": maxi(0, level), "tries": 0.0}
		p.dirty_self = true

## {skill: {level, pct}} for the self payload. Rebuilt only when the skills changed: the
## payload is built after every step, the skills rarely change (docs/PERFORMANCE.md).
func summary(p: ServerPlayer) -> Dictionary:
	if not p.skills_summary.is_empty() and p.skills == p.skills_summary_of:
		return p.skills_summary
	var out := {}
	for sid in p.skills:
		out[sid] = {"level": int(p.skills[sid]["level"]), "pct": percent(p, sid)}
	p.skills_summary = out
	p.skills_summary_of = p.skills.duplicate(true)
	return out
