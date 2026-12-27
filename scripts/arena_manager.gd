class_name ArenaManager
extends Node3D
## Manages match flow, goal detection, AI/Local2P/LAN opponent car,
## small & big boost pads, procedural SoundManager, PauseMenu, graphics prefs,
## XP/Upgrade Point progression, out-of-bounds failsafe, and LAN RPC sync.

@export var match_duration_seconds: float = 300.0
@export var kickoff_reset_delay: float = 2.2

var score_blue: int = 0   # Team A (Blue defends +Z, attacks -Z)
var score_orange: int = 0 # Team B (Orange defends -Z, attacks +Z)
var time_remaining: float = 300.0
var is_overtime: bool = false
var is_goal_pause: bool = false
var is_match_over: bool = false

var _reset_timer: float = 0.0
var _car_spawn_transform: Transform3D
var _opponent_spawn_transform: Transform3D
var _ball_spawn_pos: Vector3
var _sync_timer: float = 0.0
var _last_boost_val: float = 100.0

var _opponent_car: ArcadeCar
var _extra_cars: Array[ArcadeCar] = []
var _extra_car_spawns: Array[Transform3D] = []
var _field_half_w: float = 32.0
var _field_half_l: float = 48.0
var _field_wall_h: float = 16.0
var _sound: SoundManager
var _network: NetworkManager
var _pause_menu: PauseMenu
var _tutorial_overlay: TutorialOverlay
var _crowd: CrowdManager
var _supersonic_recorded: bool = false
var _motivate_timer: float = 14.0
var _rain_particles: CPUParticles3D
var _replay_buffer: Array[Dictionary] = [] # Last 6s at ~20 Hz
var _replay_record_accum: float = 0.0
var _is_replaying: bool = false
var _replay_cursor: float = 0.0
var _replay_frames: Array[Dictionary] = []
var _spectate_cars: Array[ArcadeCar] = []
var _spectate_idx: int = 0
var _spectate_bar: Label
var _quick_chat_label: Label
var _quick_chat_timer: float = 0.0
var _chat_bar: HBoxContainer
var _chat_input: LineEdit

@onready var pitch_node: PitchBuilder = $Pitch
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var dir_light: DirectionalLight3D = $DirectionalLight3D
@onready var ball: RaceBall = $Ball
@onready var car: ArcadeCar = $Car
@onready var camera_pivot: CameraController = $Car/CameraPivot
@onready var goal_area_a: Area3D = $Pitch/GoalArea_TeamA
@onready var goal_area_b: Area3D = $Pitch/GoalArea_TeamB
@onready var boost_pads_root: Node3D = $BoostPads
@onready var hud: GameHUD = $UI
@onready var goal_burst: CPUParticles3D = $GoalBurst


func _ready() -> void:
	if FirebaseAuth.is_signed_in and FirebaseAuth.is_banned:
		get_tree().change_scene_to_file("res://scenes/home_screen.tscn")
		return
	time_remaining = match_duration_seconds
	if car != null:
		car.owner_slot = "p1"
		car.team_side = "a"
		car.ball_ref = ball
		car.jumped.connect(_on_car_jumped)
		car.boost_changed.connect(_on_boost_changed_maybe_pad)

	if ball != null:
		ball.ball_hit.connect(_on_ball_hit)

	# Runtime helper nodes
	_sound = SoundManager.new()
	_sound.name = "SoundManager"
	add_child(_sound)

	_crowd = CrowdManager.new()
	_crowd.name = "CrowdManager"
	add_child(_crowd)

	_network = NetworkManager.new()
	_network.name = "NetworkManager"
	add_child(_network)
	_network.security_alert.connect(_on_security_alert)
	_network.peer_auth_rejected.connect(_on_peer_auth_rejected)
	multiplayer.peer_connected.connect(_on_lan_peer_connected)

	# If a peer connected while still on HomeScreen, kick off anti-bot auth immediately
	if _network.is_hosting and _network.remote_peer_id > 1 and _network.authenticated_peer_id == 0:
		_send_auth_challenge_to(_network.remote_peer_id)

	_pause_menu = PauseMenu.new()
	_pause_menu.name = "PauseMenu"
	add_child(_pause_menu)
	_pause_menu.bind_dependencies(self, _network, _sound)
	_pause_menu.new_game_requested.connect(restart_match)
	_pause_menu.mode_restart_requested.connect(_on_mode_restart)

	_spawn_small_boost_pads()
	_setup_opponent_car()
	_apply_mode_to_cars()

	if goal_area_a != null:
		goal_area_a.collision_layer = 16
		goal_area_a.collision_mask = 4
		goal_area_a.monitoring = true
		goal_area_a.body_entered.connect(_on_goal_team_a_entered)

	if goal_area_b != null:
		goal_area_b.collision_layer = 16
		goal_area_b.collision_mask = 4
		goal_area_b.monitoring = true
		goal_area_b.body_entered.connect(_on_goal_team_b_entered)

	if hud != null:
		hud.bind_game(self, car)
		hud.pause_requested.connect(func() -> void: _pause_menu.open_menu("main"))
		if camera_pivot != null:
			camera_pivot.view_mode_changed.connect(hud.update_view_mode)
			hud.view_toggle_requested.connect(camera_pivot.toggle_fpp_tpp)
			hud.update_view_mode(camera_pivot.is_fpp)
		hud.update_score(score_blue, score_orange)
		hud.update_clock(time_remaining, is_overtime)
		hud.update_mode_badge(GameSettings.game_mode)
		if GameSettings.tutorial_mode:
			_tutorial_overlay = TutorialOverlay.new()
			hud.add_child(_tutorial_overlay)

	_apply_field_dimensions_to_arena()
	_spawn_team_formation_cars()
	_apply_stadium_theme()
	_setup_spectator_and_chat_hud()
	_setup_invisible_spectator_if_active()
	GameSettings.match_goals_blue = 0
	GameSettings.match_goals_orange = 0
	GameSettings.settings_changed.connect(_apply_scene_graphics)
	GameSettings.settings_changed.connect(_apply_stadium_theme)
	GameSettings.team_colors_changed.connect(_on_team_colors_changed)
	_apply_scene_graphics()


