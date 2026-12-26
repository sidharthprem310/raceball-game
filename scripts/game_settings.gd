extends Node
## Global persisted settings, audio bus management, graphics/display applier,
## control rebinding storage, car configuration, performance upgrades,
## 3-slot save/load system, match stats, and achievements tracker.

signal settings_changed
signal car_config_changed
signal team_colors_changed
signal progress_changed(upgrade_points: int, xp: int)
signal mode_changed(mode_name: String)
signal achievement_unlocked(id: String, title: String, desc: String, reward_pts: int)

const CONFIG_PATH := "user://raceball_settings.cfg"
const SLOT_COUNT := 3

const DEFAULT_GRAPHICS := {
	"quality": 1, # 0=Low, 1=Medium (Balanced for normal specs), 2=High, 3=Ultra
	"glow": true,
	"shadows": true,
	"msaa": 0, # 0=Off, 1=2x, 2=4x
	"render_scale": 0.90,
	"fps_limit": 60, # 0=Unlimited, 30, 60, 120
}

const DEFAULT_AUDIO := {
	"master": 0.85,
	"sfx": 0.9,
	"engine": 0.65,
	"crowd": 0.8,
	"muted": false,
}

const RESOLUTION_PRESETS: Array[Dictionary] = [
	{"label": "Native / Auto", "size": Vector2i(0, 0)},
	{"label": "960 x 540 (Low Spec)", "size": Vector2i(960, 540)},
	{"label": "1024 x 576 (Compact)", "size": Vector2i(1024, 576)},
	{"label": "1280 x 720 (HD)", "size": Vector2i(1280, 720)},
	{"label": "1600 x 900 (HD+)", "size": Vector2i(1600, 900)},
	{"label": "1920 x 1080 (Full HD)", "size": Vector2i(1920, 1080)},
]

const TEAM_COLOR_PRESETS: Array[Dictionary] = [
	{"name": "BLUE", "color": Color(0.18, 0.54, 1.0)},
	{"name": "ORANGE", "color": Color(1.0, 0.48, 0.12)},
	{"name": "RED", "color": Color(0.95, 0.22, 0.26)},
	{"name": "EMERALD", "color": Color(0.16, 0.88, 0.45)},
	{"name": "PURPLE", "color": Color(0.62, 0.26, 0.98)},
	{"name": "GOLD", "color": Color(0.98, 0.80, 0.14)},
	{"name": "CYAN", "color": Color(0.12, 0.84, 1.0)},
	{"name": "PINK", "color": Color(1.0, 0.30, 0.72)},
]

const DEFAULT_DISPLAY := {
	"window_mode": 0, # 0=Windowed, 1=Borderless, 2=Fullscreen
	"resolution_idx": 3, # Default 1280x720
	"vsync": true,
	"show_fps": false,
	"fov": 74.0,
	"camera_shake": true,
}

const DEFAULT_CONTROLS := {
	"touch_mode": 0, # 0=Auto, 1=Always On, 2=Off
	"steer_sensitivity": 1.10,
	"camera_sensitivity": 1.0,
	"air_sensitivity": 1.05,
	"deadzone": 0.14,
}

const DEFAULT_CAR := {
	"body_color": Color(0.14, 0.48, 0.98),
	"accent_color": Color(0.08, 0.16, 0.30),
	"rim_color": Color(0.75, 0.88, 1.0),
	"underglow_enabled": true,
	"underglow_color": Color(0.20, 0.78, 1.0),
	"spoiler_style": 1, # 0=None, 1=Street, 2=GT Wing, 3=Aero Twin
	"wheel_scale": 1.0,
	"susp_stiffness": 1.0,
	"ride_height": 0.0,
	"steer_tuning": 1.0,
	"grip_tuning": 1.0,
	"jump_tuning": 1.0,
	"upg_engine": 1,
	"upg_boost": 1,
	"upg_handling": 1,
	"upg_bumper": 1,
	"upg_air": 1,
}

