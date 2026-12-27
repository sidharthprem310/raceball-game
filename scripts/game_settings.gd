extends Node
## Global persisted settings, audio bus management, graphics/display applier,
## control rebinding storage, car configuration, performance upgrades,
## 3-slot save/load system, match stats, and achievements tracker.

signal settings_changed
signal car_config_changed
signal team_colors_changed
signal progress_changed(upgrade_points: int, xp: int)
signal mode_changed(mode_name: String)
signal achievement_unlocked(id: String, title: String, desc: String, reward_pts: int, player_name: String)
signal profiles_changed

const CONFIG_PATH := "user://raceball_settings.cfg"
const PROFILES_DIR := "user://profiles"
const APP_VERSION := "v1.3.0"
const SLOT_COUNT := 3

const TEAM_SIZE_OPTIONS: Array[int] = [1, 2, 3, 5, 7]
const FIELD_MODE_LABELS: Array[String] = [
	"Auto (Match Team Size)",
	"Compact (1v1 / 2v2)",
	"Standard (3v3)",
	"Large (5v5)",
	"Grand Stadium (7v7)",
]
const STADIUM_THEMES: Array[String] = [
	"Night Stadium",
	"Sunny Day",
	"Golden Sunset",
	"Night Rain",
	"Neon Cyber Arena",
	"Desert Dome",
]
const CAR_BODY_STYLES: Array[String] = [
	"Sports (Default)",
	"Muscle GT",
	"Hypercar",
	"Power Truck",
]
const CAR_DECALS: Array[String] = [
	"None",
	"Racing Stripes",
	"Flame Hood",
	"Cyber Lines",
]
const GOAL_EXPLOSIONS: Array[String] = [
	"Team Nova",
	"Golden Confetti",
	"Cyber Shockwave",
	"Plasma Ring",
]
const BOOST_TRAILS: Array[String] = [
	"Plasma Orange",
	"Blue Ion",
	"Emerald Nitro",
	"Solar Gold",
	"Cyber Magenta",
]
const QUICK_CHATS: Array[String] = [
	"I got it!",
	"Pass left!",
	"Defending!",
	"Nice shot!",
	"Need boost!",
	"Great pass!",
]
const CROWD_DENSITY_LABELS: Array[String] = [
	"Low (Mobile Fast)",
	"Normal",
	"Packed",
	"Championship",
]
const PLAYER_ROLE_LABELS: Array[String] = [
	"Defend (GK / Back)",
	"Pass (Midfield)",
	"Shoot (Striker)",
]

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
	"body_style": 0, # 0=Sports, 1=Muscle, 2=Hypercar, 3=Truck
	"decal_style": 0, # 0=None, 1=Stripes, 2=Flames, 3=Cyber
	"goal_explosion": 0, # 0=Nova, 1=Confetti, 2=Shockwave, 3=Plasma Ring
	"boost_trail": 0, # 0=Orange, 1=Blue Ion, 2=Emerald, 3=Gold, 4=Magenta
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
var match_goals_orange: int = 0

var active_profile_p1: String = "player_1"
var active_profile_p2: String = "player_2"
var profiles: Dictionary = {} # profile_id -> Dictionary {id, name, xp, upgrade_points, stats, unlocked_achievements, car_config}

var game_mode: String = "vs_ai" # "free_play", "vs_ai", "local_2p", "lan"
var ai_difficulty: int = 1 # 0=Easy, 1=Normal, 2=Pro
var tutorial_mode: bool = false

# Scalable PvP & Single-Player Match Settings
var mp_team_size: int = 1 # 1, 2, 3, 5, 7 (players per side)
var mp_field_mode: int = 0 # 0=Auto, 1=Compact, 2=Standard, 3=Large, 4=Grand Stadium
var mp_crowd_density: int = 1 # 0=Low, 1=Normal, 2=Packed, 3=Championship
var mp_player_role: int = 2 # 0=Defend, 1=Pass, 2=Shoot
var stadium_theme: int = 0 # 0..5 matching STADIUM_THEMES
var spectate_mode: bool = false
var spectate_invisible: bool = false
var spectate_target_name: String = ""
var spectate_target_uid: String = ""
var tournament_active: bool = false
var tournament_round: int = 0 # 0=QF, 1=SF, 2=Final, 3=Champion
var tournament_teams: Array[String] = []
var tournament_winners: Array[String] = []
var tournament_trophies: int = 0

