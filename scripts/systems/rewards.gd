class_name Rewards
extends RefCounted
## Rewards: weapon skins (unlocked by level, medals, daily challenges and
## achievements) and match medals (extra XP for special performances).

const SKINS := [
	{"id": "standard", "name": "STANDARD", "desc": "Team colours.", "type": "level", "value": 1},
	{"id": "carbon", "name": "CARBON", "desc": "Black carbon weave with a glossy coat.", "type": "level", "value": 2},
	{"id": "arctic", "name": "ARCTIC", "desc": "White and grey winter camouflage.", "type": "level", "value": 4},
	{"id": "jungle", "name": "JUNGLE", "desc": "Green woodland camouflage.", "type": "level", "value": 6},
	{"id": "digital", "name": "DIGITAL", "desc": "Pixel camouflage in team tones.", "type": "dailies", "value": 5},
	{"id": "neon", "name": "NEON", "desc": "Dark shell with glowing panels.", "type": "medals", "value": 10},
	{"id": "gold", "name": "GOLD", "desc": "Polished gold plating.", "type": "level", "value": 10},
	{"id": "prism", "name": "PRISM", "desc": "Colour-shifting panels.", "type": "achievements", "value": 10},
]

const MEDALS := [
	{"id": "mvp", "name": "MVP", "desc": "Best score of the match.", "xp": 60},
	{"id": "sharp", "name": "SHARPSHOOTER", "desc": "3+ tag-outs with the Rail Lance.", "xp": 40},
	{"id": "boom", "name": "DEMOLITION", "desc": "3+ tag-outs with the Nova Launcher.", "xp": 40},
	{"id": "spark", "name": "LIVE WIRE", "desc": "4+ tag-outs with the Arc Caster.", "xp": 40},
	{"id": "close", "name": "CLOSE QUARTERS", "desc": "4+ tag-outs with the Scatter.", "xp": 35},
	{"id": "streak", "name": "UNSTOPPABLE", "desc": "5 tag-outs in a row.", "xp": 50},
	{"id": "objective", "name": "OBJECTIVE HERO", "desc": "3+ captures in one match.", "xp": 50},
	{"id": "survivor", "name": "SURVIVOR", "desc": "Never tagged out (60 s or more).", "xp": 45},
	{"id": "collector", "name": "SCAVENGER", "desc": "3+ bonuses picked up.", "xp": 25},
]


static func skin_index(id: String) -> int:
	for i in SKINS.size():
		if SKINS[i].id == id:
			return i
	return 0


static func skin_progress(i: int) -> Array:
	var s: Dictionary = SKINS[i]
	match String(s.type):
		"level": return [Stats.level(), int(s.value)]
		"medals": return [int(Stats.data.get("medals_total", 0)), int(s.value)]
		"dailies": return [int(Stats.data.get("dailies_total", 0)), int(s.value)]
		"achievements": return [(Stats.data.achievements as Dictionary).size(), int(s.value)]
	return [0, 1]


static func is_unlocked(i: int) -> bool:
	var p := skin_progress(i)
	return int(p[0]) >= int(p[1])


static func unlock_text(i: int) -> String:
	var s: Dictionary = SKINS[i]
	var p := skin_progress(i)
	match String(s.type):
		"level": return TranslationServer.translate("Level %d") % int(s.value)
		"medals": return TranslationServer.translate("%d / %d medals") % [mini(int(p[0]), int(s.value)), int(s.value)]
		"dailies": return TranslationServer.translate("%d / %d daily challenges") % [mini(int(p[0]), int(s.value)), int(s.value)]
		"achievements": return TranslationServer.translate("%d / %d achievements") % [mini(int(p[0]), int(s.value)), int(s.value)]
	return ""


static func medal(id: String) -> Dictionary:
	for m in MEDALS:
		if m.id == id:
			return m
	return {}


