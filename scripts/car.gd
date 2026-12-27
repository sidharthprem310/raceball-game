class_name ArcadeCar
extends RigidBody3D
## Upgraded Rocket-League-inspired arcade vehicle controller with:
## - Speed-sensitive steering, wall-adhesion downforce, variable jump & flip-cancels
## - Live Car Configuration (colors, neon underglow, spoiler style, wheel scale)
## - Dynamic Tuning Sliders & 5-Tier Performance Upgrades from GameSettings
## - Multi-mode control: "p1", "p2", "ai", or "remote" (LAN multiplayer)

signal boost_changed(boost_value: float)
signal camera_mode_changed(ball_cam_active: bool)
signal jumped(is_dodge: bool)

@export_enum("p1", "p2", "ai", "remote") var control_mode: String = "p1"
@export var use_player_config: bool = true
@export var owner_slot: String = "p1"
@export var team_side: String = "b" # "a"=Home, "b"=Away
@export var ai_role: String = "shoot" # "defend", "pass", "shoot"
@export var ai_lane_offset: float = 0.0

@export_group("Base Suspension")
@export var rest_length: float = 0.68
@export var spring_stiffness: float = 2850.0
@export var spring_damping: float = 640.0
@export var max_suspension_force: float = 9000.0

@export_group("Base Ground Handling")
@export var engine_force: float = 5400.0
@export var reverse_force: float = 3700.0
@export var max_drive_speed: float = 29.0
@export var max_boost_speed: float = 43.0
@export var steer_torque: float = 1340.0
@export var lateral_grip: float = 13.0
@export var handbrake_grip: float = 2.4
@export var extra_gravity: float = 16.5
@export var wall_adhesion_force: float = 2400.0

@export_group("Base Jump & Air Control")
@export var jump_force: float = 1750.0
@export var double_jump_force: float = 1550.0
@export var dodge_impulse: float = 1920.0
@export var dodge_spin_impulse: float = 440.0
@export var double_jump_window: float = 1.25
@export var coyote_time: float = 0.15
@export var air_pitch_torque_impulse: float = 44.0
@export var air_yaw_torque_impulse: float = 38.0
@export var air_roll_torque_impulse: float = 48.0

@export_group("Base Boost")
@export var max_boost: float = 100.0
@export var boost_force: float = 5000.0
@export var boost_drain_rate: float = 31.0

@export_group("Base Ball Hit Override")
@export var hit_multiplier: float = 25.0
@export var boost_hit_bonus: float = 1.30
@export var lift_force: float = 140.0
@export var hit_cooldown: float = 0.11

@export_group("Visuals")
@export var wheel_radius: float = 0.42
@export var max_steer_angle: float = 0.48

# Effective (upgraded + tuned) runtime parameters
var eff_engine_force: float = 5400.0
var eff_max_drive_speed: float = 29.0
var eff_max_boost_speed: float = 43.0
var eff_boost_force: float = 5000.0
var eff_boost_drain: float = 31.0
var eff_susp_stiffness: float = 2850.0
var eff_rest_length: float = 0.68
var eff_steer_torque: float = 1220.0
var eff_lateral_grip: float = 13.0
var eff_jump_force: float = 1750.0
var eff_hit_multiplier: float = 25.0
var eff_air_mult: float = 1.0
var eff_wheel_scale: float = 1.0

var boost_meter: float = 100.0
var is_boosting: bool = false
var is_supersonic: bool = false
var is_grounded: bool = false
var grounded_wheels: int = 0
var ball_cam_active: bool = true
var input_enabled: bool = true
var ball_ref: RigidBody3D
var attack_goal_z: float = 48.0 # Used by AI driver

var _ai_driver: AIDriver = AIDriver.new()
var _spawn_transform: Transform3D
var _coyote_timer: float = 0.0
var _double_jump_timer: float = 0.0
var _can_double_jump: bool = false
var _hit_cooldown_timer: float = 0.0
var _wheel_spin_angle: float = 0.0
var _is_dodging_timer: float = 0.0
var _prev_ai_jump: bool = false

