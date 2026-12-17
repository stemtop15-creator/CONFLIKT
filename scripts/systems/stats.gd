extends Node
## Stats (autoload "Stats")
## Local player statistics saved to user://stats.json.

signal stats_changed

const SAVE_PATH := "user://stats.json"

var data: Dictionary = {}


func _ready() -> void:
	data = _defaults()
	load_stats()


func _defaults() -> Dictionary:
	return {
		"matches": 0,
		"wins": 0,
		"losses": 0,
		"draws": 0,
		"total_points": 0,
		"total_tags": 0,
		"best_score": 0,
		"play_time": 0.0,
		"modes": {},
		"maps": {},
		"xp": 0,
		"training_done": false,
		"achievements": {},
		"total_captures": 0,
		"total_pickups": 0,
		"modes_won": {},
		"daily": {},
		"medals": {},
		"medals_total": 0,
		"dailies_total": 0,
	}


## Unlocks an achievement. Returns true only the first time.
func unlock(id: String) -> bool:
	if data.achievements.get(id, false):
		return false
	data.achievements[id] = true
	save_stats()
	stats_changed.emit()
	return true


func has_achievement(id: String) -> bool:
	return bool(data.achievements.get(id, false))


## End-of-match bookkeeping for achievements. Returns newly unlocked ids.
func evaluate_match(ctx: Dictionary) -> Array:
	var new: Array = []
	data.total_captures = int(data.total_captures) + int(ctx.get("captures", 0))
	data.total_pickups = int(data.total_pickups) + int(ctx.get("pickups", 0))
	var won: bool = ctx.get("result", "") == "win"
	if won:
		data.modes_won[String(ctx.get("mode_id", ""))] = true
	var checks := {
		"flawless": won and int(ctx.get("times_tagged", 1)) == 0 and int(ctx.get("tags", 0)) >= 3,
		"win_hard": won and int(ctx.get("difficulty", 0)) == 2,
		"all_modes": data.modes_won.size() >= 4,
		"all_maps": data.maps.size() >= Game.MAPS.size(),
		"capturer": int(data.total_captures) >= 10,
		"collector": int(data.total_pickups) >= 25,
		"storm": won and ctx.get("weather", "") == "rain",
		"marathon": int(data.matches) >= 10,
		"king": won and ctx.get("mode_id", "") == "koth",
		"level5": level() >= 5,
		"level10": level() >= 10,
		"trainee": bool(data.training_done),
	}
	for id in checks.keys():
		if checks[id] and unlock(id):
			new.append(id)
	save_stats()
	return new


# ---------------------------------------------------------------- progression
## XP needed to go from level L to L+1.
static func xp_for_level(level: int) -> int:
	return 300 + 100 * level


## {level, into (xp inside the level), need (xp to next level)}
func level_info(total := -1) -> Dictionary:
	var xp := int(data.xp) if total < 0 else total
	var level := 1
	while xp >= xp_for_level(level):
		xp -= xp_for_level(level)
		level += 1
	return {"level": level, "into": xp, "need": xp_for_level(level)}


func level() -> int:
	return int(level_info().level)


## Adds XP and returns {gained, old_level, new_level, unlocked: Array of trim names}.
func add_xp(amount: int) -> Dictionary:
	var old_level := level()
	data.xp = int(data.xp) + maxi(0, amount)
	var new_level := level()
	var unlocked: Array = []
	for t in Game.TRIMS:
		if int(t.level) > old_level and int(t.level) <= new_level:
			unlocked.append(t.name)
	save_stats()
	stats_changed.emit()
	return {"gained": amount, "old_level": old_level, "new_level": new_level, "unlocked": unlocked}


func title() -> String:
	var lv := level()
	var best: String = Game.TITLES[0].name
	for t in Game.TITLES:
		if lv >= int(t.level):
			best = t.name
	return TranslationServer.translate(best)


func is_trim_unlocked(i: int) -> bool:
	return level() >= int(Game.TRIMS[clampi(i, 0, Game.TRIMS.size() - 1)].level)


## result: {mode_id, map_id, result ("win"/"loss"/"draw"), score, tags, duration}
func record_match(r: Dictionary) -> void:
	data.matches = int(data.matches) + 1
	match String(r.get("result", "draw")):
		"win": data.wins = int(data.wins) + 1
		"loss": data.losses = int(data.losses) + 1
		_: data.draws = int(data.draws) + 1
	var score := int(r.get("score", 0))
	data.total_points = int(data.total_points) + score
	data.total_tags = int(data.total_tags) + int(r.get("tags", 0))
	data.best_score = maxi(int(data.best_score), score)
	data.play_time = float(data.play_time) + float(r.get("duration", 0.0))
	var mode_id := String(r.get("mode_id", "unknown"))
	data.modes[mode_id] = int(data.modes.get(mode_id, 0)) + 1
	var map_id := String(r.get("map_id", "unknown"))
	var m: Dictionary = data.maps.get(map_id, {"best": 0, "played": 0, "wins": 0})
	m["best"] = maxi(int(m.get("best", 0)), score)
	m["played"] = int(m.get("played", 0)) + 1
	if r.get("result", "") == "win":
		m["wins"] = int(m.get("wins", 0)) + 1
	data.maps[map_id] = m
	save_stats()
	stats_changed.emit()


func favorite_mode_id() -> String:
	var best := ""
	var best_n := 0
	for k in data.modes.keys():
		if int(data.modes[k]) > best_n:
			best_n = int(data.modes[k])
			best = k
	return best


func map_best(map_id: String) -> int:
	var m = data.maps.get(map_id)
	if typeof(m) == TYPE_DICTIONARY:
		return int(m.get("best", 0))
	return 0


func reset() -> void:
	data = _defaults()
	save_stats()
	stats_changed.emit()


func save_stats() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("Stats: cannot write " + SAVE_PATH)
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()


func load_stats() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("Stats: file is corrupted, starting fresh")
		return
	for k in data.keys():
		if parsed.has(k) and typeof(parsed[k]) == typeof(data[k]):
			data[k] = parsed[k]
		elif parsed.has(k) and typeof(data[k]) == TYPE_INT and typeof(parsed[k]) == TYPE_FLOAT:
			data[k] = int(parsed[k])