func _apply_stadium_theme() -> void:
	var theme_idx: int = clampi(GameSettings.stadium_theme, 0, GameSettings.STADIUM_THEMES.size() - 1)
	if world_env != null and world_env.environment != null:
		var env: Environment = world_env.environment
		var psm: ProceduralSkyMaterial = null
		if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
			psm = env.sky.sky_material as ProceduralSkyMaterial
		env.fog_enabled = (theme_idx == 3 or theme_idx == 5)
		match theme_idx:
			0: # Night Stadium
				if psm != null:
					psm.sky_top_color = Color(0.05, 0.11, 0.24)
					psm.sky_horizon_color = Color(0.24, 0.34, 0.52)
				env.ambient_light_energy = 0.78
				if dir_light != null: dir_light.light_color = Color(0.95, 0.97, 1.0); dir_light.light_energy = 1.4
			1: # Sunny Day
				if psm != null:
					psm.sky_top_color = Color(0.18, 0.52, 0.94)
					psm.sky_horizon_color = Color(0.76, 0.88, 1.0)
				env.ambient_light_energy = 1.15
				if dir_light != null: dir_light.light_color = Color(1.0, 0.98, 0.90); dir_light.light_energy = 2.0
			2: # Golden Sunset
				if psm != null:
					psm.sky_top_color = Color(0.22, 0.16, 0.42)
					psm.sky_horizon_color = Color(1.0, 0.48, 0.22)
				env.ambient_light_energy = 0.92
				if dir_light != null: dir_light.light_color = Color(1.0, 0.72, 0.44); dir_light.light_energy = 1.65
			3: # Night Rain
				if psm != null:
					psm.sky_top_color = Color(0.04, 0.07, 0.14)
					psm.sky_horizon_color = Color(0.16, 0.22, 0.34)
				env.ambient_light_energy = 0.65
				env.fog_light_color = Color(0.18, 0.24, 0.34)
				env.fog_density = 0.0045
				if dir_light != null: dir_light.light_color = Color(0.76, 0.86, 1.0); dir_light.light_energy = 1.15
			4: # Neon Cyber Arena
				if psm != null:
					psm.sky_top_color = Color(0.06, 0.02, 0.16)
					psm.sky_horizon_color = Color(0.46, 0.08, 0.64)
				env.ambient_light_energy = 0.85
				if dir_light != null: dir_light.light_color = Color(0.84, 0.60, 1.0); dir_light.light_energy = 1.35
			5: # Desert Dome
				if psm != null:
					psm.sky_top_color = Color(0.42, 0.56, 0.82)
					psm.sky_horizon_color = Color(0.95, 0.78, 0.52)
				env.ambient_light_energy = 1.08
				env.fog_light_color = Color(0.92, 0.76, 0.54)
				env.fog_density = 0.003
				if dir_light != null: dir_light.light_color = Color(1.0, 0.88, 0.66); dir_light.light_energy = 1.85

	# Toggle rain particles for Night Rain theme
	if theme_idx == 3:
		if _rain_particles == null:
			_rain_particles = CPUParticles3D.new()
			_rain_particles.position = Vector3(0.0, 22.0, 0.0)
			_rain_particles.amount = 220
			_rain_particles.lifetime = 0.95
			var rm := BoxMesh.new()
			rm.size = Vector3(0.05, 1.35, 0.05)
			_rain_particles.mesh = rm
			var rmat := StandardMaterial3D.new()
			rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			rmat.albedo_color = Color(0.66, 0.82, 1.0, 0.52)
			rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_rain_particles.material_override = rmat
			_rain_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			_rain_particles.emission_box_extents = Vector3(_field_half_w, 1.0, _field_half_l)
			_rain_particles.direction = Vector3(0.0, -1.0, 0.0)
			_rain_particles.initial_velocity_min = 34.0
			_rain_particles.initial_velocity_max = 42.0
			_rain_particles.gravity = Vector3.ZERO
			add_child(_rain_particles)
		_rain_particles.emitting = true
	elif _rain_particles != null:
		_rain_particles.emitting = false


func _setup_spectator_and_chat_hud() -> void:
	if hud == null:
		return
	_quick_chat_label = Label.new()
	_quick_chat_label.visible = false
	_quick_chat_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_quick_chat_label.offset_top = 108.0
	_quick_chat_label.offset_bottom = 140.0
	_quick_chat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quick_chat_label.add_theme_font_size_override("font_size", 18)
	_quick_chat_label.modulate = Color(0.48, 0.92, 1.0)
	hud.add_child(_quick_chat_label)

	# Filtered text chat bar (press Enter or T to open)
	_chat_bar = HBoxContainer.new()
	_chat_bar.visible = false
	_chat_bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_chat_bar.offset_left = 18.0
	_chat_bar.offset_right = 360.0
	_chat_bar.offset_top = -62.0
	_chat_bar.offset_bottom = -20.0
	_chat_input = LineEdit.new()
	_chat_input.placeholder_text = "Team chat (filtered)... Enter to send"
	_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_input.text_submitted.connect(func(raw: String) -> void:
		var clean: String = GameSettings.filter_chat_message(raw)
		if not clean.is_empty():
			_show_quick_chat("%s: %s" % [GameSettings.get_active_display_name(), clean])
		_chat_input.text = ""
		_chat_bar.visible = false
		_chat_input.release_focus()
	)
	_chat_bar.add_child(_chat_input)
	hud.add_child(_chat_bar)

	# Admin-only Invisible Spectator bar
	_spectate_bar = Label.new()
	_spectate_bar.visible = false
	_spectate_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_spectate_bar.offset_top = 14.0
	_spectate_bar.offset_bottom = 44.0
	_spectate_bar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_spectate_bar.add_theme_font_size_override("font_size", 15)
	_spectate_bar.modulate = Color(1.0, 0.84, 0.28)
	hud.add_child(_spectate_bar)


