extends Node
## Settings (autoload "Settings")
## Stores, applies and persists every user setting: graphics, audio,
## controls (with key rebinding) and gameplay defaults.
## Saved as JSON in user://settings.json (survives closing the game).

signal settings_changed

const SAVE_PATH := "user://settings.json"
const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const QUALITY_NAMES := ["LOW", "MEDIUM", "HIGH", "ULTRA"]
const SHADOW_NAMES := ["OFF", "LOW", "MEDIUM", "HIGH"]
## 0 = automatic (from the quality preset), otherwise percent of the screen resolution.
const RENDER_SCALES := [0, 50, 60, 70, 85, 100]
const RENDER_SCALE_NAMES := ["AUTO", "50%", "60%", "70%", "85%", "100%"]
const FPS_LIMITS := [0, 30, 60, 90, 120, 144]
const FPS_LIMIT_NAMES := ["UNLIMITED", "30", "60", "90", "120", "144"]
const CAMERA_NAMES := ["FIRST PERSON", "THIRD PERSON"]
const BASE_SENSITIVITY := 0.0022

const ACTION_ORDER := ["move_forward", "move_back", "move_left", "move_right", "sprint", "jump", "crouch", "tag", "reload", "weapon_1", "weapon_2", "weapon_3", "weapon_4", "weapon_5", "weapon_next", "weapon_prev", "order_attack", "order_defend", "order_follow", "toggle_camera", "inspect", "scoreboard", "chat", "pause"]
const ACTION_LABELS := {
	"move_forward": "Move Forward",
	"move_back": "Move Back",
	"move_left": "Move Left",
	"move_right": "Move Right",
	"sprint": "Sprint",
	"jump": "Jump",
	"crouch": "Crouch (hold)",
	"tag": "Fire",
	"reload": "Reload",
	"weapon_1": "Weapon 1: Pulse Blaster",
	"weapon_2": "Weapon 2: Scatter",
	"weapon_3": "Weapon 3: Rail Lance",
	"weapon_4": "Weapon 4: Nova Launcher",
	"weapon_5": "Weapon 5: Arc Caster",
	"toggle_camera": "Toggle Camera (FPS/TPS)",
	"scoreboard": "Scoreboard (hold)",
	"chat": "Chat (online)",
	"inspect": "Inspect weapon",
	"weapon_next": "Next weapon",
	"weapon_prev": "Previous weapon",
	"order_attack": "Order bots: ATTACK aimed point",
	"order_defend": "Order bots: DEFEND my position",
	"order_follow": "Order bots: FOLLOW me",
	"pause": "Pause Menu",
}
const DEFAULT_BINDINGS := {
	"move_forward": {"type": "key", "code": KEY_W},
	"move_back": {"type": "key", "code": KEY_S},
	"move_left": {"type": "key", "code": KEY_A},
	"move_right": {"type": "key", "code": KEY_D},
	"sprint": {"type": "key", "code": KEY_SHIFT},
	"jump": {"type": "key", "code": KEY_SPACE},
	"crouch": {"type": "key", "code": KEY_C},
	"tag": {"type": "mouse", "code": MOUSE_BUTTON_LEFT},
	"reload": {"type": "key", "code": KEY_R},
	"weapon_1": {"type": "key", "code": KEY_1},
	"weapon_2": {"type": "key", "code": KEY_2},
	"weapon_3": {"type": "key", "code": KEY_3},
	"weapon_4": {"type": "key", "code": KEY_4},
	"weapon_5": {"type": "key", "code": KEY_5},
	"toggle_camera": {"type": "key", "code": KEY_V},
	"scoreboard": {"type": "key", "code": KEY_TAB},
	"chat": {"type": "key", "code": KEY_T},
	"inspect": {"type": "key", "code": KEY_F},
	"weapon_next": {"type": "mouse", "code": MOUSE_BUTTON_WHEEL_DOWN},
	"weapon_prev": {"type": "mouse", "code": MOUSE_BUTTON_WHEEL_UP},
	"order_attack": {"type": "key", "code": KEY_Z},
	"order_defend": {"type": "key", "code": KEY_X},
	"order_follow": {"type": "key", "code": KEY_B},
	"pause": {"type": "key", "code": KEY_ESCAPE},
}

var data: Dictionary = {}
var _env: Environment = null
var _sun: DirectionalLight3D = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	data = _defaults()
	load_settings()
	if not bool(data.graphics.auto_detected) and not is_headless():
		auto_detect_quality()
	Localization.install()
	apply_input_map()
	apply_all.call_deferred()