var _raycasts: Array[RayCast3D] = []
var _wheel_visuals: Array[Node3D] = []
var _wheel_rest_local_y: Array[float] = []
var _underglow_mesh: MeshInstance3D
var _underglow_light: OmniLight3D
var _underglow_mat: StandardMaterial3D
var _supersonic_ring: MeshInstance3D
var _body_mat: StandardMaterial3D
var _accent_mat: StandardMaterial3D
var _rim_mat: StandardMaterial3D

@onready var bumper_area: Area3D = $FrontBumperArea
@onready var boost_particles: CPUParticles3D = $BoostParticles
@onready var thruster_glow: MeshInstance3D = $BodyMesh/ThrusterGlow
@onready var chassis_mesh: MeshInstance3D = $BodyMesh/Chassis
@onready var hood_mesh: MeshInstance3D = $BodyMesh/HoodAccent
@onready var spoiler_wing: MeshInstance3D = $BodyMesh/SpoilerWing
@onready var spoiler_strut_l: MeshInstance3D = $BodyMesh/SpoilerStrutL
@onready var spoiler_strut_r: MeshInstance3D = $BodyMesh/SpoilerStrutR


func _ready() -> void:
	_spawn_transform = global_transform
	mass = 150.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.46, 0.0)
	linear_damp = 0.11
	angular_damp = 2.6
	continuous_cd = true
	can_sleep = false
	collision_layer = 2 # Layer 2: Car
	collision_mask = 1 | 2 | 4

	var pm := PhysicsMaterial.new()
	pm.friction = 0.25
	pm.bounce = 0.12
	physics_material_override = pm

	_setup_unique_materials()
	_setup_lighting_and_fx()
	_collect_wheels()

	if bumper_area != null:
		bumper_area.collision_layer = 0
		bumper_area.collision_mask = 4 # Layer 3: Ball
		bumper_area.monitoring = true
		bumper_area.body_entered.connect(_on_bumper_body_entered)

	apply_car_config()
	if use_player_config:
		GameSettings.car_config_changed.connect(apply_car_config)
		GameSettings.settings_changed.connect(apply_car_config)
	else:
		GameSettings.team_colors_changed.connect(apply_car_config)

	emit_signal("boost_changed", boost_meter)
	emit_signal("camera_mode_changed", ball_cam_active)


func _setup_unique_materials() -> void:
	_body_mat = StandardMaterial3D.new()
	_body_mat.metallic = 0.52
	_body_mat.roughness = 0.20
	_body_mat.clearcoat_enabled = true
	_body_mat.clearcoat = 0.65

	_accent_mat = StandardMaterial3D.new()
	_accent_mat.metallic = 0.35
	_accent_mat.roughness = 0.32

	_rim_mat = StandardMaterial3D.new()
	_rim_mat.metallic = 0.78
	_rim_mat.roughness = 0.18

	if chassis_mesh != null:
		chassis_mesh.material_override = _body_mat
	if hood_mesh != null:
		hood_mesh.material_override = _accent_mat
	if spoiler_wing != null:
		spoiler_wing.material_override = _accent_mat
	if spoiler_strut_l != null:
		spoiler_strut_l.material_override = _accent_mat
	if spoiler_strut_r != null:
		spoiler_strut_r.material_override = _accent_mat