func _setup_invisible_spectator_if_active() -> void:
	if not GameSettings.spectate_mode:
		return
	var is_invis_admin: bool = GameSettings.spectate_invisible and FirebaseAuth.is_admin
	_spectate_cars.clear()
	if _opponent_car != null and _opponent_car.visible:
		_spectate_cars.append(_opponent_car)
	for ec: ArcadeCar in _extra_cars:
		if is_instance_valid(ec):
			_spectate_cars.append(ec)
	if is_invis_admin and car != null:
		# Completely invisible & non-colliding admin observer (zero broadcast, zero XP/stats)
		car.visible = false
		car.input_enabled = false
		car.collision_layer = 0
		car.collision_mask = 0
		car.freeze = true
		car.set_physics_process(false)
	elif car != null:
		_spectate_cars.push_front(car)
	if _spectate_cars.is_empty():
		return
	_spectate_idx = 0
	if camera_pivot != null:
		camera_pivot.set_target_car(_spectate_cars[_spectate_idx])
	_update_spectate_banner()


func _update_spectate_banner() -> void:
	if _spectate_bar == null:
		return
	var mode_tag: String = "INVISIBLE ADMIN SPECTATOR" if (GameSettings.spectate_invisible and FirebaseAuth.is_admin) else "SPECTATOR MODE"
	var tgt: String = GameSettings.spectate_target_name if not GameSettings.spectate_target_name.is_empty() else ("Car #%d" % (_spectate_idx + 1))
	_spectate_bar.text = "%s  —  Watching: %s   [Tab: Switch Player  |  Esc: Exit]" % [mode_tag, tgt]
	_spectate_bar.visible = GameSettings.spectate_mode


func _show_quick_chat(msg: String) -> void:
	if _quick_chat_label == null:
		return
	_quick_chat_label.text = msg
	_quick_chat_label.visible = true
	_quick_chat_timer = 3.2


func _on_team_colors_changed() -> void:
	if _network != null and _network.is_hosting and _network.authenticated_peer_id != 0:
		_rpc_sync_team_colors.rpc_id(_network.authenticated_peer_id, GameSettings.team_a_idx, GameSettings.team_b_idx)


@rpc("authority", "reliable")
func _rpc_sync_team_colors(a_idx: int, b_idx: int) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	GameSettings.set_team_colors(a_idx, b_idx)


func _apply_field_dimensions_to_arena() -> void:
	var dims: Dictionary = GameSettings.get_field_dimensions()
	_field_half_w = float(dims.get("width", 64.0)) * 0.5
	_field_half_l = float(dims.get("length", 96.0)) * 0.5
	_field_wall_h = float(dims.get("wall_height", 16.0))
	var gw: float = float(dims.get("goal_width", 16.0))
	var gh: float = float(dims.get("goal_height", 6.4))
	var gd: float = float(dims.get("goal_depth", 7.0))

	if pitch_node != null:
		pitch_node.apply_dimensions(dims)
	if _crowd != null:
		_crowd.configure_stadium(_field_half_w, _field_half_l, GameSettings.mp_crowd_density)
	if camera_pivot != null:
		camera_pivot.set_arena_bounds(_field_half_w, _field_half_l, _field_wall_h)

	if goal_area_a != null:
		goal_area_a.position = Vector3(0.0, gh * 0.5, _field_half_l + gd * 0.5)
		var cs_a := goal_area_a.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if cs_a != null and cs_a.shape is BoxShape3D:
			(cs_a.shape as BoxShape3D).size = Vector3(gw - 0.8, gh - 0.2, gd - 0.6)
	if goal_area_b != null:
		goal_area_b.position = Vector3(0.0, gh * 0.5, -_field_half_l - gd * 0.5)
		var cs_b := goal_area_b.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if cs_b != null and cs_b.shape is BoxShape3D:
			(cs_b.shape as BoxShape3D).size = Vector3(gw - 0.8, gh - 0.2, gd - 0.6)

	var spawn_z: float = minf(_field_half_l * 0.46, _field_half_l - 12.0)
	_car_spawn_transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.95, spawn_z))
	_opponent_spawn_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.95, -spawn_z))
	_ball_spawn_pos = Vector3(0.0, 1.65, 0.0)
	if _opponent_car != null:
		_opponent_car.attack_goal_z = _field_half_l
	_reposition_small_boost_pads()


func _reposition_small_boost_pads() -> void:
	if boost_pads_root == null:
		return
	var sx: float = _field_half_w / 32.0
	var sz: float = _field_half_l / 48.0
	var small_positions: Array[Vector3] = [
		Vector3(-12.0 * sx, 0.0, 22.0 * sz),
		Vector3(12.0 * sx, 0.0, 22.0 * sz),
		Vector3(-12.0 * sx, 0.0, -22.0 * sz),
		Vector3(12.0 * sx, 0.0, -22.0 * sz),
		Vector3(-15.0 * sx, 0.0, 0.0),
		Vector3(15.0 * sx, 0.0, 0.0),
		Vector3(0.0, 0.0, 32.0 * sz),
		Vector3(0.0, 0.0, -32.0 * sz),
	]
	for i in range(small_positions.size()):
		var pad := boost_pads_root.get_node_or_null("SmallPad_%d" % i) as Node3D
		if pad != null:
			pad.position = small_positions[i]