func _defaults() -> Dictionary:
	return {
		"graphics": {"resolution": 3, "fullscreen": true, "quality": 2, "shadows": 2, "vsync": true, "render_scale": 0, "fps_limit": 0, "auto_detected": false},
		"audio": {"master": 0.8, "music": 0.55, "sfx": 0.8, "voice": 0.9, "ambience": 0.7, "announcer": true},
		"controls": {"sensitivity": 1.0, "invert_y": false, "bindings": DEFAULT_BINDINGS.duplicate(true)},
		"gameplay": {"camera": 1, "difficulty": 1, "team_size": 5, "show_names": true, "language": "en",
			"colorblind": false, "show_fps": false, "ui_scale": 1.0, "pad_sensitivity": 1.0, "vibration": true, "killcam": true},
		"rules": {"time": 0, "target": 0, "weapons": 0, "pickups": true, "respawn": 1, "time_of_day": 0, "weather": 0},
		"online": {"relay": ""},
		"last": {"mode": 0, "map": 0, "team": 0, "character": 0, "trim": 0, "head": -1, "suit": 0, "visor": 0, "emblem": 0, "skin": 0, "wskin": "standard"},
	}


# ---------------------------------------------------------------- access
func get_v(section: String, key: String) -> Variant:
	return data[section][key]


func set_v(section: String, key: String, value: Variant, apply := true) -> void:
	data[section][key] = value
	if apply:
		apply_all()
	save_settings()


func mouse_sensitivity() -> float:
	return BASE_SENSITIVITY * float(data.controls.sensitivity)


# ---------------------------------------------------------------- persistence
func save_settings() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("Settings: cannot write " + SAVE_PATH)
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()


func load_settings() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("Settings: file is corrupted, defaults used")
		return
	var defaults := _defaults()
	for section in defaults.keys():
		if not parsed.has(section) or typeof(parsed[section]) != TYPE_DICTIONARY:
			continue
		for key in defaults[section].keys():
			if not parsed[section].has(key):
				continue
			data[section][key] = _coerce(defaults[section][key], parsed[section][key], key)
	data.graphics.resolution = clampi(data.graphics.resolution, 0, RESOLUTIONS.size() - 1)
	data.graphics.quality = clampi(data.graphics.quality, 0, 3)
	data.graphics.shadows = clampi(data.graphics.shadows, 0, 3)
	data.graphics.render_scale = clampi(int(data.graphics.render_scale), 0, RENDER_SCALES.size() - 1)
	data.graphics.fps_limit = clampi(int(data.graphics.fps_limit), 0, FPS_LIMITS.size() - 1)
	data.gameplay.team_size = clampi(data.gameplay.team_size, 2, 10)
	data.gameplay.difficulty = clampi(data.gameplay.difficulty, 0, 2)
	data.gameplay.camera = clampi(data.gameplay.camera, 0, 1)
	data.controls.sensitivity = clampf(data.controls.sensitivity, 0.1, 3.0)
	data.gameplay.ui_scale = clampf(data.gameplay.ui_scale, 0.8, 1.3)
	if not (String(data.gameplay.language) in ["en", "ru"]):
		data.gameplay.language = "en"


func _coerce(default_value: Variant, value: Variant, key: String) -> Variant:
	match typeof(default_value):
		TYPE_INT:
			return int(value) if (typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT) else default_value
		TYPE_FLOAT:
			return float(value) if (typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT) else default_value
		TYPE_BOOL:
			return bool(value) if typeof(value) == TYPE_BOOL else default_value
		TYPE_DICTIONARY:
			if key == "bindings" and typeof(value) == TYPE_DICTIONARY:
				var result: Dictionary = DEFAULT_BINDINGS.duplicate(true)
				for action in DEFAULT_BINDINGS.keys():
					var b = value.get(action)
					if typeof(b) == TYPE_DICTIONARY and b.has("type") and b.has("code"):
						if b.type == "key" or b.type == "mouse":
							result[action] = {"type": str(b.type), "code": int(b.code)}
				# Old saves: orders were on 4/5/6, which are now weapons 4 and 5.
				var old := {"order_attack": KEY_4, "order_defend": KEY_5, "order_follow": KEY_6}
				for action in old.keys():
					if result[action].type == "key" and int(result[action].code) == int(old[action]):
						result[action] = DEFAULT_BINDINGS[action].duplicate()
				return result
			return default_value
	return value


func reset_all() -> void:
	data = _defaults()
	if not is_headless():
		auto_detect_quality()
	apply_input_map()
	apply_all()
	save_settings()