func _setup_lighting_and_fx() -> void:
	# Clean any previously duplicated FX nodes (e.g. when cloned for AI/P2 opponent)
	for old_name: String in ["UnderglowMesh", "UnderglowLight", "SupersonicRing"]:
		var existing := get_node_or_null(old_name)
		if existing != null:
			remove_child(existing)
			existing.queue_free()

	# Neon underglow strip + soft light beneath chassis
	_underglow_mesh = MeshInstance3D.new()
	_underglow_mesh.name = "UnderglowMesh"
	var gm := BoxMesh.new()
	gm.size = Vector3(1.58, 0.05, 3.05)
	_underglow_mesh.mesh = gm
	_underglow_mesh.position = Vector3(0.0, -0.32, 0.0)
	_underglow_mat = StandardMaterial3D.new()
	_underglow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_underglow_mat.albedo_color = Color(0.2, 0.8, 1.0)
	_underglow_mesh.material_override = _underglow_mat
	_underglow_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_underglow_mesh)

	_underglow_light = OmniLight3D.new()
	_underglow_light.name = "UnderglowLight"
	_underglow_light.position = Vector3(0.0, -0.35, 0.0)
	_underglow_light.omni_range = 5.5
	_underglow_light.light_energy = 1.6
	_underglow_light.shadow_enabled = false
	add_child(_underglow_light)

	# Supersonic wind ring around nose
	_supersonic_ring = MeshInstance3D.new()
	_supersonic_ring.name = "SupersonicRing"
	var tm := TorusMesh.new()
	tm.inner_radius = 1.25
	tm.outer_radius = 1.38
	tm.rings = 24
	tm.ring_segments = 8
	_supersonic_ring.mesh = tm
	_supersonic_ring.rotation.x = PI * 0.5
	_supersonic_ring.position = Vector3(0.0, 0.12, -1.65)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(0.75, 0.94, 1.0, 0.42)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_supersonic_ring.material_override = smat
	_supersonic_ring.visible = false
	_supersonic_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_supersonic_ring)


func _collect_wheels() -> void:
	var ray_names: Array[String] = ["RayFL", "RayFR", "RayRL", "RayRR"]
	var vis_names: Array[String] = ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]
	for i in range(4):
		var ray := get_node_or_null("WheelRaycasts/" + ray_names[i]) as RayCast3D
		if ray != null:
			ray.add_exception(self)
			ray.collision_mask = 1 # Arena only
			ray.target_position = Vector3(0.0, -rest_length - wheel_radius, 0.0)
			ray.enabled = true
			_raycasts.append(ray)
		var vis := get_node_or_null("BodyMesh/" + vis_names[i]) as Node3D
		if vis != null:
			_wheel_visuals.append(vis)
			_wheel_rest_local_y.append(vis.position.y)
			var rim := vis.get_node_or_null("Rim") as MeshInstance3D
			if rim != null:
				rim.material_override = _rim_mat