# Connected Friends (stores ONLY public card: code, name, level, xp)
var connected_friends: Array[Dictionary] = []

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
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PROFILES_DIR))
	load_all()
	_ensure_default_profiles()
	_sync_active_p1_into_live()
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

	# FPP / TPP camera perspective toggle (V key or Gamepad R3 / Right Stick Press)
	if not InputMap.has_action("camera_view_toggle"):
		InputMap.add_action("camera_view_toggle", 0.2)
		var vk := InputEventKey.new()
		vk.keycode = KEY_V
		InputMap.action_add_event("camera_view_toggle", vk)
		var r3 := InputEventJoypadButton.new()
		r3.button_index = JOY_BUTTON_RIGHT_STICK
		InputMap.action_add_event("camera_view_toggle", r3)

	# Manual camera recenter (N key)
	if not InputMap.has_action("camera_recenter"):
		InputMap.add_action("camera_recenter", 0.2)
		var nk := InputEventKey.new()
		nk.keycode = KEY_N
		InputMap.action_add_event("camera_recenter", nk)

	# Manual camera look (Keyboard I/J/K/L + Gamepad Right Stick Axis 2/3)
	var cam_keys: Dictionary = {
		"cam_look_left": KEY_J,
		"cam_look_right": KEY_L,
		"cam_look_up": KEY_I,
		"cam_look_down": KEY_K,
	}
	var cam_axes: Dictionary = {
		"cam_look_left": [JOY_AXIS_RIGHT_X, -1.0],
		"cam_look_right": [JOY_AXIS_RIGHT_X, 1.0],
		"cam_look_up": [JOY_AXIS_RIGHT_Y, -1.0],
		"cam_look_down": [JOY_AXIS_RIGHT_Y, 1.0],
	}
	for act_name: String in cam_keys.keys():
		if not InputMap.has_action(act_name):
			InputMap.add_action(act_name, 0.15)
			var ck := InputEventKey.new()
			ck.keycode = int(cam_keys[act_name]) as Key
			InputMap.action_add_event(act_name, ck)
			var ax_info: Array = cam_axes[act_name]
			var jm := InputEventJoypadMotion.new()
			jm.axis = int(ax_info[0]) as JoyAxis
			jm.axis_value = float(ax_info[1])
			InputMap.action_add_event(act_name, jm)


func set_game_mode(new_mode: String, difficulty: int = -1, enable_tutorial: bool = false) -> void:
	game_mode = new_mode
	tutorial_mode = enable_tutorial
	if difficulty >= 0:
		ai_difficulty = clampi(difficulty, 0, 2)
	mode_changed.emit(game_mode)


# --- Per-Player Profiles (Separate Scores, XP, Upgrades & Achievements) ---
func _profile_path(profile_id: String) -> String:
	# Strictly sanitize profile ID to prevent path traversal (../, /, \)
	var rx := RegEx.new()
	rx.compile("[^a-zA-Z0-9_-]")
	var safe_id: String = rx.sub(profile_id, "", true)
	if safe_id.is_empty():
		safe_id = "player_1"
	return "%s/%s.cfg" % [PROFILES_DIR, safe_id]


func _ensure_default_profiles() -> void:
	_load_all_profiles_from_disk()
	if not profiles.has("player_1"):
		# Neutral default profile — never hardcode a personal developer name!
		profiles["player_1"] = {
			"id": "player_1",
			"name": "Guest",
			"xp": 0,
			"upgrade_points": 8,
			"stats": DEFAULT_STATS.duplicate(true),
			"unlocked_achievements": {},
			"car_config": DEFAULT_CAR.duplicate(true),
		}
		_save_profile("player_1")
	if not profiles.has("player_2"):
		profiles["player_2"] = {
			"id": "player_2",
			"name": "Player 2",
			"xp": 0,
			"upgrade_points": 8,
			"stats": DEFAULT_STATS.duplicate(true),
			"unlocked_achievements": {},
			"car_config": DEFAULT_CAR.duplicate(true),
		}
		_save_profile("player_2")
	if not profiles.has(active_profile_p1):
		active_profile_p1 = "player_1"
	if not profiles.has(active_profile_p2):
		active_profile_p2 = "player_2" if profiles.has("player_2") else active_profile_p1


