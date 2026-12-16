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
	}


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