func apply_car_config() -> void:
	if use_player_config:
		var cfg: Dictionary = GameSettings.car_config
		var body_col: Color = cfg.get("body_color", Color(0.14, 0.48, 0.98))
		var accent_col: Color = cfg.get("accent_color", Color(0.08, 0.16, 0.30))
		var rim_col: Color = cfg.get("rim_color", Color(0.75, 0.88, 1.0))
		var glow_on: bool = bool(cfg.get("underglow_enabled", true))
		var glow_col: Color = cfg.get("underglow_color", Color(0.20, 0.78, 1.0))
		var spoiler_style: int = int(cfg.get("spoiler_style", 1))
		var body_style: int = int(cfg.get("body_style", 0))
		var decal_style: int = int(cfg.get("decal_style", 0))
		var boost_trail_idx: int = int(cfg.get("boost_trail", 0))
		eff_wheel_scale = clampf(float(cfg.get("wheel_scale", 1.0)), 0.85, 1.25)

		_body_mat.albedo_color = body_col
		_accent_mat.albedo_color = accent_col
		_rim_mat.albedo_color = rim_col
		_apply_underglow(glow_on, glow_col)
		_apply_spoiler(spoiler_style)
		_apply_body_and_decal(body_style, decal_style)
		_apply_boost_trail(boost_trail_idx)

		# Dynamic tuning + upgrades
		var upg_eng: int = int(cfg.get("upg_engine", 1)) - 1
		var upg_bst: int = int(cfg.get("upg_boost", 1)) - 1
		var upg_hnd: int = int(cfg.get("upg_handling", 1)) - 1
		var upg_bmp: int = int(cfg.get("upg_bumper", 1)) - 1
		var upg_air: int = int(cfg.get("upg_air", 1)) - 1

		eff_engine_force = engine_force * (1.0 + upg_eng * 0.10)
		eff_max_drive_speed = max_drive_speed * (1.0 + upg_eng * 0.065)
		eff_max_boost_speed = max_boost_speed * (1.0 + upg_bst * 0.06)
		eff_boost_force = boost_force * (1.0 + upg_bst * 0.09)
		eff_boost_drain = boost_drain_rate * (1.0 - upg_bst * 0.065)
		eff_susp_stiffness = spring_stiffness * clampf(float(cfg.get("susp_stiffness", 1.0)), 0.7, 1.4)
		eff_rest_length = rest_length + clampf(float(cfg.get("ride_height", 0.0)), -0.12, 0.18)
		var sens: float = clampf(float(GameSettings.controls.get("steer_sensitivity", 1.0)), 0.6, 1.6)
		eff_steer_torque = steer_torque * clampf(float(cfg.get("steer_tuning", 1.0)), 0.7, 1.5) * sens * (1.0 + upg_hnd * 0.06)
		eff_lateral_grip = lateral_grip * clampf(float(cfg.get("grip_tuning", 1.0)), 0.6, 1.4) * (1.0 + upg_hnd * 0.08)
		eff_jump_force = jump_force * clampf(float(cfg.get("jump_tuning", 1.0)), 0.85, 1.3)
		eff_hit_multiplier = hit_multiplier * (1.0 + upg_bmp * 0.10)
		eff_air_mult = (1.0 + upg_air * 0.11) * clampf(float(GameSettings.controls.get("air_sensitivity", 1.05)), 0.5, 2.0)
	else:
		# Teammate/opponent car styled with its assigned side color & balanced baseline stats
		var tb_col: Color = GameSettings.team_a_color if team_side == "a" else GameSettings.team_b_color
		_body_mat.albedo_color = tb_col
		_accent_mat.albedo_color = tb_col.darkened(0.62)
		_rim_mat.albedo_color = tb_col.lightened(0.45)
		_apply_underglow(true, tb_col)
		_apply_spoiler(2)
		eff_wheel_scale = 1.0
		eff_engine_force = engine_force
		eff_max_drive_speed = max_drive_speed
		eff_max_boost_speed = max_boost_speed
		eff_boost_force = boost_force
		eff_boost_drain = boost_drain_rate
		eff_susp_stiffness = spring_stiffness
		eff_rest_length = rest_length
		eff_steer_torque = steer_torque
		eff_lateral_grip = lateral_grip
		eff_jump_force = jump_force
		eff_hit_multiplier = hit_multiplier
		eff_air_mult = 1.0

	for ray: RayCast3D in _raycasts:
		ray.target_position = Vector3(0.0, -eff_rest_length - wheel_radius * eff_wheel_scale, 0.0)
	for w: Node3D in _wheel_visuals:
		w.scale = Vector3.ONE * eff_wheel_scale


func _apply_underglow(enabled: bool, color: Color) -> void:
	if _underglow_mesh != null:
		_underglow_mesh.visible = enabled
		_underglow_mat.albedo_color = color
	if _underglow_light != null:
		var q: int = int(GameSettings.graphics.get("quality", 1))
		# Optimize 5v5 / 7v7 FPS: skip extra OmniLight3D on low quality or non-player cars on medium
		var allow_light: bool = enabled and (q >= 2 or (q == 1 and use_player_config))
		_underglow_light.visible = allow_light
		_underglow_light.light_color = color