func get_active_display_name() -> String:
	if FirebaseAuth.is_signed_in:
		return FirebaseAuth.display_name if not FirebaseAuth.display_name.is_empty() else "Player"
	if FirebaseAuth.is_guest_mode:
		return "Guest"
	return "Not Signed In"


func reset_live_to_guest() -> void:
	total_xp = 0
	upgrade_points = 8
	stats = DEFAULT_STATS.duplicate(true)
	unlocked_achievements = {}
	car_config = DEFAULT_CAR.duplicate(true)
	car_config_changed.emit()
	progress_changed.emit(upgrade_points, total_xp)
	profiles_changed.emit()


func apply_cloud_profile(p: Dictionary) -> void:
	var cloud_xp: int = maxi(0, int(p.get("xp", 0)))
	var cloud_pts: int = clampi(int(p.get("upgrade_points", p.get("upgradePoints", 8))), 0, 5000)
	var cloud_stats: Dictionary = DEFAULT_STATS.duplicate(true)
	if p.get("stats") is Dictionary:
		var s_in: Dictionary = p["stats"]
		for k: String in cloud_stats.keys():
			if s_in.has(k):
				cloud_stats[k] = s_in[k]
	var cloud_ach: Dictionary = {}
	var ach_raw: Variant = p.get("unlockedAchievements", p.get("unlocked_achievements", {}))
	if ach_raw is Dictionary:
		for k: String in (ach_raw as Dictionary).keys():
			cloud_ach[k] = bool((ach_raw as Dictionary)[k])
	var cloud_car: Dictionary = DEFAULT_CAR.duplicate(true)
	var car_raw: Variant = p.get("carConfig", p.get("car_config", {}))
	if car_raw is Dictionary:
		cloud_car = FirebaseAuth.deserialize_car_config(car_raw as Dictionary)

	total_xp = cloud_xp
	upgrade_points = cloud_pts
	stats = cloud_stats
	unlocked_achievements = cloud_ach
	car_config = cloud_car
	car_config_changed.emit()
	progress_changed.emit(upgrade_points, total_xp)
	profiles_changed.emit()


func _sync_active_p1_into_live() -> void:
	if not profiles.has(active_profile_p1):
		return
	var p: Dictionary = profiles[active_profile_p1]
	total_xp = int(p.get("xp", 0))
	upgrade_points = int(p.get("upgrade_points", 8))
	stats = (p.get("stats", DEFAULT_STATS) as Dictionary).duplicate(true)
	unlocked_achievements = (p.get("unlocked_achievements", {}) as Dictionary).duplicate(true)
	car_config = (p.get("car_config", DEFAULT_CAR) as Dictionary).duplicate(true)


func _commit_live_into_active_p1() -> void:
	if not profiles.has(active_profile_p1):
		return
	var p: Dictionary = profiles[active_profile_p1]
	p["xp"] = total_xp
	p["upgrade_points"] = upgrade_points
	p["stats"] = stats.duplicate(true)
	p["unlocked_achievements"] = unlocked_achievements.duplicate(true)
	p["car_config"] = car_config.duplicate(true)
	_save_profile(active_profile_p1)