## Medals earned by the player in a finished match.
## ctx: {is_best, tags_w (Array per weapon), streak, captures, times_tagged, duration, pickups}
static func evaluate(ctx: Dictionary) -> Array:
	var out: Array = []
	var tw: Array = ctx.get("tags_w", [0, 0, 0, 0, 0])
	if bool(ctx.get("is_best", false)) and int(ctx.get("score", 0)) > 0:
		out.append("mvp")
	if int(tw[2]) >= 3:
		out.append("sharp")
	if tw.size() > 3 and int(tw[3]) >= 3:
		out.append("boom")
	if tw.size() > 4 and int(tw[4]) >= 4:
		out.append("spark")
	if int(tw[1]) >= 4:
		out.append("close")
	if int(ctx.get("streak", 0)) >= 5:
		out.append("streak")
	if int(ctx.get("captures", 0)) >= 3:
		out.append("objective")
	if int(ctx.get("times_tagged", 1)) == 0 and float(ctx.get("duration", 0.0)) >= 60.0:
		out.append("survivor")
	if int(ctx.get("pickups", 0)) >= 3:
		out.append("collector")
	return out


# ---------------------------------------------------------------- skins on weapons
static var _camo: Dictionary = {}


## Camouflage texture made from layered noise thresholds (cached).
static func camo_texture(kind: String, team: Color) -> Texture2D:
	var key := kind + team.to_html()
	if _camo.has(key):
		return _camo[key]
	var cols: Array
	match kind:
		"arctic": cols = [Color(0.92, 0.93, 0.95), Color(0.72, 0.75, 0.8), Color(0.45, 0.5, 0.56)]
		"jungle": cols = [Color(0.33, 0.4, 0.22), Color(0.2, 0.27, 0.14), Color(0.48, 0.42, 0.28)]
		_: cols = [team.darkened(0.55), team.darkened(0.2), Color(0.12, 0.13, 0.16)]
	var n := FastNoiseLite.new()
	n.seed = hash(kind)
	n.frequency = 0.035
	n.fractal_octaves = 2
	var n2 := FastNoiseLite.new()
	n2.seed = hash(kind) + 7
	n2.frequency = 0.06
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var pix := 8 if kind == "digital" else 1
	for y in size:
		for x in size:
			var sx := (x / pix) * pix
			var sy := (y / pix) * pix
			var v := n.get_noise_2d(sx, sy)
			var v2 := n2.get_noise_2d(sx, sy)
			var c: Color = cols[0]
			if v > 0.12:
				c = cols[1]
			if v2 > 0.25:
				c = cols[2]
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_camo[key] = t
	return t


## Re-paints a weapon's materials (polymer shell and paint panels) for a skin.
static func apply_skin(mats: Dictionary, skin: String, team: Color) -> void:
	var poly: StandardMaterial3D = mats.polymer
	var paint: StandardMaterial3D = mats.paint
	match skin:
		"carbon":
			poly.albedo_color = Color(0.08, 0.08, 0.09)
			poly.normal_texture = WeaponBuilder._noise_tex("weave", 1.2, 1, true)
			poly.normal_scale = 0.6
			poly.uv1_scale = Vector3.ONE * 26.0
			poly.clearcoat_enabled = true
			poly.clearcoat = 0.8
			poly.roughness = 0.35
		"arctic", "jungle", "digital":
			poly.albedo_texture = camo_texture(skin, team)
			poly.albedo_color = Color.WHITE
			poly.uv1_scale = Vector3.ONE * 3.0
			var dark: StandardMaterial3D = mats.dark
			dark.albedo_texture = poly.albedo_texture
			dark.albedo_color = Color(0.55, 0.55, 0.55)
			dark.uv1_scale = Vector3.ONE * 3.0
		"neon":
			poly.albedo_color = Color(0.06, 0.06, 0.08)
			paint.emission_enabled = true
			paint.emission = team.lightened(0.2)
			paint.emission_energy_multiplier = 1.4
		"gold":
			for m: StandardMaterial3D in [poly, mats.dark]:
				m.albedo_color = Color(1.0, 0.78, 0.32) if m == poly else Color(0.55, 0.4, 0.15)
				m.metallic = 1.0
				m.roughness = 0.22
		"prism":
			paint.emission_enabled = true
			paint.emission_energy_multiplier = 0.9
			paint.set_meta("prism", true)