func _apply_body_and_decal(body_style: int, decal_style: int) -> void:
	if chassis_mesh != null:
		match clampi(body_style, 0, 3):
			0: # Sports
				chassis_mesh.scale = Vector3(1.0, 1.0, 1.0)
			1: # Muscle GT (wider, slightly longer)
				chassis_mesh.scale = Vector3(1.08, 1.06, 1.08)
			2: # Hypercar (sleek, low, wide)
				chassis_mesh.scale = Vector3(1.12, 0.84, 1.06)
			3: # Power Truck (tall, boxy)
				chassis_mesh.scale = Vector3(1.14, 1.28, 1.10)
	if hood_mesh != null:
		hood_mesh.visible = (decal_style != 0)
		match clampi(decal_style, 0, 3):
			1: # Racing Stripes
				hood_mesh.scale = Vector3(0.45, 1.0, 1.15)
				_accent_mat.emission_enabled = false
			2: # Flame Hood
				hood_mesh.scale = Vector3(0.95, 1.0, 0.85)
				_accent_mat.emission_enabled = true
				_accent_mat.emission = Color(1.0, 0.38, 0.08)
				_accent_mat.emission_energy_multiplier = 0.65
			3: # Cyber Lines
				hood_mesh.scale = Vector3(1.02, 1.0, 0.55)
				_accent_mat.emission_enabled = true
				_accent_mat.emission = Color(0.18, 0.92, 1.0)
				_accent_mat.emission_energy_multiplier = 1.1
			_:
				_accent_mat.emission_enabled = false


func _apply_boost_trail(trail_idx: int) -> void:
	var colors: Array[Color] = [
		Color(1.0, 0.52, 0.12), # Plasma Orange
		Color(0.22, 0.78, 1.0), # Blue Ion
		Color(0.18, 0.95, 0.45), # Emerald Nitro
		Color(1.0, 0.86, 0.18), # Solar Gold
		Color(0.96, 0.24, 0.88), # Cyber Magenta
	]
	var tc: Color = colors[clampi(trail_idx, 0, colors.size() - 1)]
	if boost_particles != null:
		boost_particles.color = tc
	if thruster_glow != null:
		var tmat := thruster_glow.material_override as StandardMaterial3D
		if tmat != null:
			tmat.emission = tc
			tmat.albedo_color = tc


func _apply_spoiler(style: int) -> void:
	if spoiler_wing == null or spoiler_strut_l == null or spoiler_strut_r == null:
		return
	match style:
		0: # None
			spoiler_wing.visible = false
			spoiler_strut_l.visible = false
			spoiler_strut_r.visible = false
		1: # Street
			spoiler_wing.visible = true
			spoiler_strut_l.visible = true
			spoiler_strut_r.visible = true
			spoiler_wing.scale = Vector3(1.0, 1.0, 1.0)
			spoiler_wing.position = Vector3(0.0, 0.68, 1.72)
		2: # GT Wing
			spoiler_wing.visible = true
			spoiler_strut_l.visible = true
			spoiler_strut_r.visible = true
			spoiler_wing.scale = Vector3(1.18, 1.2, 1.35)
			spoiler_wing.position = Vector3(0.0, 0.84, 1.82)
		3: # Aero Twin
			spoiler_wing.visible = true
			spoiler_strut_l.visible = true
			spoiler_strut_r.visible = true
			spoiler_wing.scale = Vector3(1.26, 0.85, 1.65)
			spoiler_wing.position = Vector3(0.0, 0.76, 1.85)


func _unhandled_input(event: InputEvent) -> void:
	if control_mode == "p1" and event.is_action_pressed("ball_cam_toggle"):
		toggle_ball_cam()


func toggle_ball_cam() -> void:
	ball_cam_active = not ball_cam_active
	camera_mode_changed.emit(ball_cam_active)