const DEFAULT_STATS := {
	"goals_total": 0,
	"wins_total": 0,
	"pro_wins": 0,
	"hits_total": 0,
	"max_shot_kmh": 0.0,
	"boost_pads_collected": 0,
	"dodges_total": 0,
	"supersonic_reached": 0,
	"matches_played": 0,
	"tutorial_done": 0,
}

const REBINDABLE_ACTIONS: Array[String] = [
	"throttle",
	"reverse",
	"steer_left",
	"steer_right",
	"jump",
	"boost",
	"handbrake",
	"ball_cam_toggle",
	"reset_match",
]

const ACHIEVEMENTS: Array[Dictionary] = [
	{"id": "first_touch", "title": "First Touch", "desc": "Hit the ball for the first time.", "stat": "hits_total", "target": 1, "reward_pts": 1},
	{"id": "first_goal", "title": "First Goal", "desc": "Score your first goal.", "stat": "goals_total", "target": 1, "reward_pts": 1},
	{"id": "sharpshooter", "title": "Sharpshooter", "desc": "Score 5 career goals.", "stat": "goals_total", "target": 5, "reward_pts": 2},
	{"id": "hat_trick", "title": "Hat Trick", "desc": "Score 3 goals in a single match.", "stat": "match_goals", "target": 3, "reward_pts": 2},
	{"id": "power_striker", "title": "Power Striker", "desc": "Hit the ball at 100+ KM/H.", "stat": "max_shot_kmh", "target": 100, "reward_pts": 2},
	{"id": "rocket_boost", "title": "Supersonic!", "desc": "Reach Supersonic speed while boosting.", "stat": "supersonic_reached", "target": 1, "reward_pts": 1},
	{"id": "airborne", "title": "Airborne Acrobat", "desc": "Perform 3 double-jump dodge flips.", "stat": "dodges_total", "target": 3, "reward_pts": 1},
	{"id": "first_win", "title": "First Victory", "desc": "Win a match against the AI.", "stat": "wins_total", "target": 1, "reward_pts": 2},
	{"id": "pro_champ", "title": "Pro Champion", "desc": "Defeat the Pro difficulty AI.", "stat": "pro_wins", "target": 1, "reward_pts": 3},
	{"id": "tuner", "title": "Pit Crew Tuner", "desc": "Upgrade any car stat to Tier 3.", "stat": "max_upgrade", "target": 3, "reward_pts": 1},
	{"id": "maxed_out", "title": "Fully Maxed", "desc": "Upgrade any car stat to Tier 5.", "stat": "max_upgrade", "target": 5, "reward_pts": 3},
	{"id": "collector", "title": "Boost Collector", "desc": "Pick up 10 boost pads.", "stat": "boost_pads_collected", "target": 10, "reward_pts": 1},
	{"id": "graduate", "title": "Academy Graduate", "desc": "Complete the Practice Tutorial.", "stat": "tutorial_done", "target": 1, "reward_pts": 2},
]

var graphics: Dictionary = DEFAULT_GRAPHICS.duplicate(true)
var audio: Dictionary = DEFAULT_AUDIO.duplicate(true)
var display: Dictionary = DEFAULT_DISPLAY.duplicate(true)
var controls: Dictionary = DEFAULT_CONTROLS.duplicate(true)
var car_config: Dictionary = DEFAULT_CAR.duplicate(true)
var stats: Dictionary = DEFAULT_STATS.duplicate(true)
var unlocked_achievements: Dictionary = {}

var upgrade_points: int = 8
var total_xp: int = 0
var match_goals_blue: int = 0

var game_mode: String = "vs_ai" # "free_play", "vs_ai", "local_2p", "lan"
var ai_difficulty: int = 1 # 0=Easy, 1=Normal, 2=Pro
var tutorial_mode: bool = false

var team_a_idx: int = 0 # Blue by default (Player / Home side)
var team_b_idx: int = 1 # Orange by default (Opponent / Away side)