func _save_profile(profile_id: String) -> void:
	if not profiles.has(profile_id):
		return
	var p: Dictionary = profiles[profile_id]
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "id", str(p.get("id", profile_id)))
	cfg.set_value("profile", "name", str(p.get("name", "Player")))
	cfg.set_value("profile", "xp", int(p.get("xp", 0)))
	cfg.set_value("profile", "upgrade_points", int(p.get("upgrade_points", 8)))
	var p_stats: Dictionary = p.get("stats", DEFAULT_STATS)
	for k: String in p_stats.keys():
		cfg.set_value("stats", k, p_stats[k])
	var p_ach: Dictionary = p.get("unlocked_achievements", {})
	for k: String in p_ach.keys():
		cfg.set_value("achievements", k, p_ach[k])
	var p_car: Dictionary = p.get("car_config", DEFAULT_CAR)
	for k: String in p_car.keys():
		cfg.set_value("car", k, p_car[k])
	cfg.save(_profile_path(profile_id))


func _load_all_profiles_from_disk() -> void:
	profiles.clear()
	var dir := DirAccess.open(PROFILES_DIR)
	if dir == null:
		return
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and fname.ends_with(".cfg"):
			var cfg := ConfigFile.new()
			if cfg.load("%s/%s" % [PROFILES_DIR, fname]) == OK:
				var pid: String = str(cfg.get_value("profile", "id", fname.trim_suffix(".cfg")))
				var p_stats: Dictionary = DEFAULT_STATS.duplicate(true)
				if cfg.has_section("stats"):
					for k: String in cfg.get_section_keys("stats"):
						p_stats[k] = cfg.get_value("stats", k, p_stats.get(k, 0))
				var p_ach: Dictionary = {}
				if cfg.has_section("achievements"):
					for k: String in cfg.get_section_keys("achievements"):
						p_ach[k] = bool(cfg.get_value("achievements", k, false))
				var p_car: Dictionary = DEFAULT_CAR.duplicate(true)
				if cfg.has_section("car"):
					for k: String in cfg.get_section_keys("car"):
						p_car[k] = cfg.get_value("car", k, p_car.get(k, null))
				profiles[pid] = {
					"id": pid,
					"name": str(cfg.get_value("profile", "name", pid)),
					"xp": int(cfg.get_value("profile", "xp", 0)),
					"upgrade_points": int(cfg.get_value("profile", "upgrade_points", 8)),
					"stats": p_stats,
					"unlocked_achievements": p_ach,
					"car_config": p_car,
				}
		fname = dir.get_next()
	dir.list_dir_end()


func get_profile_list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for pid: String in profiles.keys():
		out.append(profiles[pid])
	return out


func get_profile_name(profile_id: String) -> String:
	if profiles.has(profile_id):
		return str(profiles[profile_id].get("name", "Player"))
	return "Player"


func get_profile_achievement_count(profile_id: String) -> int:
	if not profiles.has(profile_id):
		return 0
	var ach: Dictionary = profiles[profile_id].get("unlocked_achievements", {})
	var c: int = 0
	for k: String in ach.keys():
		if bool(ach[k]):
			c += 1
	return c


func create_profile(display_name: String) -> String:
	var clean: String = display_name.strip_edges().left(20)
	if clean.is_empty():
		clean = "Player %d" % (profiles.size() + 1)
	var slug: String = "p_%d_%d" % [Time.get_unix_time_from_system(), randi() % 999]
	profiles[slug] = {
		"id": slug,
		"name": clean,
		"xp": 0,
		"upgrade_points": 8,
		"stats": DEFAULT_STATS.duplicate(true),
		"unlocked_achievements": {},
		"car_config": DEFAULT_CAR.duplicate(true),
	}
	_save_profile(slug)
	profiles_changed.emit()
	return slug


func clear_local_profiles() -> void:
	for pid: String in profiles.keys():
		var p: String = _profile_path(pid)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	profiles.clear()
	active_profile_p1 = "player_1"
	active_profile_p2 = "player_2"
	_ensure_default_profiles()
	_sync_active_p1_into_live()
	save_all()
	car_config_changed.emit()
	progress_changed.emit(upgrade_points, total_xp)
	profiles_changed.emit()


func delete_profile(profile_id: String) -> bool:
	if profiles.size() <= 1 or not profiles.has(profile_id):
		return false
	profiles.erase(profile_id)
	var p: String = _profile_path(profile_id)
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var first_id: String = str(profiles.keys()[0])
	if active_profile_p1 == profile_id:
		active_profile_p1 = first_id
		_sync_active_p1_into_live()
		car_config_changed.emit()
		progress_changed.emit(upgrade_points, total_xp)
	if active_profile_p2 == profile_id:
		active_profile_p2 = first_id
	save_all()
	profiles_changed.emit()
	return true