func _physics_process(delta: float) -> void:
	if control_mode == "remote":
		_update_wheel_visuals(delta, linear_velocity.dot(-global_transform.basis.z), 0.0)
		return

	if _hit_cooldown_timer > 0.0:
		_hit_cooldown_timer -= delta
	if _is_dodging_timer > 0.0:
		_is_dodging_timer -= delta

	var throttle: float = 0.0
	var reverse: float = 0.0
	var steer: float = 0.0
	var pitch_input: float = 0.0
	var handbrake: bool = false
	var wants_boost: bool = false
	var jump_pressed: bool = false

	if input_enabled:
		match control_mode:
			"p1":
				var dz: float = clampf(float(GameSettings.controls.get("deadzone", 0.14)), 0.04, 0.35)
				throttle = Input.get_action_strength("throttle")
				reverse = Input.get_action_strength("reverse")
				var raw_steer: float = Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
				steer = 0.0 if absf(raw_steer) < dz else signf(raw_steer) * clampf((absf(raw_steer) - dz) / (1.0 - dz), 0.0, 1.0)
				var stick_pitch: float = Input.get_action_strength("air_pitch_up") - Input.get_action_strength("air_pitch_down")
				pitch_input = stick_pitch if absf(stick_pitch) > dz else (reverse - throttle)
				handbrake = Input.is_action_pressed("handbrake")
				wants_boost = Input.is_action_pressed("boost")
				jump_pressed = Input.is_action_just_pressed("jump")
			"p2":
				throttle = Input.get_action_strength("p2_throttle")
				reverse = Input.get_action_strength("p2_reverse")
				steer = Input.get_action_strength("p2_steer_right") - Input.get_action_strength("p2_steer_left")
				pitch_input = reverse - throttle
				handbrake = Input.is_action_pressed("p2_handbrake")
				wants_boost = Input.is_action_pressed("p2_boost")
				jump_pressed = Input.is_action_just_pressed("p2_jump")
			"ai":
				_ai_driver.difficulty = GameSettings.ai_difficulty
				_ai_driver.role = ai_role
				_ai_driver.lane_offset_x = ai_lane_offset
				var ai_in: Dictionary = _ai_driver.compute_inputs(self, ball_ref, attack_goal_z)
				throttle = float(ai_in["throttle"])
				reverse = float(ai_in["reverse"])
				steer = float(ai_in["steer"])
				pitch_input = float(ai_in["pitch"])
				handbrake = bool(ai_in["handbrake"])
				wants_boost = bool(ai_in["boost"])
				var ai_jump_now: bool = bool(ai_in["jump"])
				jump_pressed = ai_jump_now and not _prev_ai_jump
				_prev_ai_jump = ai_jump_now

	apply_central_force(Vector3.DOWN * extra_gravity * mass)

	_apply_suspension()

	var forward_dir: Vector3 = -global_transform.basis.z
	var right_dir: Vector3 = global_transform.basis.x
	var up_dir: Vector3 = global_transform.basis.y
	var forward_speed: float = linear_velocity.dot(forward_dir)
	var lateral_speed: float = linear_velocity.dot(right_dir)

	if is_grounded:
		_coyote_timer = coyote_time
		_can_double_jump = false
		_double_jump_timer = 0.0
		angular_damp = 3.25
		# Wall-adhesion downforce so curved fillets and walls feel grippy
		if grounded_wheels >= 2 and up_dir.y < 0.92 and absf(forward_speed) > 8.0:
			apply_central_force(-up_dir * wall_adhesion_force)
	else:
		_coyote_timer = maxf(_coyote_timer - delta, 0.0)
		if _can_double_jump:
			_double_jump_timer -= delta
			if _double_jump_timer <= 0.0:
				_can_double_jump = false
		angular_damp = 1.85

	if is_grounded:
		var drive_input: float = throttle - reverse
		if absf(drive_input) > 0.01:
			var force_mag: float = eff_engine_force if drive_input > 0.0 else reverse_force
			var cap: float = eff_max_boost_speed if is_boosting else eff_max_drive_speed
			if (drive_input > 0.0 and forward_speed < cap) or (drive_input < 0.0 and forward_speed > -cap * 0.62):
				apply_central_force(forward_dir * drive_input * force_mag)

		var grip: float = handbrake_grip if handbrake else eff_lateral_grip
		var lateral_counter: Vector3 = -right_dir * lateral_speed * grip * mass * 0.145
		apply_central_force(lateral_counter)

		# Speed-sensitive steering curve (agile at low speed, steady at top speed)
		if absf(steer) > 0.01:
			var steer_sign: float = -1.0 if forward_speed < -1.5 else 1.0
			var spd_abs: float = absf(forward_speed)
			var low_factor: float = clampf(spd_abs / 4.2, 0.48, 1.0)
			var high_stability: float = lerpf(1.0, 0.68, clampf((spd_abs - 18.0) / 24.0, 0.0, 1.0))
			var slide_bonus: float = 1.52 if handbrake else 1.0
			apply_torque(up_dir * (-steer * steer_sign * eff_steer_torque * low_factor * high_stability * slide_bonus))
	else:
		# Air control with upgrade multiplier
		if absf(pitch_input) > 0.05:
			apply_torque_impulse(right_dir * pitch_input * air_pitch_torque_impulse * eff_air_mult * delta * 60.0)
		if absf(steer) > 0.05:
			if handbrake:
				apply_torque_impulse(forward_dir * steer * air_roll_torque_impulse * eff_air_mult * delta * 60.0)
			else:
				apply_torque_impulse(up_dir * -steer * air_yaw_torque_impulse * eff_air_mult * delta * 60.0)

	if jump_pressed:
		if _coyote_timer > 0.0:
			if up_dir.y < 0.25:
				apply_central_impulse(Vector3.UP * eff_jump_force * 0.78)
				apply_torque_impulse(forward_dir * 820.0)
			else:
				apply_central_impulse(Vector3.UP * eff_jump_force)
			_coyote_timer = 0.0
			_can_double_jump = true
			_double_jump_timer = double_jump_window
			jumped.emit(false)
		elif _can_double_jump and _double_jump_timer > 0.0:
			_execute_double_jump(steer, throttle - reverse, forward_dir, right_dir)
			_can_double_jump = false
			_double_jump_timer = 0.0
			jumped.emit(true)

	_update_boost(delta, wants_boost, forward_dir)

	var total_speed: float = linear_velocity.length()
	var hard_cap: float = eff_max_boost_speed if is_boosting else eff_max_drive_speed + 10.5
	if total_speed > hard_cap:
		linear_velocity = linear_velocity.normalized() * hard_cap
		total_speed = hard_cap

	is_supersonic = total_speed > 33.5
	if _supersonic_ring != null:
		_supersonic_ring.visible = is_supersonic
		if is_supersonic:
			_supersonic_ring.rotate_y(delta * 4.5)

	_update_wheel_visuals(delta, forward_speed, steer)