var team_a_name: String:
	get: return str(TEAM_COLOR_PRESETS[clampi(team_a_idx, 0, TEAM_COLOR_PRESETS.size() - 1)]["name"])
var team_a_color: Color:
	get: return TEAM_COLOR_PRESETS[clampi(team_a_idx, 0, TEAM_COLOR_PRESETS.size() - 1)]["color"]
var team_b_name: String:
	get: return str(TEAM_COLOR_PRESETS[clampi(team_b_idx, 0, TEAM_COLOR_PRESETS.size() - 1)]["name"])
var team_b_color: Color:
	get: return TEAM_COLOR_PRESETS[clampi(team_b_idx, 0, TEAM_COLOR_PRESETS.size() - 1)]["color"]

var _default_input_events: Dictionary = {}


func _ready() -> void:
	_capture_default_bindings()
	_ensure_extra_actions()
	load_all()
	apply_graphics()
	apply_display()
	apply_audio()


func _capture_default_bindings() -> void:
	for action_name: String in REBINDABLE_ACTIONS:
		if InputMap.has_action(action_name):
			var events_copy: Array[InputEvent] = []
			for ev: InputEvent in InputMap.action_get_events(action_name):
				events_copy.append(ev.duplicate())
			_default_input_events[action_name] = events_copy


func _ensure_extra_actions() -> void:
	if not InputMap.has_action("pause_menu"):
		InputMap.add_action("pause_menu", 0.2)
		var esc := InputEventKey.new()
		esc.keycode = KEY_ESCAPE
		InputMap.action_add_event("pause_menu", esc)
		var start_btn := InputEventJoypadButton.new()
		start_btn.button_index = JOY_BUTTON_START
		InputMap.action_add_event("pause_menu", start_btn)

	var p2_defs: Dictionary = {
		"p2_throttle": KEY_UP,
		"p2_reverse": KEY_DOWN,
		"p2_steer_left": KEY_LEFT,
		"p2_steer_right": KEY_RIGHT,
		"p2_jump": KEY_ENTER,
		"p2_boost": KEY_SLASH,
		"p2_handbrake": KEY_PERIOD,
	}
	for act_name: String in p2_defs.keys():
		if not InputMap.has_action(act_name):
			InputMap.add_action(act_name, 0.2)
			var k := InputEventKey.new()
			k.keycode = int(p2_defs[act_name]) as Key
			InputMap.action_add_event(act_name, k)


func set_game_mode(new_mode: String, difficulty: int = -1, enable_tutorial: bool = false) -> void:
	game_mode = new_mode
	tutorial_mode = enable_tutorial
	if difficulty >= 0:
		ai_difficulty = clampi(difficulty, 0, 2)
	mode_changed.emit(game_mode)


func add_xp(amount: int, points_bonus: int = 0) -> void:
	total_xp += amount
	upgrade_points += points_bonus
	progress_changed.emit(upgrade_points, total_xp)
	save_all()


func record_stat(stat_name: String, delta_amount: float = 1.0, is_max_value: bool = false) -> void:
	if is_max_value:
		var cur: float = float(stats.get(stat_name, 0.0))
		if delta_amount > cur:
			stats[stat_name] = delta_amount
	else:
		stats[stat_name] = float(stats.get(stat_name, 0.0)) + delta_amount
	check_achievements()
	save_all()


func get_stat_progress_value(stat_name: String) -> float:
	if stat_name == "match_goals":
		return float(match_goals_blue)
	if stat_name == "max_upgrade":
		var best: int = 1
		for k: String in ["upg_engine", "upg_boost", "upg_handling", "upg_bumper", "upg_air"]:
			best = maxi(best, int(car_config.get(k, 1)))
		return float(best)
	return float(stats.get(stat_name, 0.0))