func select_p1_profile(profile_id: String) -> void:
	if not profiles.has(profile_id):
		return
	_commit_live_into_active_p1()
	active_profile_p1 = profile_id
	_sync_active_p1_into_live()
	save_all()
	car_config_changed.emit()
	progress_changed.emit(upgrade_points, total_xp)
	profiles_changed.emit()


func select_p2_profile(profile_id: String) -> void:
	if not profiles.has(profile_id):
		return
	active_profile_p2 = profile_id
	save_all()
	profiles_changed.emit()


func add_xp_for_slot(slot: String, amount: int, points_bonus: int = 0) -> void:
	var pid: String = active_profile_p1 if slot == "p1" else active_profile_p2
	if not profiles.has(pid):
		return
	if pid == active_profile_p1:
		total_xp += amount
		upgrade_points += points_bonus
		_commit_live_into_active_p1()
		progress_changed.emit(upgrade_points, total_xp)
	else:
		var p: Dictionary = profiles[pid]
		p["xp"] = int(p.get("xp", 0)) + amount
		p["upgrade_points"] = int(p.get("upgrade_points", 0)) + points_bonus
		_save_profile(pid)
	profiles_changed.emit()
	save_all()


func record_stat_for_slot(slot: String, stat_name: String, delta_amount: float = 1.0, is_max_value: bool = false) -> void:
	var pid: String = active_profile_p1 if slot == "p1" else active_profile_p2
	if not profiles.has(pid):
		return
	if pid == active_profile_p1:
		record_stat(stat_name, delta_amount, is_max_value)
		return
	var p: Dictionary = profiles[pid]
	var p_stats: Dictionary = p["stats"]
	if is_max_value:
		if delta_amount > float(p_stats.get(stat_name, 0.0)):
			p_stats[stat_name] = delta_amount
	else:
		p_stats[stat_name] = float(p_stats.get(stat_name, 0.0)) + delta_amount
	_check_achievements_for_profile(pid)
	_save_profile(pid)
	profiles_changed.emit()


func _check_achievements_for_profile(pid: String) -> void:
	if not profiles.has(pid):
		return
	var p: Dictionary = profiles[pid]
	var p_stats: Dictionary = p["stats"]
	var p_ach: Dictionary = p["unlocked_achievements"]
	var p_car: Dictionary = p["car_config"]
	var p_name: String = str(p.get("name", "Player"))
	var changed: bool = false
	for ach: Dictionary in ACHIEVEMENTS:
		var aid: String = str(ach["id"])
		if bool(p_ach.get(aid, false)):
			continue
		var sname: String = str(ach["stat"])
		var val: float = 0.0
		if sname == "match_goals":
			val = float(match_goals_blue if pid == active_profile_p1 else match_goals_orange)
		elif sname == "max_upgrade":
			var best: int = 1
			for k: String in ["upg_engine", "upg_boost", "upg_handling", "upg_bumper", "upg_air"]:
				best = maxi(best, int(p_car.get(k, 1)))
			val = float(best)
		else:
			val = float(p_stats.get(sname, 0.0))
		if val >= float(ach["target"]):
			p_ach[aid] = true
			var pts: int = int(ach["reward_pts"])
			p["upgrade_points"] = int(p.get("upgrade_points", 0)) + pts
			p["xp"] = int(p.get("xp", 0)) + pts * 50
			changed = true
			achievement_unlocked.emit(aid, str(ach["title"]), str(ach["desc"]), pts, p_name)
	if changed:
		_save_profile(pid)
		profiles_changed.emit()


func add_xp(amount: int, points_bonus: int = 0) -> void:
	if FirebaseAuth.is_signed_in and FirebaseAuth.is_banned:
		return
	total_xp += amount
	upgrade_points += points_bonus
	_commit_live_into_active_p1()
	progress_changed.emit(upgrade_points, total_xp)
	profiles_changed.emit()
	save_all()
	FirebaseAuth.queue_profile_sync()