func _spawn_team_formation_cars() -> void:
	for ec: ArcadeCar in _extra_cars:
		if is_instance_valid(ec):
			remove_child(ec)
			ec.queue_free()
	_extra_cars.clear()
	_extra_car_spawns.clear()

	var mode: String = GameSettings.game_mode
	var team_size: int = clampi(GameSettings.mp_team_size, 1, 7)
	# Strictly ban AI teammates/opponents inside online PvP ("lan"), free_play, and local_2p!
	if mode != "vs_ai" or team_size <= 1 or car == null:
		return

	var roles: Array[String] = ["shoot", "pass", "defend", "pass", "defend", "shoot", "pass"]
	var spawn_z_base: float = minf(_field_half_l * 0.46, _field_half_l - 12.0)
	var x_spread: float = minf(_field_half_w * 0.68, 32.0)

	for side_str: String in ["a", "b"]:
		var z_sign: float = 1.0 if side_str == "a" else -1.0
		var attack_z: float = -_field_half_l if side_str == "a" else _field_half_l
		var yaw: float = 0.0 if side_str == "a" else PI
		for idx in range(1, team_size):
			var c_role: String = roles[idx % roles.size()]
			var lane_frac: float = float((idx + 1) * 0.5) / maxf(float(team_size) * 0.5, 1.0)
			var lane_sign: float = -1.0 if idx % 2 == 1 else 1.0
			var lane_x: float = lane_sign * x_spread * lane_frac
			var row_z: float = spawn_z_base + (10.0 if c_role == "defend" else (4.0 if c_role == "pass" else 0.0))
			var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(lane_x, 0.95, z_sign * minf(row_z, _field_half_l - 8.0)))

			var bot := car.duplicate() as ArcadeCar
			bot.name = "Bot_%s_%d" % [side_str.to_upper(), idx]
			bot.use_player_config = false
			bot.team_side = side_str
			bot.owner_slot = "ai_%s_%d" % [side_str, idx]
			bot.control_mode = "ai"
			bot.ai_role = c_role
			bot.ai_lane_offset = lane_x
			bot.attack_goal_z = attack_z
			bot.ball_ref = ball
			bot.transform = xf
			var b_cam := bot.get_node_or_null("CameraPivot")
			if b_cam != null:
				bot.remove_child(b_cam)
				b_cam.queue_free()
			add_child(bot)
			_extra_cars.append(bot)
			_extra_car_spawns.append(xf)


func _setup_opponent_car() -> void:
	if car == null:
		return
	var opp := car.duplicate() as ArcadeCar
	if opp == null:
		return
	opp.name = "OpponentCar"
	opp.owner_slot = "p2"
	opp.use_player_config = false
	opp.control_mode = "ai"
	opp.attack_goal_z = 48.0 # Orange attacks Blue's goal (+Z)
	opp.ball_ref = ball
	opp.transform = _opponent_spawn_transform
	# Remove duplicated camera pivot so only P1's camera renders
	var opp_cam := opp.get_node_or_null("CameraPivot")
	if opp_cam != null:
		opp.remove_child(opp_cam)
		opp_cam.queue_free()
	add_child(opp)
	_opponent_car = opp


func _spawn_small_boost_pads() -> void:
	if boost_pads_root == null:
		return
	var pad_scene := load("res://scenes/boost_pad.tscn") as PackedScene
	if pad_scene == null:
		return
	var small_positions: Array[Vector3] = [
		Vector3(-12.0, 0.0, 22.0),
		Vector3(12.0, 0.0, 22.0),
		Vector3(-12.0, 0.0, -22.0),
		Vector3(12.0, 0.0, -22.0),
		Vector3(-15.0, 0.0, 0.0),
		Vector3(15.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 32.0),
		Vector3(0.0, 0.0, -32.0),
	]
	for i in range(small_positions.size()):
		var pad := pad_scene.instantiate() as BoostPad
		pad.name = "SmallPad_%d" % i
		pad.position = small_positions[i]
		pad.scale = Vector3.ONE * 0.58
		pad.boost_amount = 22.0
		pad.is_big_pad = false
		pad.respawn_time = 4.5
		boost_pads_root.add_child(pad)


func _apply_scene_graphics() -> void:
	if world_env != null and world_env.environment != null:
		world_env.environment.glow_enabled = bool(GameSettings.graphics.get("glow", true))
	if dir_light != null:
		dir_light.shadow_enabled = bool(GameSettings.graphics.get("shadows", true))
		var q: int = int(GameSettings.graphics.get("quality", 1))
		dir_light.directional_shadow_max_distance = 85.0 if q <= 1 else 135.0