func check_achievements() -> void:
	var changed: bool = false
	for ach: Dictionary in ACHIEVEMENTS:
		var aid: String = str(ach["id"])
		if bool(unlocked_achievements.get(aid, false)):
			continue
		var val: float = get_stat_progress_value(str(ach["stat"]))
		var target: float = float(ach["target"])
		if val >= target:
			unlocked_achievements[aid] = true
			var pts: int = int(ach["reward_pts"])
			upgrade_points += pts
			total_xp += pts * 50
			changed = true
			achievement_unlocked.emit(aid, str(ach["title"]), str(ach["desc"]), pts)
	if changed:
		progress_changed.emit(upgrade_points, total_xp)
		save_all()


func get_unlocked_achievement_count() -> int:
	var c: int = 0
	for k: String in unlocked_achievements.keys():
		if bool(unlocked_achievements[k]):
			c += 1
	return c


func get_upgrade_cost(current_level: int) -> int:
	return clampi(current_level, 1, 5)


func buy_upgrade(key: String) -> bool:
	var lvl: int = int(car_config.get(key, 1))
	if lvl >= 5:
		return false
	var cost: int = get_upgrade_cost(lvl)
	if upgrade_points < cost:
		return false
	upgrade_points -= cost
	car_config[key] = lvl + 1
	progress_changed.emit(upgrade_points, total_xp)
	car_config_changed.emit()
	check_achievements()
	save_all()
	return true


func reset_upgrades() -> void:
	var refunded: int = 0
	for k: String in ["upg_engine", "upg_boost", "upg_handling", "upg_bumper", "upg_air"]:
		var lvl: int = int(car_config.get(k, 1))
		for step in range(1, lvl):
			refunded += step
		car_config[k] = 1
	upgrade_points += refunded
	progress_changed.emit(upgrade_points, total_xp)
	car_config_changed.emit()
	save_all()


func apply_graphics() -> void:
	var vp := get_viewport()
	if vp != null:
		var msaa_idx: int = clampi(int(graphics.get("msaa", 1)), 0, 2)
		match msaa_idx:
			0:
				vp.msaa_3d = Viewport.MSAA_DISABLED
			1:
				vp.msaa_3d = Viewport.MSAA_2X
			2:
				vp.msaa_3d = Viewport.MSAA_4X
		vp.scaling_3d_scale = clampf(float(graphics.get("render_scale", 1.0)), 0.5, 1.0)
	Engine.max_fps = int(graphics.get("fps_limit", 0))
	settings_changed.emit()


func set_team_colors(a_idx: int, b_idx: int) -> void:
	team_a_idx = clampi(a_idx, 0, TEAM_COLOR_PRESETS.size() - 1)
	team_b_idx = clampi(b_idx, 0, TEAM_COLOR_PRESETS.size() - 1)
	if team_a_idx == team_b_idx:
		team_b_idx = (team_a_idx + 1) % TEAM_COLOR_PRESETS.size()
	team_colors_changed.emit()
	car_config_changed.emit()
	save_all()


func apply_display() -> void:
	var mode_idx: int = clampi(int(display.get("window_mode", 0)), 0, 2)
	if not OS.has_feature("mobile"):
		match mode_idx:
			0:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
				var res_idx: int = clampi(int(display.get("resolution_idx", 3)), 0, RESOLUTION_PRESETS.size() - 1)
				var target_sz: Vector2i = RESOLUTION_PRESETS[res_idx]["size"]
				if target_sz.x > 0 and target_sz.y > 0:
					DisplayServer.window_set_size(target_sz)
					var screen_sz: Vector2i = DisplayServer.screen_get_size()
					DisplayServer.window_set_position(Vector2i(int((screen_sz.x - target_sz.x) * 0.5), int((screen_sz.y - target_sz.y) * 0.5)))
			1:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			2:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	var vsync_on: bool = bool(display.get("vsync", true))
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync_on else DisplayServer.VSYNC_DISABLED
	)
	settings_changed.emit()


func apply_audio() -> void:
	var master_idx: int = AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		var muted: bool = bool(audio.get("muted", false))
		AudioServer.set_bus_mute(master_idx, muted)
		var master_lin: float = clampf(float(audio.get("master", 0.85)), 0.0, 1.0)
		AudioServer.set_bus_volume_db(master_idx, linear_to_db(maxf(master_lin, 0.0001)))
	settings_changed.emit()