func record_stat(stat_name: String, delta_amount: float = 1.0, is_max_value: bool = false) -> void:
	if FirebaseAuth.is_signed_in and FirebaseAuth.is_banned:
		return
	if is_max_value:
		var cur: float = float(stats.get(stat_name, 0.0))
		if delta_amount > cur:
			stats[stat_name] = delta_amount
	else:
		stats[stat_name] = float(stats.get(stat_name, 0.0)) + delta_amount
	check_achievements()
	_commit_live_into_active_p1()
	profiles_changed.emit()
	save_all()
	FirebaseAuth.queue_profile_sync()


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
	var p1_name: String = get_active_display_name()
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
			achievement_unlocked.emit(aid, str(ach["title"]), str(ach["desc"]), pts, p1_name)
	if changed:
		_commit_live_into_active_p1()
		progress_changed.emit(upgrade_points, total_xp)
		profiles_changed.emit()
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
	FirebaseAuth.queue_profile_sync()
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
	FirebaseAuth.queue_profile_sync()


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


func get_level_from_xp(xp_val: int) -> int:
	return maxi(1, int(floorf(sqrt(float(maxi(xp_val, 0)) / 100.0))) + 1)


func get_rank_tier(xp_val: int) -> Dictionary:
	if xp_val >= 5000:
		return {"name": "Champion", "color": Color(1.0, 0.35, 0.85)}
	elif xp_val >= 2800:
		return {"name": "Diamond", "color": Color(0.32, 0.86, 1.0)}
	elif xp_val >= 1500:
		return {"name": "Platinum", "color": Color(0.75, 0.94, 1.0)}
	elif xp_val >= 700:
		return {"name": "Gold", "color": Color(1.0, 0.82, 0.22)}
	elif xp_val >= 250:
		return {"name": "Silver", "color": Color(0.82, 0.86, 0.92)}
	return {"name": "Bronze", "color": Color(0.82, 0.52, 0.28)}


func start_new_tournament() -> void:
	var p_name: String = get_active_display_name()
	if p_name == "Not Signed In":
		p_name = "Player"
	tournament_teams = [p_name, "Apex Strikers", "Nitro Wolves", "Solar Drift", "Cyber Hawks", "Turbo Titans", "Neon Foxes", "Iron Pulse"]
	tournament_winners = []
	tournament_round = 0
	tournament_active = true
	save_all()


func record_tournament_result(player_won: bool) -> String:
	if not tournament_active:
		return ""
	var p_name: String = tournament_teams[0] if not tournament_teams.is_empty() else "Player"
	if not player_won:
		tournament_active = false
		save_all()
		return "Eliminated in %s. Start a new Cup anytime!" % _round_name(tournament_round)
	tournament_winners.append(p_name)
	tournament_round += 1
	if tournament_round >= 3:
		tournament_active = false
		tournament_trophies += 1
		add_xp(500, 5)
		save_all()
		return "CHAMPION! You won the RaceBall Cup (+500 XP, +5 Upgrade Pts)!"
	save_all()
	return "Victory! Advanced to %s!" % _round_name(tournament_round)


func _round_name(r: int) -> String:
	return "Quarter-Final" if r == 0 else ("Semi-Final" if r == 1 else "Grand Final")


func filter_chat_message(raw: String) -> String:
	var clean: String = raw.strip_edges().left(90)
	var bad_words: Array[String] = ["fuck", "shit", "bitch", "asshole", "idiot", "stupid", "noob", "hack"]
	for bw: String in bad_words:
		var rx := RegEx.new()
		rx.compile("(?i)\\b" + bw + "\\b")
		clean = rx.sub(clean, "****", true)
	return clean


func get_profile_friend_code(profile_id: String) -> String:
	var hc := HashingContext.new()
	hc.start(HashingContext.HASH_SHA256)
	hc.update(("RB_CODE:" + profile_id).to_utf8_buffer())
	var hx: String = hc.finish().hex_encode().to_upper()
	return "RB-%s-%s" % [hx.substr(0, 4), hx.substr(4, 2)]