func _apply_mode_to_cars() -> void:
	var mode: String = GameSettings.game_mode
	if _opponent_car == null:
		return
	match mode:
		"free_play":
			_opponent_car.visible = false
			_opponent_car.process_mode = Node.PROCESS_MODE_DISABLED
			car.control_mode = "p1"
			if camera_pivot != null:
				camera_pivot.set_target_car(car)
			if hud != null:
				hud.bind_game(self, car)
		"vs_ai":
			_opponent_car.visible = true
			_opponent_car.process_mode = Node.PROCESS_MODE_INHERIT
			_opponent_car.control_mode = "ai"
			car.control_mode = "p1"
			if camera_pivot != null:
				camera_pivot.set_target_car(car)
			if hud != null:
				hud.bind_game(self, car)
		"local_2p":
			_opponent_car.visible = true
			_opponent_car.process_mode = Node.PROCESS_MODE_INHERIT
			_opponent_car.control_mode = "p2"
			car.control_mode = "p1"
			if camera_pivot != null:
				camera_pivot.set_target_car(car)
			if hud != null:
				hud.bind_game(self, car)
		"lan":
			_opponent_car.visible = true
			_opponent_car.process_mode = Node.PROCESS_MODE_INHERIT
			if _network != null and _network.is_client:
				car.control_mode = "remote"
				_opponent_car.control_mode = "p1"
				if camera_pivot != null:
					camera_pivot.set_target_car(_opponent_car)
				if hud != null:
					hud.bind_game(self, _opponent_car)
			else:
				car.control_mode = "p1"
				_opponent_car.control_mode = "remote"
				if camera_pivot != null:
					camera_pivot.set_target_car(car)
				if hud != null:
					hud.bind_game(self, car)
	if hud != null:
		hud.update_mode_badge(mode)


func _on_mode_restart(_mode_name: String) -> void:
	_apply_mode_to_cars()
	restart_match()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_menu") and (_pause_menu == null or not _pause_menu.visible):
		if _pause_menu != null:
			_pause_menu.open_menu("main")
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("reset_match"):
		if is_match_over:
			restart_match()
		else:
			reset_kickoff()
	if event is InputEventKey and event.pressed and not event.echo:
		var kc: Key = (event as InputEventKey).keycode
		if GameSettings.spectate_mode and kc == KEY_TAB and not _spectate_cars.is_empty():
			_spectate_idx = (_spectate_idx + 1) % _spectate_cars.size()
			if camera_pivot != null:
				camera_pivot.set_target_car(_spectate_cars[_spectate_idx])
			_update_spectate_banner()
			return
		if _is_replaying and (kc == KEY_SPACE or kc == KEY_ENTER):
			_end_goal_replay()
			return
		if kc == KEY_G:
			var qmsg: String = GameSettings.QUICK_CHATS[randi() % GameSettings.QUICK_CHATS.size()]
			_show_quick_chat("%s: %s" % [GameSettings.get_active_display_name(), qmsg])
			return
		if kc == KEY_Y and _chat_bar != null:
			_chat_bar.visible = not _chat_bar.visible
			if _chat_bar.visible and _chat_input != null:
				_chat_input.grab_focus()
			return
		if kc == KEY_1 or kc == KEY_2 or kc == KEY_3:
			GameSettings.mp_player_role = 0 if kc == KEY_1 else (1 if kc == KEY_2 else 2)
			GameSettings.save_all()
			if hud != null:
				hud.update_mode_badge(GameSettings.game_mode)
				hud.show_banner("ROLE: %s" % GameSettings.PLAYER_ROLE_LABELS[GameSettings.mp_player_role].to_upper(), Color(0.45, 0.88, 1.0), 1.4)


func _physics_process(delta: float) -> void:
	# Safety failsafe against falling out of bounds
	if ball != null and ball.global_position.y < -5.0:
		ball.reset_ball(_ball_spawn_pos)
	if car != null and car.global_position.y < -5.0:
		car.reset_car(_car_spawn_transform)
		if camera_pivot != null:
			camera_pivot.snap_to_target()
	if _opponent_car != null and _opponent_car.visible and _opponent_car.global_position.y < -5.0:
		_opponent_car.reset_car(_opponent_spawn_transform)

	# LAN state sync at ~20 Hz (strictly skipped for invisible admin spectators!)
	if not (GameSettings.spectate_mode and GameSettings.spectate_invisible and FirebaseAuth.is_admin):
		if _network != null and _network.is_active() and _network.authenticated_peer_id != 0:
			_sync_timer += delta
			if _sync_timer >= 0.05:
				_sync_timer = 0.0
				if _network.is_hosting:
					var slots_data: Dictionary = {}
					if car != null:
						slots_data["host"] = [car.global_transform, car.linear_velocity]
					for pid_key: Variant in NetworkManager.s_authenticated_peers.keys():
						if _opponent_car != null:
							slots_data[str(pid_key)] = [_opponent_car.global_transform, _opponent_car.linear_velocity]
					_rpc_sync_world.rpc_id(
						_network.authenticated_peer_id,
						car.global_transform,
						car.linear_velocity,
						ball.global_transform,
						ball.linear_velocity,
						ball.angular_velocity
					)
					_rpc_sync_slots.rpc_id(_network.authenticated_peer_id, slots_data)
				elif _network.is_client and _opponent_car != null:
					_rpc_sync_client_car.rpc_id(1, _opponent_car.global_transform, _opponent_car.linear_velocity)


# --- Anti-Bot Challenge-Response Handshake (SHA-256, never sends raw PIN) ---
func _on_lan_peer_connected(peer_id: int) -> void:
	if _network != null and _network.is_hosting and peer_id > 1:
		_send_auth_challenge_to(peer_id)


func _send_auth_challenge_to(peer_id: int) -> void:
	if _network == null or not _network.is_hosting:
		return
	var nonce: String = _network.create_auth_challenge(peer_id)
	_rpc_auth_challenge.rpc_id(peer_id, nonce, _network.room_name, _network.region, _network.is_private_room)


@rpc("authority", "reliable")
func _rpc_auth_challenge(nonce: String, r_name: String, r_region: String, is_priv: bool) -> void:
	if _network == null or not _network.is_client:
		return
	var proof: String = _network.compute_auth_proof(nonce, NetworkManager.s_join_key)
	_rpc_auth_response.rpc_id(1, NetworkManager.PROTOCOL_VERSION, proof, false)
	if hud != null:
		var lock_txt: String = "PRIVATE" if is_priv else "PUBLIC"
		hud.show_banner("Verifying %s Room: %s (%s)..." % [lock_txt, r_name, r_region], Color(0.45, 0.85, 1.0), 2.5)


