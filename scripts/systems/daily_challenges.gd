class_name DailyChallenges
extends RefCounted
## Three daily challenges, picked from a pool by the date (same for everyone on
## the same day), stored in Stats.data.daily. Completing one gives XP.
## Progress kinds: tags, tags_w0/1/2 (per weapon), wins, matches, captures,
## pickups, streak3, mode_<id>, map_<id>.

const POOL := [
	{"id": "tags", "kind": "tags", "target": 15, "xp": 120, "text": "Tag out %d opponents"},
	{"id": "tags_big", "kind": "tags", "target": 30, "xp": 220, "text": "Tag out %d opponents"},
	{"id": "blaster", "kind": "tags_w0", "target": 10, "xp": 120, "text": "Tag out %d opponents with the Pulse Blaster"},
	{"id": "scatter", "kind": "tags_w1", "target": 8, "xp": 130, "text": "Tag out %d opponents with the Scatter"},
	{"id": "rail", "kind": "tags_w2", "target": 5, "xp": 140, "text": "Tag out %d opponents with the Rail Lance"},
	{"id": "nova", "kind": "tags_w3", "target": 6, "xp": 140, "text": "Tag out %d opponents with the Nova Launcher"},
	{"id": "arc", "kind": "tags_w4", "target": 8, "xp": 130, "text": "Tag out %d opponents with the Arc Caster"},
	{"id": "wins", "kind": "wins", "target": 2, "xp": 160, "text": "Win %d matches"},
	{"id": "matches", "kind": "matches", "target": 3, "xp": 100, "text": "Play %d matches"},
	{"id": "captures", "kind": "captures", "target": 3, "xp": 130, "text": "Capture %d zones, flags or objectives"},
	{"id": "pickups", "kind": "pickups", "target": 6, "xp": 90, "text": "Pick up %d bonuses"},
	{"id": "streak", "kind": "streak3", "target": 1, "xp": 150, "text": "Tag out 3 opponents in a row without being tagged (%d time)"},
	{"id": "ctf", "kind": "mode_ctf", "target": 1, "xp": 90, "text": "Play %d Capture the Flag match"},
	{"id": "koth", "kind": "mode_koth", "target": 1, "xp": 90, "text": "Play %d King of the Hill match"},
	{"id": "cp", "kind": "mode_capture_point", "target": 1, "xp": 80, "text": "Play %d Capture Point match"},
	{"id": "harbor", "kind": "map_harbor", "target": 1, "xp": 80, "text": "Play %d match on HARBOR"},
	{"id": "desert", "kind": "map_desert", "target": 1, "xp": 80, "text": "Play %d match on DESERT TOWN"},
]


static func today() -> String:
	return Time.get_date_string_from_system()


## Seconds until local midnight (when new challenges appear).
static func seconds_left() -> int:
	var t := Time.get_time_dict_from_system()
	return 86400 - (int(t.hour) * 3600 + int(t.minute) * 60 + int(t.second))


## Makes sure today's challenges exist. Returns the list.
static func current() -> Array:
	var d: Dictionary = Stats.data.get("daily", {})
	if String(d.get("date", "")) != today() or (d.get("list", []) as Array).size() != 3:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(today())
		var ids: Array = []
		var kinds: Array = []
		while ids.size() < 3:
			var c: Dictionary = POOL[rng.randi() % POOL.size()]
			var family := String(c.kind).substr(0, 4)
			if c.id in ids or family in kinds:
				continue
			ids.append(c.id)
			kinds.append(family)
		var list: Array = []
		for id in ids:
			list.append({"id": id, "progress": 0, "done": false})
		d = {"date": today(), "list": list}
		Stats.data["daily"] = d
		Stats.save_stats()
	return d.list


static func def(id: String) -> Dictionary:
	for c in POOL:
		if c.id == id:
			return c
	return {}


static func text(id: String) -> String:
	var c := def(id)
	return TranslationServer.translate(String(c.text)) % int(c.target) if not c.is_empty() else id


## Adds progress. Returns the challenges completed by this call: [{id, xp}]
static func add(kind: String, amount := 1) -> Array:
	var done: Array = []
	if amount <= 0:
		return done
	for e in current():
		var c := def(String(e.id))
		if c.is_empty() or bool(e.done) or String(c.kind) != kind:
			continue
		e.progress = mini(int(e.progress) + amount, int(c.target))
		if int(e.progress) >= int(c.target):
			e.done = true
			Stats.data["dailies_total"] = int(Stats.data.get("dailies_total", 0)) + 1
			Stats.add_xp(int(c.xp))
			done.append({"id": e.id, "xp": int(c.xp)})
	Stats.save_stats()
	return done


static func completed_count() -> int:
	var n := 0
	for e in current():
		if bool(e.done):
			n += 1
	return n