# ---------------------------------------------------------------- input map
func apply_input_map() -> void:
	var bindings: Dictionary = data.controls.bindings
	for action in ACTION_ORDER:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		InputMap.action_erase_events(action)
		InputMap.action_add_event(action, make_event(bindings[action]))
	_add_gamepad_events()
	# Arrow keys as permanent secondary movement keys (helpful for beginners).
	InputMap.action_add_event("move_forward", make_event({"type": "key", "code": KEY_UP}))
	InputMap.action_add_event("move_back", make_event({"type": "key", "code": KEY_DOWN}))
	InputMap.action_add_event("move_left", make_event({"type": "key", "code": KEY_LEFT}))
	InputMap.action_add_event("move_right", make_event({"type": "key", "code": KEY_RIGHT}))


## Fixed gamepad layout (Xbox naming; works with any SDL-compatible controller).
func _add_gamepad_events() -> void:
	var axes := {
		"move_left": [JOY_AXIS_LEFT_X, -1.0], "move_right": [JOY_AXIS_LEFT_X, 1.0],
		"move_forward": [JOY_AXIS_LEFT_Y, -1.0], "move_back": [JOY_AXIS_LEFT_Y, 1.0],
		"tag": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
	}
	for action in axes.keys():
		var e := InputEventJoypadMotion.new()
		e.axis = axes[action][0]
		e.axis_value = axes[action][1]
		InputMap.action_add_event(action, e)
	var buttons := {
		"jump": JOY_BUTTON_A, "crouch": JOY_BUTTON_B, "reload": JOY_BUTTON_X, "toggle_camera": JOY_BUTTON_Y,
		"sprint": JOY_BUTTON_LEFT_STICK, "weapon_next": JOY_BUTTON_RIGHT_SHOULDER, "weapon_prev": JOY_BUTTON_LEFT_SHOULDER,
		"pause": JOY_BUTTON_START, "scoreboard": JOY_BUTTON_BACK, "order_attack": JOY_BUTTON_DPAD_UP,
		"order_defend": JOY_BUTTON_DPAD_LEFT, "order_follow": JOY_BUTTON_DPAD_RIGHT,
	}
	for action in buttons.keys():
		var b := InputEventJoypadButton.new()
		b.button_index = buttons[action]
		InputMap.action_add_event(action, b)


func make_event(b: Dictionary) -> InputEvent:
	if b.type == "mouse":
		var m := InputEventMouseButton.new()
		m.button_index = int(b.code)
		return m
	var k := InputEventKey.new()
	k.physical_keycode = int(b.code)
	return k


func event_to_binding(ev: InputEvent) -> Dictionary:
	if ev is InputEventKey:
		var code: int = ev.physical_keycode
		if code == 0:
			code = ev.keycode
		return {"type": "key", "code": code}
	if ev is InputEventMouseButton:
		return {"type": "mouse", "code": ev.button_index}
	return {}


func binding_text(b: Dictionary) -> String:
	if b.type == "mouse":
		match int(b.code):
			MOUSE_BUTTON_LEFT: return "Mouse Left"
			MOUSE_BUTTON_RIGHT: return "Mouse Right"
			MOUSE_BUTTON_MIDDLE: return "Mouse Middle"
			MOUSE_BUTTON_XBUTTON1: return "Mouse 4"
			MOUSE_BUTTON_XBUTTON2: return "Mouse 5"
			MOUSE_BUTTON_WHEEL_UP: return "Wheel Up"
			MOUSE_BUTTON_WHEEL_DOWN: return "Wheel Down"
		return "Mouse %d" % int(b.code)
	var s := OS.get_keycode_string(int(b.code))
	return s if s != "" else "?"


## Rebinds an action. If another action already uses that key, the two swap.
func rebind(action: String, b: Dictionary) -> void:
	var bindings: Dictionary = data.controls.bindings
	var old: Dictionary = bindings[action]
	for other in bindings.keys():
		if other != action and bindings[other].type == b.type and int(bindings[other].code) == int(b.code):
			bindings[other] = old
	bindings[action] = b
	apply_input_map()
	save_settings()
	settings_changed.emit()


func reset_bindings() -> void:
	data.controls.bindings = DEFAULT_BINDINGS.duplicate(true)
	apply_input_map()
	save_settings()
	settings_changed.emit()


# ---------------------------------------------------------------- applying
func apply_all() -> void:
	apply_graphics()
	apply_audio()
	apply_world()
	apply_ui()
	settings_changed.emit()


func is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


## First launch: pick settings that suit the graphics card. Integrated GPUs,
## the browser and software renderers start on LOW, other cards on MEDIUM/HIGH.
func auto_detect_quality() -> void:
	var name := RenderingServer.get_video_adapter_name().to_lower()
	var vendor := RenderingServer.get_video_adapter_vendor().to_lower()
	var weak := OS.get_name() == "Web" or RenderingServer.get_rendering_device() == null
	if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
		weak = true
	for k in ["intel", "uhd", "iris", "radeon(tm) graphics", "radeon graphics", "vega", "llvmpipe", "swiftshader", "mali", "adreno", "apple m1"]:
		if name.contains(k):
			weak = true
	var mid := name.contains("gtx 9") or name.contains("gtx 10") or name.contains("gt ") or name.contains("rx 5") or name.contains("mx")
	data.graphics.quality = 0 if weak else (1 if mid else 2)
	data.graphics.shadows = 1 if weak else 2
	data.graphics.render_scale = 0
	data.graphics.auto_detected = true
	print("Graphics auto-detect: %s (%s) -> %s" % [name, vendor, QUALITY_NAMES[data.graphics.quality]])
	save_settings()