@rpc("any_peer", "reliable")
func _rpc_auth_response(proto: String, client_proof: String, is_bot_flag: bool) -> void:
	if _network == null or not _network.is_hosting:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if _network.verify_auth_response(sender_id, proto, client_proof, is_bot_flag):
		_rpc_auth_accepted.rpc_id(sender_id, _network.room_name)
		_rpc_sync_team_colors.rpc_id(sender_id, GameSettings.team_a_idx, GameSettings.team_b_idx)
		if hud != null:
			hud.show_banner("Verified Player Joined! (Bots Banned)", Color(0.38, 1.0, 0.56), 2.6)
	else:
		# Best-effort reject message before ENet peer tears down
		_rpc_auth_rejected.rpc_id(sender_id, "Authentication failed or wrong room PIN.")


@rpc("authority", "reliable")
func _rpc_auth_accepted(r_name: String) -> void:
	if _network == null or not _network.is_client:
		return
	NetworkManager.s_authenticated_peer_id = 1
	var pub_card: Dictionary = GameSettings.get_public_profile_card()
	_rpc_share_public_card.rpc_id(1, str(pub_card["code"]), str(pub_card["name"]), int(pub_card["level"]), int(pub_card["xp"]))
	if hud != null:
		hud.show_banner("Joined '%s'! Human PvP Ready." % r_name, Color(0.38, 1.0, 0.56), 2.6)


@rpc("any_peer", "reliable")
func _rpc_share_public_card(code: String, pname: String, lvl: int, xp_v: int) -> void:
	if _network == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if _network.is_hosting and not _network.allow_game_packet(sender_id):
		return
	var safe_name: String = pname.strip_edges().left(20)
	var safe_code: String = code.strip_edges().left(16)
	NetworkManager.s_authenticated_peers[sender_id] = {
		"code": safe_code,
		"name": safe_name,
		"level": maxi(1, lvl),
		"xp": maxi(0, xp_v),
	}
	if hud != null:
		hud.show_banner("%s joined!  Lv.%d  (%d XP)" % [safe_name, maxi(1, lvl), maxi(0, xp_v)], Color(0.45, 0.88, 1.0), 2.8)


@rpc("authority", "reliable")
func _rpc_auth_rejected(reason: String) -> void:
	if _network != null:
		_network.disconnect_session()
	if hud != null:
		hud.show_banner("JOIN DENIED: " + reason, Color(1.0, 0.35, 0.35), 4.0)


func _on_security_alert(msg: String) -> void:
	if hud != null:
		hud.show_banner("ANTI-BOT SHIELD: " + msg, Color(1.0, 0.52, 0.20), 3.2)


func _on_peer_auth_rejected(_peer_id: int, reason: String) -> void:
	if hud != null:
		hud.show_banner("BLOCKED: " + reason, Color(1.0, 0.35, 0.35), 3.0)


@rpc("authority", "unreliable")
func _rpc_sync_world(p1_xf: Transform3D, p1_vel: Vector3, b_xf: Transform3D, b_vel: Vector3, b_ang: Vector3) -> void:
	if _network == null or not _network.is_client:
		return
	if multiplayer.get_remote_sender_id() != 1:
		return
	if not _network.sanitize_car_state(p1_xf, p1_vel):
		return
	if car != null:
		car.global_transform = p1_xf
		car.linear_velocity = p1_vel
	if ball != null and b_xf.origin.is_finite() and b_vel.is_finite():
		ball.global_transform = b_xf
		ball.linear_velocity = b_vel
		ball.angular_velocity = b_ang


@rpc("any_peer", "unreliable")
func _rpc_sync_client_car(c_xf: Transform3D, c_vel: Vector3) -> void:
	if _network == null or not _network.is_hosting:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	# Block unauthenticated, spoofed, or flooding/bot packets!
	if not _network.allow_game_packet(sender_id):
		return
	if not _network.sanitize_car_state(c_xf, c_vel):
		return
	if _opponent_car != null:
		_opponent_car.global_transform = c_xf
		_opponent_car.linear_velocity = c_vel


@rpc("authority", "unreliable")
func _rpc_sync_slots(slots_data: Dictionary) -> void:
	if _network == null or not _network.is_client or multiplayer.get_remote_sender_id() != 1:
		return
	if slots_data.has("host") and slots_data["host"] is Array:
		var h_arr: Array = slots_data["host"]
		if h_arr.size() >= 2 and h_arr[0] is Transform3D and h_arr[1] is Vector3:
			if _network.sanitize_car_state(h_arr[0], h_arr[1]) and car != null:
				car.global_transform = h_arr[0]
				car.linear_velocity = h_arr[1]


@rpc("authority", "reliable")
func _rpc_sync_score(blue: int, orange: int, text: String, col: Color) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	score_blue = blue
	score_orange = orange
	if hud != null:
		hud.update_score(score_blue, score_orange)
		hud.show_banner(text, col, kickoff_reset_delay - 0.1)