func get_public_profile_card(profile_id: String = "") -> Dictionary:
	# PRIVACY GUARANTEE: Exposes ONLY name, level, xp, and friend code.
	# Achievements, private stats, car tuning, email, and saves are NEVER shared!
	if FirebaseAuth.is_signed_in and profile_id.is_empty():
		var hc := HashingContext.new()
		hc.start(HashingContext.HASH_SHA256)
		hc.update(("RB_CODE:" + FirebaseAuth.uid).to_utf8_buffer())
		var hx: String = hc.finish().hex_encode().to_upper()
		return {
			"code": "RB-%s-%s" % [hx.substr(0, 4), hx.substr(4, 2)],
			"name": get_active_display_name(),
			"level": get_level_from_xp(total_xp),
			"xp": total_xp,
		}
	var pid: String = active_profile_p1 if profile_id.is_empty() else profile_id
	var xp_v: int = total_xp
	var pname: String = "Guest"
	if profiles.has(pid):
		var p: Dictionary = profiles[pid]
		xp_v = int(p.get("xp", 0))
		pname = str(p.get("name", "Guest"))
	return {
		"code": get_profile_friend_code(pid),
		"name": pname,
		"level": get_level_from_xp(xp_v),
		"xp": xp_v,
	}


func add_connected_friend(friend_code: String, friend_name: String, friend_level: int = 1, friend_xp: int = 0) -> bool:
	var clean_code: String = friend_code.strip_edges().to_upper().left(16)
	var clean_name: String = friend_name.strip_edges().left(20)
	if clean_code.is_empty():
		return false
	if clean_name.is_empty():
		clean_name = clean_code
	for f: Dictionary in connected_friends:
		if str(f.get("code", "")) == clean_code:
			f["name"] = clean_name
			f["level"] = maxi(1, friend_level)
			f["xp"] = maxi(0, friend_xp)
			save_all()
			profiles_changed.emit()
			return true
	connected_friends.append({
		"code": clean_code,
		"name": clean_name,
		"level": maxi(1, friend_level),
		"xp": maxi(0, friend_xp),
	})
	save_all()
	profiles_changed.emit()
	return true


func remove_connected_friend(friend_code: String) -> void:
	for i in range(connected_friends.size() - 1, -1, -1):
		if str(connected_friends[i].get("code", "")) == friend_code:
			connected_friends.remove_at(i)
	save_all()
	profiles_changed.emit()


func get_field_dimensions() -> Dictionary:
	var tier: int = mp_field_mode
	if tier == 0:
		if mp_team_size <= 2:
			tier = 1
		elif mp_team_size <= 3:
			tier = 2
		elif mp_team_size <= 5:
			tier = 3
		else:
			tier = 4
	match tier:
		1: # Compact (1v1 / 2v2)
			return {"label": "Compact", "width": 64.0, "length": 96.0, "wall_height": 16.0, "goal_width": 16.0, "goal_height": 6.4, "goal_depth": 7.0, "corner_radius": 10.0}
		2: # Standard (3v3)
			return {"label": "Standard", "width": 78.0, "length": 114.0, "wall_height": 18.0, "goal_width": 19.0, "goal_height": 7.2, "goal_depth": 8.0, "corner_radius": 12.0}
		3: # Large (5v5)
			return {"label": "Large", "width": 96.0, "length": 138.0, "wall_height": 20.0, "goal_width": 23.0, "goal_height": 8.0, "goal_depth": 9.0, "corner_radius": 14.0}
		_: # Grand Stadium (7v7)
			return {"label": "Grand Stadium", "width": 116.0, "length": 164.0, "wall_height": 22.0, "goal_width": 27.0, "goal_height": 8.8, "goal_depth": 10.0, "corner_radius": 16.0}