## Resolution scale actually used for 3D (UI always stays sharp).
func render_scale() -> float:
	var g: Dictionary = data.graphics
	var rs := int(RENDER_SCALES[clampi(int(g.render_scale), 0, RENDER_SCALES.size() - 1)])
	if rs > 0:
		return rs / 100.0
	return [0.67, 0.85, 1.0, 1.0][int(g.quality)]


func apply_graphics() -> void:
	var g: Dictionary = data.graphics
	var q: int = g.quality
	var vp := get_tree().root
	# MSAA is expensive; LOW/MEDIUM use cheap FXAA instead.
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q <= 1 else Viewport.SCREEN_SPACE_AA_DISABLED
	var sc := render_scale()
	vp.scaling_3d_scale = sc
	# FSR upscaling keeps a lowered render resolution looking sharp (Forward+ only).
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if sc < 0.99 and RenderingServer.get_rendering_device() != null else Viewport.SCALING_3D_MODE_BILINEAR
	vp.fsr_sharpness = 0.3
	vp.mesh_lod_threshold = [4.0, 2.0, 1.0, 1.0][q]
	Engine.max_fps = int(FPS_LIMITS[clampi(int(g.fps_limit), 0, FPS_LIMITS.size() - 1)])
	if is_headless():
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if g.vsync else DisplayServer.VSYNC_DISABLED)
	if g.fullscreen:
		if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var res: Vector2i = RESOLUTIONS[g.resolution]
		var screen := DisplayServer.screen_get_size()
		res = Vector2i(mini(res.x, screen.x), mini(res.y, screen.y))
		DisplayServer.window_set_size(res)
		DisplayServer.window_set_position(DisplayServer.screen_get_position() + (screen - res) / 2)


func apply_ui() -> void:
	get_tree().root.content_scale_factor = float(data.gameplay.ui_scale)
	TranslationServer.set_locale(String(data.gameplay.language))


func apply_audio() -> void:
	_set_bus("Master", data.audio.master)
	_set_bus("Music", data.audio.music)
	_set_bus("SFX", data.audio.sfx)
	_set_bus("Voice", data.audio.voice)
	_set_bus("Ambience", float(data.audio.get("ambience", 0.7)))


func _set_bus(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, linear <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.001)))


## Maps and the menu call this so quality settings affect their lighting.
func register_world(env: Environment, sun: DirectionalLight3D) -> void:
	_env = env
	_sun = sun
	apply_world()


func apply_world() -> void:
	var q: int = data.graphics.quality
	var s: int = data.graphics.shadows
	if _env != null:
		_env.ssao_enabled = q >= 2
		_env.glow_enabled = q >= 1
		# half-resolution SSAO on HIGH, full on ULTRA
		RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_LOW if q < 3 else RenderingServer.ENV_SSAO_QUALITY_MEDIUM, q < 3, 0.5, 2, 50.0, 300.0)
		RenderingServer.environment_glow_set_use_bicubic_upscale(q >= 3)
		if q == 0:
			_env.ssr_enabled = false
			_env.fog_aerial_perspective = 0.0
		# ULTRA: real-time global illumination + volumetric fog (Forward+ renderer only).
		var rd := RenderingServer.get_rendering_device() != null
		_env.ssil_enabled = q >= 3 and rd
		_env.sdfgi_enabled = q >= 3 and rd
		_env.volumetric_fog_enabled = q >= 3 and rd
		if _env.volumetric_fog_enabled:
			_env.volumetric_fog_density = 0.006
			_env.volumetric_fog_albedo = _env.fog_light_color
			_env.volumetric_fog_length = 80.0
	if _sun != null and is_instance_valid(_sun):
		_sun.shadow_enabled = s > 0
		# Fewer cascades = far fewer shadow draw passes (LOW 1, MEDIUM 2, HIGH 4).
		_sun.directional_shadow_mode = [DirectionalLight3D.SHADOW_ORTHOGONAL, DirectionalLight3D.SHADOW_ORTHOGONAL, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS][s]
		_sun.directional_shadow_max_distance = [40.0, 40.0, 60.0, 110.0][s]
		RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096, 4096][s], true)
		RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW][s])
