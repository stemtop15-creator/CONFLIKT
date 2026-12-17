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
	{
		"id": "ctf", "name": "CAPTURE THE FLAG",
		"desc": "Steal the enemy flag from their base and carry it to yours. Protect your own flag.",
		"rules": "Your flag must be at home to score. Tagging the carrier drops the flag. First to 3 captures wins.",
	},
	{
		"id": "koth", "name": "KING OF THE HILL",
		"desc": "One zone — the hill. Hold it alone to earn a point every second. It moves every minute.",
		"rules": "Only uncontested teams score. First team to 100 points wins, otherwise the leader at time-out.",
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
	{
		"id": "harbor", "name": "HARBOR", "scene": "res://scenes/maps/harbor.tscn",
		"desc": "A container port at dusk: gantry cranes, a cargo ship, a warehouse and a container maze.",
		"colors": [Color(0.2, 0.45, 0.62), Color(0.98, 0.65, 0.2)],
	},
]

const TEAM_NAMES := ["AZURE VANGUARD", "CRIMSON PULSE"]
const TEAM_SHORT := ["BLUE", "RED"]
const TEAM_COLORS := [Color(0.18, 0.48, 1.0), Color(1.0, 0.24, 0.2)]
## Colour-blind friendly palette (blue / orange).
const TEAM_COLORS_CB := [Color(0.15, 0.55, 1.0), Color(1.0, 0.62, 0.1)]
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
## Weapon skin id (Rewards.SKINS), saved with the selection.
var weapon_skin := "standard"
## Appearance editor choices (see CharacterModel.HEADGEAR / SUITS / VISORS / EMBLEMS / SKINS).
var look: Dictionary = {"head": -1, "suit": 0, "visor": 0, "emblem": 0, "skin": 0}
## True while the TRAINING tutorial is running.
var training := false
## Set by the results screen ("CHANGE MAP") so the menu opens a given panel.
var menu_open_panel := ""
## One-off message shown in the menu (e.g. "The host closed the game.").
var menu_notice := ""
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
	weapon_skin = String(last.get("wskin", "standard"))
	look = {
		"head": clampi(int(last.get("head", -1)), -1, CharacterModel.HEADGEAR.size() - 2),
		"suit": clampi(int(last.get("suit", 0)), 0, CharacterModel.SUITS.size() - 1),
		"visor": clampi(int(last.get("visor", 0)), 0, CharacterModel.VISORS.size() - 1),
		"emblem": clampi(int(last.get("emblem", 0)), 0, CharacterModel.EMBLEMS.size() - 1),
		"skin": clampi(int(last.get("skin", 0)), 0, CharacterModel.SKINS.size() - 1),
	}
	team_size = Settings.get_v("gameplay", "team_size")
	difficulty = Settings.get_v("gameplay", "difficulty")


## Persists the current selection so it is restored next time the game starts.
func save_selection() -> void:
	Settings.data.last = {"mode": mode, "map": map_index, "team": player_team, "character": character, "trim": trim,
		"head": int(look.head), "suit": int(look.suit), "visor": int(look.visor), "emblem": int(look.emblem), "skin": int(look.skin), "wskin": weapon_skin}
	Settings.data.gameplay.team_size = team_size
	Settings.data.gameplay.difficulty = difficulty
	Settings.save_settings()


const ACHIEVEMENTS := [
	{"id": "first_tag", "name": "FIRST TAG", "desc": "Tag out your first opponent."},
	{"id": "streak5", "name": "ON FIRE", "desc": "5 tag-outs in a row without being tagged."},
	{"id": "sharpshooter", "name": "SHARPSHOOTER", "desc": "Tag out with the Rail Lance from 40+ m."},
	{"id": "flawless", "name": "FLAWLESS", "desc": "Win a match without being tagged (3+ tags)."},
	{"id": "win_hard", "name": "HARD CORE", "desc": "Win a match against HARD bots."},
	{"id": "all_modes", "name": "ALL-ROUNDER", "desc": "Win in four different game modes."},
	{"id": "all_maps", "name": "TOURIST", "desc": "Play a match on every map."},
	{"id": "trainee", "name": "GRADUATE", "desc": "Complete the training."},
	{"id": "capturer", "name": "ZONE MASTER", "desc": "Capture 10 zones or objectives in total."},
	{"id": "collector", "name": "COLLECTOR", "desc": "Pick up 25 bonuses in total."},
	{"id": "storm", "name": "STORM CHASER", "desc": "Win a match in the rain."},
	{"id": "marathon", "name": "MARATHON", "desc": "Play 10 matches."},
	{"id": "flag_runner", "name": "FLAG RUNNER", "desc": "Capture the enemy flag yourself."},
	{"id": "king", "name": "KING OF THE HILL", "desc": "Win a King of the Hill match."},
	{"id": "level5", "name": "RISING STAR", "desc": "Reach level 5."},
	{"id": "level10", "name": "ELITE", "desc": "Reach level 10."},
]


func achievement_name(id: String) -> String:
	for a in ACHIEVEMENTS:
		if a.id == id:
			return a.name
	return id


## Custom match rules (stored in Settings.data.rules).
const RULE_TIME := [0, 3, 5, 8, 12]                       # minutes, 0 = mode default
const RULE_TIME_NAMES := ["MODE DEFAULT", "3 MIN", "5 MIN", "8 MIN", "12 MIN"]
const RULE_TARGET := [1.0, 0.5, 1.5, 2.0]
const RULE_TARGET_NAMES := ["DEFAULT", "SHORT (x0.5)", "LONG (x1.5)", "MARATHON (x2)"]
const RULE_WEAPON_NAMES := ["ALL WEAPONS", "PULSE BLASTER ONLY", "SCATTER ONLY", "RAIL LANCE ONLY", "NOVA LAUNCHER ONLY", "ARC CASTER ONLY"]
const RULE_RESPAWN := [1.0, 3.0, 6.0]
const RULE_RESPAWN_NAMES := ["FAST (1 s)", "NORMAL (3 s)", "SLOW (6 s)"]
const TIME_OF_DAY_NAMES := ["MAP DEFAULT", "DAY", "SUNSET", "NIGHT"]
const WEATHER_NAMES := ["CLEAR", "RAIN", "FOG", "RANDOM"]


func rule(key: String) -> Variant:
	# In an online match everybody uses the host's rules.
	if Net.is_online and Net.match_config.has("rules_resolved"):
		return Net.match_config.rules_resolved.get(key, Settings._defaults().rules[key])
	return Settings.data.rules.get(key, Settings._defaults().rules[key])


func set_rule(key: String, value: Variant) -> void:
	Settings.data.rules[key] = value
	Settings.save_settings()


## Team colour, respecting the colour-blind setting.
func team_color(t: int) -> Color:
	var cb: bool = Settings.data.gameplay.get("colorblind", false)
	return (TEAM_COLORS_CB if cb else TEAM_COLORS)[clampi(t, 0, 1)]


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
func active_skin_id() -> String:
	var i := Rewards.skin_index(weapon_skin)
	return Rewards.SKINS[i].id if Rewards.is_unlocked(i) else "standard"


func active_trim_id() -> String:
	if not Stats.is_trim_unlocked(trim):
		return "standard"
	return TRIMS[trim].id


func go_to_menu(panel := "") -> void:
	menu_open_panel = panel
	Scenes.change_scene(MENU_SCENE)