func get_bus_gain(channel: String) -> float:
	if bool(audio.get("muted", false)):
		return 0.0
	return clampf(float(audio.get(channel, 0.8)), 0.0, 1.0)


func rebind_action_event(action_name: String, new_event: InputEvent) -> void:
	if not InputMap.has_action(action_name):
		return
	var is_key := new_event is InputEventKey
	var is_joy := new_event is InputEventJoypadButton or new_event is InputEventJoypadMotion
	var keep: Array[InputEvent] = []
	for ev: InputEvent in InputMap.action_get_events(action_name):
		if is_key and ev is InputEventKey:
			continue
		if is_joy and (ev is InputEventJoypadButton or ev is InputEventJoypadMotion):
			continue
		keep.append(ev)
	InputMap.action_erase_events(action_name)
	for ev: InputEvent in keep:
		InputMap.action_add_event(action_name, ev)
	InputMap.action_add_event(action_name, new_event)
	save_all()
	settings_changed.emit()


func reset_controls_to_default() -> void:
	for action_name: String in _default_input_events.keys():
		if not InputMap.has_action(action_name):
			continue
		InputMap.action_erase_events(action_name)
		var events_arr: Array = _default_input_events[action_name]
		for ev: InputEvent in events_arr:
			InputMap.action_add_event(action_name, ev.duplicate())
	controls = DEFAULT_CONTROLS.duplicate(true)
	save_all()
	settings_changed.emit()


func get_action_binding_text(action_name: String) -> String:
	if not InputMap.has_action(action_name):
		return "-"
	var parts: Array[String] = []
	for ev: InputEvent in InputMap.action_get_events(action_name):
		if ev is InputEventKey:
			var k := ev as InputEventKey
			parts.append(OS.get_keycode_string(k.keycode))
		elif ev is InputEventJoypadButton:
			var jb := ev as InputEventJoypadButton
			parts.append("Pad B%d" % jb.button_index)
		elif ev is InputEventJoypadMotion:
			var jm := ev as InputEventJoypadMotion
			parts.append("Axis %d%s" % [jm.axis, "+" if jm.axis_value >= 0.0 else "-"])
	if parts.is_empty():
		return "Unbound"
	return " / ".join(parts.slice(0, 3))


func apply_quality_preset(preset: int) -> void:
	graphics["quality"] = clampi(preset, 0, 3)
	match preset:
		0:
			graphics["glow"] = false
			graphics["shadows"] = false
			graphics["msaa"] = 0
			graphics["render_scale"] = 0.75
		1:
			graphics["glow"] = true
			graphics["shadows"] = true
			graphics["msaa"] = 0
			graphics["render_scale"] = 0.9
		2:
			graphics["glow"] = true
			graphics["shadows"] = true
			graphics["msaa"] = 1
			graphics["render_scale"] = 1.0
		3:
			graphics["glow"] = true
			graphics["shadows"] = true
			graphics["msaa"] = 2
			graphics["render_scale"] = 1.0
	apply_graphics()
	save_all()


# --- Auto-Save (settings + latest progress) ---
func _write_config_to(path: String, include_timestamp: bool = false) -> void:
	var cfg := ConfigFile.new()
	for k: String in graphics.keys():
		cfg.set_value("graphics", k, graphics[k])
	for k: String in audio.keys():
		cfg.set_value("audio", k, audio[k])
	for k: String in display.keys():
		cfg.set_value("display", k, display[k])
	for k: String in controls.keys():
		cfg.set_value("controls", k, controls[k])
	for k: String in car_config.keys():
		cfg.set_value("car", k, car_config[k])
	for k: String in stats.keys():
		cfg.set_value("stats", k, stats[k])
	for k: String in unlocked_achievements.keys():
		cfg.set_value("achievements", k, unlocked_achievements[k])
	cfg.set_value("progress", "upgrade_points", upgrade_points)
	cfg.set_value("progress", "total_xp", total_xp)
	cfg.set_value("mode", "game_mode", game_mode)
	cfg.set_value("mode", "ai_difficulty", ai_difficulty)
	cfg.set_value("teams", "team_a_idx", team_a_idx)
	cfg.set_value("teams", "team_b_idx", team_b_idx)
	if include_timestamp:
		var dt: Dictionary = Time.get_datetime_dict_from_system()
		var stamp: String = "%04d-%02d-%02d %02d:%02d" % [
			int(dt["year"]), int(dt["month"]), int(dt["day"]),
			int(dt["hour"]), int(dt["minute"])
		]
		cfg.set_value("meta", "saved_at", stamp)
	cfg.save(path)