func _apply_suspension() -> void:
	grounded_wheels = 0
	var up_dir: Vector3 = global_transform.basis.y
	var r_scaled: float = wheel_radius * eff_wheel_scale
	var max_ray_len: float = eff_rest_length + r_scaled

	for i in range(_raycasts.size()):
		var ray: RayCast3D = _raycasts[i]
		ray.force_raycast_update()
		var visual_offset_y: float = -eff_rest_length
		if ray.is_colliding():
			grounded_wheels += 1
			var hit_point: Vector3 = ray.get_collision_point()
			var dist: float = ray.global_position.distance_to(hit_point)
			var compression: float = clampf((max_ray_len - dist) / eff_rest_length, 0.0, 1.35)
			var rel_pos: Vector3 = ray.global_position - global_position
			var point_vel: Vector3 = linear_velocity + angular_velocity.cross(rel_pos)
			var spring_vel: float = point_vel.dot(up_dir)
			var force_mag: float = clampf(compression * eff_susp_stiffness - spring_vel * spring_damping, 0.0, max_suspension_force)
			apply_force(up_dir * force_mag, rel_pos)
			visual_offset_y = -(dist - r_scaled)

		if i < _wheel_visuals.size():
			var w: Node3D = _wheel_visuals[i]
			var wheel_delta: float = clampf(visual_offset_y + eff_rest_length * 0.5, -0.36, 0.24)
			w.position.y = lerpf(w.position.y, _wheel_rest_local_y[i] + wheel_delta, 0.38)

	is_grounded = grounded_wheels > 0