func _process(delta: float) -> void:
	if _sound != null and car != null:
		var paused: bool = get_tree().paused
		_sound.update_car_audio(car.linear_velocity.length() / 32.0, car.is_boosting, paused)

	if _quick_chat_timer > 0.0:
		_quick_chat_timer -= delta
		if _quick_chat_timer <= 0.0 and _quick_chat_label != null:
			_quick_chat_label.visible = false

	if _is_replaying:
		_replay_cursor += delta * 9.0 # Slow-mo playback (~0.45x of 20 Hz)
		var f_idx: int = int(floorf(_replay_cursor))
		if f_idx >= _replay_frames.size():
			_end_goal_replay()
			return
		var fr: Dictionary = _replay_frames[f_idx]
		if ball != null and fr.has("ball"):
			ball.global_transform = fr["ball"]
		if car != null and fr.has("car"):
			car.global_transform = fr["car"]
		if _opponent_car != null and fr.has("opp"):
			_opponent_car.global_transform = fr["opp"]
		return

	# Record last 6s at 20 Hz for instant slow-mo goal replay
	if not is_goal_pause and not is_match_over and not get_tree().paused:
		_replay_record_accum += delta
		if _replay_record_accum >= 0.05:
			_replay_record_accum = 0.0
			var snap: Dictionary = {}
			if ball != null: snap["ball"] = ball.global_transform
			if car != null: snap["car"] = car.global_transform
			if _opponent_car != null and _opponent_car.visible: snap["opp"] = _opponent_car.global_transform
			_replay_buffer.append(snap)
			if _replay_buffer.size() > 120:
				_replay_buffer.pop_front()

	# Dynamic stadium audience hype & periodic motivational chants
	if _crowd != null and ball != null and not get_tree().paused and not is_goal_pause:
		_crowd.set_ball_hype(ball.global_position.z)
		_motivate_timer -= delta
		if _motivate_timer <= 0.0:
			_motivate_timer = randf_range(12.0, 18.0)
			var trailing_team: String = "blue" if score_blue <= score_orange else "orange"
			_crowd.motivate_team(trailing_team)
			if _sound != null:
				_sound.play_crowd_chant()

	# Track supersonic achievement & live tutorial steps
	if car != null and not get_tree().paused:
		if car.is_supersonic and not _supersonic_recorded:
			_supersonic_recorded = true
			GameSettings.record_stat("supersonic_reached", 1.0, true)
		if _tutorial_overlay != null:
			if car.linear_velocity.length() > 5.0:
				_tutorial_overlay.mark_step("drive")
			if absf(Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")) > 0.25 and car.linear_velocity.length() > 2.5:
				_tutorial_overlay.mark_step("steer")
			if car.is_boosting:
				_tutorial_overlay.mark_step("boost")

	if is_match_over:
		return

	if is_goal_pause:
		_reset_timer -= delta
		if _reset_timer <= 0.0:
			is_goal_pause = false
			if is_overtime:
				_finish_match()
			else:
				reset_kickoff()
		return

	if is_overtime:
		time_remaining += delta
	else:
		time_remaining = maxf(time_remaining - delta, 0.0)
		if time_remaining <= 0.0:
			if score_blue == score_orange:
				is_overtime = true
				if hud != null:
					hud.show_banner("OVERTIME!", Color(1.0, 0.85, 0.25), 1.8)
			else:
				_finish_match()

	if hud != null:
		hud.update_clock(time_remaining, is_overtime)


func _on_car_jumped(is_dodge: bool) -> void:
	if _sound != null:
		if is_dodge:
			_sound.play_dodge()
		else:
			_sound.play_jump()
	if is_dodge:
		GameSettings.record_stat("dodges_total", 1.0)
	if _tutorial_overlay != null:
		_tutorial_overlay.mark_step("jump")
		if is_dodge:
			_tutorial_overlay.mark_step("dodge")


func _on_ball_hit(hit_speed: float, _hit_pos: Vector3, hitter_slot: String) -> void:
	if _sound != null:
		_sound.play_ball_hit(hit_speed)
	if camera_pivot != null:
		camera_pivot.add_shake(clampf(hit_speed / 44.0, 0.15, 0.72))
	var credit_p2: bool = (hitter_slot == "p2" and GameSettings.game_mode == "local_2p")
	if credit_p2:
		GameSettings.record_stat_for_slot("p2", "hits_total", 1.0)
		GameSettings.record_stat_for_slot("p2", "max_shot_kmh", hit_speed * 3.6, true)
		if hit_speed > 20.0:
			GameSettings.add_xp_for_slot("p2", 15, 0)
	else:
		GameSettings.record_stat("hits_total", 1.0)
		GameSettings.record_stat("max_shot_kmh", hit_speed * 3.6, true)
		if hit_speed > 20.0:
			GameSettings.add_xp(15, 0)
	if _tutorial_overlay != null and not credit_p2:
		_tutorial_overlay.mark_step("hit")


func _on_boost_changed_maybe_pad(new_val: float) -> void:
	if new_val - _last_boost_val > 12.0:
		if _sound != null:
			_sound.play_boost_pad()
		GameSettings.record_stat("boost_pads_collected", 1.0)
	_last_boost_val = new_val


func _on_goal_team_a_entered(body: Node3D) -> void:
	if is_goal_pause or is_match_over or body != ball:
		return
	if _network != null and _network.is_client:
		return
	score_orange += 1
	GameSettings.match_goals_orange = score_orange
	if GameSettings.game_mode == "local_2p":
		GameSettings.record_stat_for_slot("p2", "goals_total", 1.0)
		GameSettings.add_xp_for_slot("p2", 100, 1)
	_trigger_goal("%s SCORES!" % GameSettings.team_b_name, GameSettings.team_b_color, goal_area_a.global_position)


func _on_goal_team_b_entered(body: Node3D) -> void:
	if is_goal_pause or is_match_over or body != ball:
		return
	if _network != null and _network.is_client:
		return
	score_blue += 1
	GameSettings.match_goals_blue = score_blue
	GameSettings.record_stat("goals_total", 1.0)
	GameSettings.add_xp(100, 1)
	if _tutorial_overlay != null:
		_tutorial_overlay.mark_step("goal")
	_trigger_goal("%s SCORES!" % GameSettings.team_a_name, GameSettings.team_a_color, goal_area_b.global_position)


func _trigger_goal(label_text: String, team_color: Color, burst_pos: Vector3) -> void:
	is_goal_pause = true
	_reset_timer = kickoff_reset_delay
	var shot_kmh: int = int(roundf(ball.last_hit_speed_kmh)) if ball != null else 0
	var full_text: String = "%s  (%d KM/H)" % [label_text, shot_kmh] if shot_kmh > 10 else label_text
	if hud != null:
		hud.update_score(score_blue, score_orange)
		hud.show_banner(full_text, team_color, kickoff_reset_delay - 0.1)
	if _network != null and _network.is_hosting and _network.authenticated_peer_id != 0:
		_rpc_sync_score.rpc_id(_network.authenticated_peer_id, score_blue, score_orange, full_text, team_color)

	if _sound != null:
		_sound.play_goal()
	if _crowd != null:
		var scoring_team: String = "blue" if burst_pos.z < 0.0 else "orange"
		_crowd.celebrate_goal(scoring_team)
		_motivate_timer = 9.0
	if camera_pivot != null:
		camera_pivot.add_shake(0.95)
	if goal_burst != null:
		goal_burst.global_position = burst_pos
		var ge_idx: int = int(GameSettings.car_config.get("goal_explosion", 0))
		match ge_idx:
			1: goal_burst.color = Color(1.0, 0.84, 0.22) # Golden Confetti
			2: goal_burst.color = Color(0.28, 0.94, 1.0) # Cyber Shockwave
			3: goal_burst.color = Color(0.96, 0.28, 0.92) # Plasma Ring
			_: goal_burst.color = team_color
		goal_burst.restart()
		goal_burst.emitting = true

	if car != null and not GameSettings.spectate_mode:
		var push_dir: Vector3 = (car.global_position - burst_pos).normalized()
		car.apply_central_impulse(push_dir * 1650.0 + Vector3.UP * 520.0)

	# Kick off slow-mo goal replay when we have buffered highlight frames
	if not _replay_buffer.is_empty() and not is_match_over:
		_replay_frames = _replay_buffer.duplicate()
		_replay_cursor = 0.0
		_is_replaying = true
		if hud != null:
			hud.show_banner("REPLAY ●  %s  [Space: Skip]" % full_text, Color(1.0, 0.88, 0.28), 6.0)


func _end_goal_replay() -> void:
	_is_replaying = false
	_replay_frames.clear()
	_replay_buffer.clear()
	if is_goal_pause:
		_reset_timer = 0.05


func _finish_match() -> void:
	is_match_over = true
	if car != null:
		car.input_enabled = false
	if _opponent_car != null:
		_opponent_car.input_enabled = false
	var winner_text: String = "DRAW!"
	var color := Color(0.9, 0.94, 1.0)
	GameSettings.record_stat("matches_played", 1.0)
	if score_blue > score_orange:
		winner_text = "%s WINS!" % GameSettings.team_a_name
		color = GameSettings.team_a_color
		GameSettings.record_stat("wins_total", 1.0)
		if GameSettings.game_mode == "vs_ai" and GameSettings.ai_difficulty == 2:
			GameSettings.record_stat("pro_wins", 1.0)
		GameSettings.add_xp(150, 2)
	elif score_orange > score_blue:
		winner_text = "%s WINS!" % GameSettings.team_b_name
		color = GameSettings.team_b_color
		if GameSettings.game_mode == "local_2p":
			GameSettings.record_stat_for_slot("p2", "wins_total", 1.0)
			GameSettings.add_xp_for_slot("p2", 150, 2)
	if hud != null:
		var extra_msg: String = ""
		if GameSettings.tournament_active:
			extra_msg = "  |  " + GameSettings.record_tournament_result(score_blue > score_orange)
		hud.show_banner(winner_text + extra_msg + "  (Press R or Menu → New Game)", color, 999.0)


func reset_kickoff() -> void:
	is_goal_pause = false
	if ball != null:
		ball.reset_ball(_ball_spawn_pos)
	if car != null:
		car.reset_car(_car_spawn_transform)
		car.input_enabled = not is_match_over
	if _opponent_car != null and _opponent_car.visible:
		_opponent_car.reset_car(_opponent_spawn_transform)
		_opponent_car.input_enabled = not is_match_over
	for i in range(_extra_cars.size()):
		var ec: ArcadeCar = _extra_cars[i]
		if is_instance_valid(ec):
			ec.reset_car(_extra_car_spawns[i])
			ec.input_enabled = not is_match_over
	if camera_pivot != null:
		camera_pivot.snap_to_target()
	if boost_pads_root != null:
		for child: Node in boost_pads_root.get_children():
			if child.has_method("reset_pad"):
				child.call("reset_pad")


func restart_match() -> void:
	# Full restart: reset score, timer, flags, crowd, FX, and return every body to exact opening spawn position
	score_blue = 0
	score_orange = 0
	GameSettings.match_goals_blue = 0
	GameSettings.match_goals_orange = 0
	_supersonic_recorded = false
	_last_boost_val = 100.0
	_motivate_timer = 14.0
	time_remaining = match_duration_seconds
	is_overtime = false
	is_goal_pause = false
	is_match_over = false
	if goal_burst != null:
		goal_burst.emitting = false
	if _crowd != null:
		_crowd.reset_crowd()
	_apply_field_dimensions_to_arena()
	_apply_mode_to_cars()
	_spawn_team_formation_cars()
	if hud != null:
		hud.update_score(score_blue, score_orange)
		hud.update_clock(time_remaining, is_overtime)
		hud.hide_banner()
	reset_kickoff()