func _read_config_from(path: String) -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return false
	for k: String in graphics.keys():
		graphics[k] = cfg.get_value("graphics", k, graphics[k])
	for k: String in audio.keys():
		audio[k] = cfg.get_value("audio", k, audio[k])
	for k: String in display.keys():
		display[k] = cfg.get_value("display", k, display[k])
	for k: String in controls.keys():
		controls[k] = cfg.get_value("controls", k, controls[k])
	for k: String in car_config.keys():
		car_config[k] = cfg.get_value("car", k, car_config[k])
	for k: String in stats.keys():
		stats[k] = cfg.get_value("stats", k, stats[k])
	unlocked_achievements.clear()
	if cfg.has_section("achievements"):
		for k: String in cfg.get_section_keys("achievements"):
			unlocked_achievements[k] = bool(cfg.get_value("achievements", k, false))
	upgrade_points = int(cfg.get_value("progress", "upgrade_points", upgrade_points))
	total_xp = int(cfg.get_value("progress", "total_xp", total_xp))
	game_mode = str(cfg.get_value("mode", "game_mode", game_mode))
	ai_difficulty = int(cfg.get_value("mode", "ai_difficulty", ai_difficulty))
	team_a_idx = clampi(int(cfg.get_value("teams", "team_a_idx", team_a_idx)), 0, TEAM_COLOR_PRESETS.size() - 1)
	team_b_idx = clampi(int(cfg.get_value("teams", "team_b_idx", team_b_idx)), 0, TEAM_COLOR_PRESETS.size() - 1)
	return true


func save_all() -> void:
	_write_config_to(CONFIG_PATH, false)


func load_all() -> void:
	_read_config_from(CONFIG_PATH)


# --- 3-Slot Manual Save / Retrieve System ---
func _slot_path(slot: int) -> String:
	return "user://raceball_slot_%d.cfg" % clampi(slot, 1, SLOT_COUNT)


func save_to_slot(slot: int) -> bool:
	_write_config_to(_slot_path(slot), true)
	return true


func load_from_slot(slot: int) -> bool:
	var ok: bool = _read_config_from(_slot_path(slot))
	if ok:
		apply_graphics()
		apply_display()
		apply_audio()
		car_config_changed.emit()
		progress_changed.emit(upgrade_points, total_xp)
		save_all()
	return ok


func delete_slot(slot: int) -> bool:
	var p: String = _slot_path(slot)
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
		return true
	return false


func get_slot_summary(slot: int) -> String:
	var p: String = _slot_path(slot)
	var cfg := ConfigFile.new()
	if cfg.load(p) != OK:
		return "Empty Slot"
	var stamp: String = str(cfg.get_value("meta", "saved_at", "Unknown date"))
	var xp: int = int(cfg.get_value("progress", "total_xp", 0))
	var pts: int = int(cfg.get_value("progress", "upgrade_points", 0))
	var goals: int = int(cfg.get_value("stats", "goals_total", 0))
	var wins: int = int(cfg.get_value("stats", "wins_total", 0))
	return "Saved %s  |  XP: %d  |  Pts: %d  |  Goals: %d  |  Wins: %d" % [stamp, xp, pts, goals, wins]