func get_role_string(role_idx: int = -1) -> String:
	var r: int = mp_player_role if role_idx < 0 else role_idx
	match r:
		0: return "defend"
		1: return "pass"
		_: return "shoot"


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
	var vsync_on: bool = bool(display.get("vsync", true))
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync_on else DisplayServer.VSYNC_DISABLED
	)
	if not OS.has_feature("mobile"):
		var cur_screen: int = DisplayServer.window_get_current_screen()
		var screen_pos: Vector2i = DisplayServer.screen_get_position(cur_screen)
		var screen_sz: Vector2i = DisplayServer.screen_get_size(cur_screen)
		var usable: Rect2i = DisplayServer.screen_get_usable_rect(cur_screen)
		match mode_idx:
			0: # Windowed with deferred resize/center so Windows D3D12 never ignores it after fullscreen
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_RESIZE_DISABLED, false)
				var res_idx: int = clampi(int(display.get("resolution_idx", 3)), 0, RESOLUTION_PRESETS.size() - 1)
				var target_sz: Vector2i = RESOLUTION_PRESETS[res_idx]["size"]
				if target_sz.x <= 0 or target_sz.y <= 0:
					target_sz = Vector2i(int(usable.size.x * 0.88), int(usable.size.y * 0.88))
				# Clamp to usable display rect so window title bar & buttons never leave the screen
				target_sz.x = clampi(target_sz.x, 640, maxi(640, usable.size.x))
				target_sz.y = clampi(target_sz.y, 400, maxi(400, usable.size.y - 32))
				call_deferred("_apply_windowed_rect", target_sz, usable)
			1: # True Borderless Fullscreen covering the current monitor
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
				call_deferred("_apply_borderless_rect", screen_pos, screen_sz)
			2: # Fullscreen
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	settings_changed.emit()


func _apply_windowed_rect(target_sz: Vector2i, usable: Rect2i) -> void:
	if int(display.get("window_mode", 0)) != 0 or OS.has_feature("mobile"):
		return
	DisplayServer.window_set_size(target_sz)
	var px: int = usable.position.x + int((usable.size.x - target_sz.x) * 0.5)
	var py: int = usable.position.y + int((usable.size.y - target_sz.y) * 0.5)
	DisplayServer.window_set_position(Vector2i(maxi(px, usable.position.x), maxi(py, usable.position.y)))


func _apply_borderless_rect(screen_pos: Vector2i, screen_sz: Vector2i) -> void:
	if int(display.get("window_mode", 0)) != 1 or OS.has_feature("mobile"):
		return
	DisplayServer.window_set_position(screen_pos)
	DisplayServer.window_set_size(screen_sz)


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
	cfg.set_value("profiles", "active_p1", active_profile_p1)
	cfg.set_value("profiles", "active_p2", active_profile_p2)
	cfg.set_value("match", "team_size", mp_team_size)
	cfg.set_value("match", "field_mode", mp_field_mode)
	cfg.set_value("match", "crowd_density", mp_crowd_density)
	cfg.set_value("match", "player_role", mp_player_role)
	cfg.set_value("match", "stadium_theme", stadium_theme)
	cfg.set_value("tournament", "trophies", tournament_trophies)
	cfg.set_value("social", "friends", connected_friends)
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
	active_profile_p1 = str(cfg.get_value("profiles", "active_p1", active_profile_p1))
	active_profile_p2 = str(cfg.get_value("profiles", "active_p2", active_profile_p2))
	mp_team_size = clampi(int(cfg.get_value("match", "team_size", mp_team_size)), 1, 7)
	mp_field_mode = clampi(int(cfg.get_value("match", "field_mode", mp_field_mode)), 0, 4)
	mp_crowd_density = clampi(int(cfg.get_value("match", "crowd_density", mp_crowd_density)), 0, 3)
	mp_player_role = clampi(int(cfg.get_value("match", "player_role", mp_player_role)), 0, 2)
	stadium_theme = clampi(int(cfg.get_value("match", "stadium_theme", stadium_theme)), 0, STADIUM_THEMES.size() - 1)
	tournament_trophies = int(cfg.get_value("tournament", "trophies", tournament_trophies))
	var saved_friends: Variant = cfg.get_value("social", "friends", [])
	connected_friends.clear()
	if saved_friends is Array:
		for item: Variant in saved_friends:
			if item is Dictionary:
				connected_friends.append(item)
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