func _execute_double_jump(steer: float, drive_dir: float, forward_dir: Vector3, right_dir: Vector3) -> void:
	var dir_input := Vector2(steer, drive_dir)
	if dir_input.length() > 0.25:
		dir_input = dir_input.normalized()
		var horiz_fwd := Vector3(forward_dir.x, 0.0, forward_dir.z).normalized()
		var horiz_right := Vector3(right_dir.x, 0.0, right_dir.z).normalized()
		var dodge_vec: Vector3 = (horiz_fwd * dir_input.y + horiz_right * dir_input.x).normalized()
		apply_central_impulse(dodge_vec * dodge_impulse * eff_air_mult + Vector3.UP * double_jump_force * 0.44)
		var spin_axis: Vector3 = Vector3.UP.cross(dodge_vec).normalized()
		apply_torque_impulse(spin_axis * dodge_spin_impulse * eff_air_mult)
		_is_dodging_timer = 0.55
	else:
		apply_central_impulse(Vector3.UP * double_jump_force)


func _update_boost(delta: float, wants_boost: bool, forward_dir: Vector3) -> void:
	var prev_boost: float = boost_meter
	if wants_boost and boost_meter > 0.2:
		is_boosting = true
		boost_meter = maxf(boost_meter - eff_boost_drain * delta, 0.0)
		apply_central_force(forward_dir * eff_boost_force)
	else:
		is_boosting = false

	if not is_equal_approx(prev_boost, boost_meter):
		boost_changed.emit(boost_meter)

	if boost_particles != null:
		boost_particles.emitting = is_boosting
	if thruster_glow != null:
		var mat := thruster_glow.material_override as StandardMaterial3D
		if mat != null:
			mat.emission_energy_multiplier = 5.2 if is_boosting else 0.75


func _update_wheel_visuals(delta: float, forward_speed: float, steer: float) -> void:
	var r_scaled: float = maxf(wheel_radius * eff_wheel_scale, 0.1)
	_wheel_spin_angle -= (forward_speed / r_scaled) * delta
	for i in range(_wheel_visuals.size()):
		var w: Node3D = _wheel_visuals[i]
		var yaw: float = -steer * max_steer_angle if i < 2 else 0.0
		w.rotation = Vector3(_wheel_spin_angle, yaw, 0.0)


func _on_bumper_body_entered(body: Node3D) -> void:
	if _hit_cooldown_timer > 0.0:
		return
	if not (body is RigidBody3D):
		return
	var ball := body as RigidBody3D
	if not ball.is_in_group("ball"):
		return

	_hit_cooldown_timer = hit_cooldown
	var hit_dir: Vector3 = (ball.global_position - global_position).normalized()
	var base_speed: float = clampf(linear_velocity.length(), 6.5, 50.0)
	var mult: float = eff_hit_multiplier
	if is_boosting or _is_dodging_timer > 0.0:
		mult *= boost_hit_bonus
	var impact_force: float = base_speed * mult
	ball.apply_central_impulse(hit_dir * impact_force + Vector3.UP * lift_force)
	var contact_pos: Vector3 = (global_position + ball.global_position) * 0.5
	if ball.has_method("notify_hit"):
		ball.notify_hit(base_speed, contact_pos, owner_slot)


func add_boost(amount: float) -> bool:
	if boost_meter >= max_boost - 0.1:
		return false
	boost_meter = minf(boost_meter + amount, max_boost)
	boost_changed.emit(boost_meter)
	return true


func reset_car(pos_transform: Transform3D = Transform3D()) -> void:
	var target: Transform3D = _spawn_transform if pos_transform == Transform3D() else pos_transform
	# Reset transform AND velocities directly in PhysicsServer3D so Jolt drops all residual momentum
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, target)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	global_transform = target
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	sleeping = false
	_coyote_timer = 0.0
	_can_double_jump = false
	_double_jump_timer = 0.0
	_hit_cooldown_timer = 0.0
	_is_dodging_timer = 0.0
	_prev_ai_jump = false
	is_boosting = false
	is_supersonic = false
	boost_meter = max_boost
	if boost_particles != null:
		boost_particles.emitting = false
	if _supersonic_ring != null:
		_supersonic_ring.visible = false
	boost_changed.emit(boost_meter)
