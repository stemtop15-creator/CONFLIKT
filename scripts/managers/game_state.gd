extends Node
## Game (autoload "Game")
## Global match configuration and static game data (modes, maps, teams, characters).

const GAME_SCENE := "res://scenes/main/game.tscn"
const MENU_SCENE := "res://scenes/menu/main_menu.tscn"

const MODES := [
	{
		"id": "team_score", "name": "TEAM SCORE",
		"desc": "Two teams compete for points. Every opponent you tag out adds a point to your team.",
		"rules": "First team to reach the target score wins. If time runs out, the higher score wins.",
	},
	{
		"id": "capture_point", "name": "CAPTURE POINT",
		"desc": "Capture and hold control zones A, B and C. Every held zone earns points over time.",
		"rules": "Stand in a zone to capture it. More teammates capture faster. Tagged players leave the zone.",
	},
	{
		"id": "objective_race", "name": "OBJECTIVE RACE",
		"desc": "Complete a chain of tasks: collect 3 data cores, activate the relay, hold the uplink.",
		"rules": "First team to finish all three stages wins. At time-out the team with more progress wins.",
	},
	{
		"id": "free_for_all", "name": "FREE FOR ALL",
		"desc": "No teams, no allies. Everyone tags everyone. One shared leaderboard.",
		"rules": "First to reach the target tag count wins, otherwise the leader at time-out wins.",
	},
]

const MAPS := [
	{
		"id": "industrial", "name": "INDUSTRIAL ZONE", "scene": "res://scenes/maps/industrial_zone.tscn",
		"desc": "Warehouses, container yards and factory blocks. Indoor and outdoor routes.",
		"colors": [Color(0.55, 0.57, 0.6), Color(0.95, 0.65, 0.2)],
	},
	{
		"id": "desert", "name": "DESERT TOWN", "scene": "res://scenes/maps/desert_town.tscn",
		"desc": "Sun-baked streets, adobe houses, a market square and palm-lined alleys.",
		"colors": [Color(0.93, 0.76, 0.5), Color(0.85, 0.42, 0.22)],
	},
	{
		"id": "city", "name": "CITY CENTER", "scene": "res://scenes/maps/city_center.tscn",
		"desc": "Evening downtown: towers, crossroads, a park and a parking lot.",
		"colors": [Color(0.25, 0.28, 0.45), Color(1.0, 0.8, 0.45)],
	},
	{
		"id": "base", "name": "BASE", "scene": "res://scenes/maps/training_base.tscn",
		"desc": "A sports training campus with an obstacle course, track and observation tower.",
		"colors": [Color(0.4, 0.7, 0.35), Color(0.9, 0.9, 0.95)],
	},
]

const TEAM_NAMES := ["AZURE VANGUARD", "CRIMSON PULSE"]
const TEAM_SHORT := ["BLUE", "RED"]
const TEAM_COLORS := [Color(0.18, 0.48, 1.0), Color(1.0, 0.24, 0.2)]
const TEAM_DESC := [
	"Calm, precise and coordinated. Blue armour plates with cyan light strips.",
	"Fast, bold and relentless. Red armour plates with amber light strips.",
]
const DIFFICULTIES := ["EASY", "NORMAL", "HARD"]
## Cosmetic accent trims unlocked by player level.
const TRIMS := [
	{"id": "standard", "name": "STANDARD", "level": 1, "desc": "Team-coloured light strips."},
	{"id": "gold", "name": "GOLD", "level": 3, "desc": "Polished gold accents."},
	{"id": "neon", "name": "NEON", "level": 5, "desc": "Bright neon-green glow."},
	{"id": "carbon", "name": "CARBON", "level": 8, "desc": "Stealthy dark carbon look."},
	{"id": "prism", "name": "PRISM", "level": 12, "desc": "Animated rainbow light strips."},
]
const TITLES := [
	{"name": "ROOKIE", "level": 1}, {"name": "CONTENDER", "level": 3}, {"name": "VETERAN", "level": 6},
	{"name": "ELITE", "level": 10}, {"name": "LEGEND", "level": 15},
]
const FFA_COLORS := [
	Color(0.2, 0.55, 1.0), Color(1.0, 0.3, 0.25), Color(0.3, 0.9, 0.4), Color(1.0, 0.8, 0.2),
	Color(0.75, 0.35, 1.0), Color(0.2, 0.9, 0.9), Color(1.0, 0.5, 0.1), Color(1.0, 0.4, 0.75),
	Color(0.6, 0.85, 0.2), Color(0.5, 0.5, 1.0), Color(0.95, 0.95, 0.95), Color(0.55, 0.35, 0.2),
	Color(0.1, 0.6, 0.5), Color(0.9, 0.2, 0.5), Color(0.4, 0.6, 0.8), Color(0.8, 0.6, 0.4),
	Color(0.3, 0.3, 0.3), Color(0.7, 0.9, 1.0), Color(1.0, 0.65, 0.55), Color(0.45, 0.75, 0.55),
]
const BOT_NAMES := [
	"Nova", "Bolt", "Echo", "Vex", "Kai", "Rook", "Zed", "Juno", "Pike", "Sol",
	"Flux", "Orin", "Mako", "Tess", "Ryn", "Dax", "Lumi", "Cato", "Ivo", "Wren",
]

var mode := 0
var map_index := 0
var player_team := 0
var character := 0
var team_size := 5
var difficulty := 1
var trim := 0
## True while the TRAINING tutorial is running.
var training := false
## Set by the results screen ("CHANGE MAP") so the menu opens a given panel.
var menu_open_panel := ""
## Automated tests: overrides the match duration (seconds). -1 = normal.
var duration_override := -1.0
var test_autoplay := false


func _ready() -> void:
	_load_from_settings.call_deferred()


func _load_from_settings() -> void:
	var last: Dictionary = Settings.data.last
	mode = clampi(last.mode, 0, MODES.size() - 1)
	map_index = clampi(last.map, 0, MAPS.size() - 1)
	player_team = clampi(last.team, 0, 1)
	character = clampi(last.character, 0, 3)
	trim = clampi(int(last.get("trim", 0)), 0, TRIMS.size() - 1)
	team_size = Settings.get_v("gameplay", "team_size")
	difficulty = Settings.get_v("gameplay", "difficulty")


## Persists the current selection so it is restored next time the game starts.
func save_selection() -> void:
	Settings.data.last = {"mode": mode, "map": map_index, "team": player_team, "character": character, "trim": trim}
	Settings.data.gameplay.team_size = team_size
	Settings.data.gameplay.difficulty = difficulty
	Settings.save_settings()


func get_mode() -> Dictionary:
	return MODES[mode]


func get_map() -> Dictionary:
	return MAPS[map_index]


func start_match() -> void:
	training = false
	save_selection()
	Scenes.change_scene(GAME_SCENE)


## Starts the step-by-step TRAINING tutorial on the BASE map.
func start_training() -> void:
	training = true
	save_selection()
	Scenes.change_scene(GAME_SCENE)


## Trim currently usable (falls back to STANDARD if it is still locked).
func active_trim_id() -> String:
	if not Stats.is_trim_unlocked(trim):
		return "standard"
	return TRIMS[trim].id


func go_to_menu(panel := "") -> void:
	menu_open_panel = panel
	Scenes.change_scene(MENU_SCENE)
