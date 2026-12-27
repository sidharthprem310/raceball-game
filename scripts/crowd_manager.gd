class_name CrowdManager
extends Node3D
## High-performance cheering stadium audience using MultiMeshInstance3D (minimal draw calls).
## Blue fans fill the +Z half; Orange fans fill the -Z half.
## Reacts dynamically to close shots, goals (celebration + confetti), and displays
## motivating chants on floating Label3D stadium ribbons for the next goal.

const TEAM_BLUE_CHANTS: Array[String] = [
	"GO BLUE! NEXT GOAL!",
	"DEFEND & BOOST BLUE!",
	"BLUE POWER! PUSH UP!",
	"EYES ON THE BALL, BLUE!",
	"YOU GOT THIS, BLUE!",
]

const TEAM_ORANGE_CHANTS: Array[String] = [
	"GO ORANGE! COMEBACK!",
	"NEXT GOAL IS YOURS!",
	"BOOST & STRIKE, ORANGE!",
	"KEEP FIGHTING, ORANGE!",
	"RALLY NOW, ORANGE!",
]

const BLUE_CELEBRATE_LINES: Array[String] = [
	"BLUEEE!! WHAT A GOAL!",
	"UNSTOPPABLE BLUE!!",
	"ROAR FOR TEAM BLUE!!",
]

const ORANGE_CELEBRATE_LINES: Array[String] = [
	"ORANGE!! BOOM!!",
	"TEAM ORANGE ON FIRE!!",
	"GOALS FOR ORANGE!!",
]

@export var pitch_half_width: float = 32.0
@export var pitch_length: float = 96.0
@export var density_level: int = 1 # 0=Low, 1=Normal, 2=Packed, 3=Championship

var _blue_mm: MultiMeshInstance3D
var _orange_mm: MultiMeshInstance3D
var _blue_flags_mm: MultiMeshInstance3D
var _orange_flags_mm: MultiMeshInstance3D

var _blue_bases: Array[Vector3] = []
var _orange_bases: Array[Vector3] = []
var _blue_phases: Array[float] = []
var _orange_phases: Array[float] = []
var _blue_facing: Array[float] = []
var _orange_facing: Array[float] = []

var _blue_energy: float = 0.25 # 0..1 excitement level
var _orange_energy: float = 0.25
var _blue_cheer_timer: float = 0.0
var _orange_cheer_timer: float = 0.0
var _chant_timer: float = 0.0
var _time: float = 0.0
var _anim_accum: float = 0.0

var _chant_label_blue: Label3D
var _chant_label_orange: Label3D
var _confetti_blue: CPUParticles3D
var _confetti_orange: CPUParticles3D


func _ready() -> void:
	var dims: Dictionary = GameSettings.get_field_dimensions()
	pitch_half_width = float(dims.get("width", 64.0)) * 0.5
	pitch_length = float(dims.get("length", 96.0))
	density_level = GameSettings.mp_crowd_density
	_build_crowd_data()
	_create_multimeshes()
	_create_confetti_bursts()
	_create_chant_ribbons()
	apply_team_colors()
	GameSettings.team_colors_changed.connect(apply_team_colors)
	show_chant("blue", "LET'S GO %s!" % GameSettings.team_a_name, 4.0)
	show_chant("orange", "LET'S GO %s!" % GameSettings.team_b_name, 4.0)


func configure_stadium(half_w: float, p_len: float, new_density: int) -> void:
	pitch_half_width = half_w
	pitch_length = p_len
	density_level = clampi(new_density, 0, 3)
	for child: Node in get_children().duplicate():
		remove_child(child)
		child.queue_free()
	_blue_bases.clear()
	_orange_bases.clear()
	_blue_phases.clear()
	_orange_phases.clear()
	_blue_facing.clear()
	_orange_facing.clear()
	_build_crowd_data()
	_create_multimeshes()
	_create_confetti_bursts()
	_create_chant_ribbons()
	apply_team_colors()


func apply_team_colors() -> void:
	var ca: Color = GameSettings.team_a_color
	var cb: Color = GameSettings.team_b_color
	if _blue_mm != null:
		var bm := _blue_mm.material_override as StandardMaterial3D
		if bm != null:
			bm.albedo_color = ca
			bm.emission = ca.darkened(0.18)
	if _orange_mm != null:
		var om := _orange_mm.material_override as StandardMaterial3D
		if om != null:
			om.albedo_color = cb
			om.emission = cb.darkened(0.18)
	if _blue_flags_mm != null:
		var bfm := _blue_flags_mm.material_override as StandardMaterial3D
		if bfm != null:
			bfm.albedo_color = ca.lightened(0.28)
	if _orange_flags_mm != null:
		var ofm := _orange_flags_mm.material_override as StandardMaterial3D
		if ofm != null:
			ofm.albedo_color = cb.lightened(0.28)
	if _confetti_blue != null:
		var cbm := _confetti_blue.material_override as StandardMaterial3D
		if cbm != null:
			cbm.albedo_color = ca
	if _confetti_orange != null:
		var com := _confetti_orange.material_override as StandardMaterial3D
		if com != null:
			com.albedo_color = cb
	if _chant_label_blue != null:
		_chant_label_blue.modulate = ca.lightened(0.25)
	if _chant_label_orange != null:
		_chant_label_orange.modulate = cb.lightened(0.25)


func reset_crowd() -> void:
	_blue_cheer_timer = 0.0
	_orange_cheer_timer = 0.0
	_blue_energy = 0.25
	_orange_energy = 0.25
	_chant_timer = 0.0
	if _chant_label_blue != null:
		_chant_label_blue.visible = false
	if _chant_label_orange != null:
		_chant_label_orange.visible = false
	if _confetti_blue != null:
		_confetti_blue.emitting = false
	if _confetti_orange != null:
		_confetti_orange.emitting = false


func _build_crowd_data() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42077
	var side_signs: Array[float] = [-1.0, 1.0]
	var max_z: float = pitch_length * 0.5 - 9.0
	var tiers: int = 2 if density_level == 0 else (3 if density_level <= 2 else 4)
	var z_step: float = 4.6 if density_level == 0 else (3.3 if density_level == 1 else (2.4 if density_level == 2 else 1.85))

	for sx: float in side_signs:
		var face_yaw: float = -PI * 0.5 if sx > 0.0 else PI * 0.5
		for tier in range(tiers):
			var dist: float = pitch_half_width + 8.5 + float(tier) * 5.2
			var top_y: float = 4.2 + float(tier) * 4.4
			var z_pos: float = -max_z
			while z_pos <= max_z:
				if absf(z_pos) > 1.8:
					var jitter_x: float = rng.randf_range(-1.4, 1.4)
					var jitter_z: float = rng.randf_range(-0.6, 0.6)
					var seat := Vector3(sx * dist + jitter_x, top_y + 0.85, z_pos + jitter_z)
					var phase: float = rng.randf_range(0.0, TAU)
					if z_pos > 0.0:
						_blue_bases.append(seat)
						_blue_phases.append(phase)
						_blue_facing.append(face_yaw)
					else:
						_orange_bases.append(seat)
						_orange_phases.append(phase)
						_orange_facing.append(face_yaw)
				z_pos += z_step


func _create_multimeshes() -> void:
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.42
	body_mesh.height = 1.6
	body_mesh.radial_segments = 6
	body_mesh.rings = 2

	var blue_mat := StandardMaterial3D.new()
	blue_mat.albedo_color = Color(0.22, 0.60, 1.0)
	blue_mat.emission_enabled = true
	blue_mat.emission = Color(0.14, 0.44, 0.96)
	blue_mat.emission_energy_multiplier = 0.42
	blue_mat.roughness = 0.55

	var orange_mat := StandardMaterial3D.new()
	orange_mat.albedo_color = Color(1.0, 0.52, 0.14)
	orange_mat.emission_enabled = true
	orange_mat.emission = Color(0.95, 0.42, 0.08)
	orange_mat.emission_energy_multiplier = 0.42
	orange_mat.roughness = 0.55

	var flag_mesh := BoxMesh.new()
	flag_mesh.size = Vector3(0.18, 0.72, 0.18)

	var blue_flag_mat := StandardMaterial3D.new()
	blue_flag_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blue_flag_mat.albedo_color = Color(0.42, 0.88, 1.0)

	var orange_flag_mat := StandardMaterial3D.new()
	orange_flag_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	orange_flag_mat.albedo_color = Color(1.0, 0.82, 0.24)

	_blue_mm = _make_mm("BlueCrowd", body_mesh, blue_mat, _blue_bases.size())
	_orange_mm = _make_mm("OrangeCrowd", body_mesh, orange_mat, _orange_bases.size())
	_blue_flags_mm = _make_mm("BlueFlags", flag_mesh, blue_flag_mat, _blue_bases.size())
	_orange_flags_mm = _make_mm("OrangeFlags", flag_mesh, orange_flag_mat, _orange_bases.size())


func _make_mm(node_name: String, mesh_res: Mesh, mat: Material, count: int) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh_res
	mm.instance_count = count
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


func _create_confetti_bursts() -> void:
	_confetti_blue = _make_confetti("BlueConfetti", Color(0.28, 0.72, 1.0), Vector3(0.0, 14.0, 22.0))
	_confetti_orange = _make_confetti("OrangeConfetti", Color(1.0, 0.56, 0.16), Vector3(0.0, 14.0, -22.0))


func _make_confetti(node_name: String, color: Color, pos: Vector3) -> CPUParticles3D:
	var cp := CPUParticles3D.new()
	cp.name = node_name
	cp.position = pos
	cp.emitting = false
	cp.one_shot = true
	cp.explosiveness = 0.85
	cp.amount = 90
	cp.lifetime = 2.4
	var cm := BoxMesh.new()
	cm.size = Vector3(0.45, 0.45, 0.12)
	cp.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	cp.material_override = mat
	cp.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	cp.emission_box_extents = Vector3(38.0, 1.5, 16.0)
	cp.direction = Vector3(0.0, 1.0, 0.0)
	cp.spread = 45.0
	cp.initial_velocity_min = 8.0
	cp.initial_velocity_max = 19.0
	cp.gravity = Vector3(0.0, -9.0, 0.0)
	add_child(cp)
	return cp


func _create_chant_ribbons() -> void:
	# Floating glowing crowd chant boards positioned above the stands facing the pitch
	_chant_label_blue = _make_chant_label("BlueChant", Color(0.38, 0.82, 1.0), Vector3(-pitch_half_width - 10.0, 18.8, 19.0), PI * 0.5)
	_chant_label_orange = _make_chant_label("OrangeChant", Color(1.0, 0.62, 0.20), Vector3(pitch_half_width + 10.0, 18.8, -19.0), -PI * 0.5)


func _make_chant_label(node_name: String, col: Color, pos: Vector3, yaw: float) -> Label3D:
	var lbl := Label3D.new()
	lbl.name = node_name
	lbl.position = pos
	lbl.rotation = Vector3(0.0, yaw, 0.0)
	lbl.font_size = 76
	lbl.outline_size = 16
	lbl.modulate = col
	lbl.pixel_size = 0.025
	lbl.visible = false
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(lbl)
	return lbl


func celebrate_goal(scoring_team: String) -> void:
	if scoring_team == "blue":
		_blue_cheer_timer = 4.2
		_blue_energy = 1.0
		_orange_energy = 0.45
		if _confetti_blue != null:
			_confetti_blue.restart()
			_confetti_blue.emitting = true
		var a_name: String = GameSettings.team_a_name
		var b_name: String = GameSettings.team_b_name
		show_chant("blue", "GO %s!! WHAT A GOAL!" % a_name, 3.6)
		show_chant("orange", "COMEBACK %s! NEXT GOAL!" % b_name, 4.0)
	else:
		_orange_cheer_timer = 4.2
		_orange_energy = 1.0
		_blue_energy = 0.45
		if _confetti_orange != null:
			_confetti_orange.restart()
			_confetti_orange.emitting = true
		var a_name: String = GameSettings.team_a_name
		var b_name: String = GameSettings.team_b_name
		show_chant("orange", "GO %s!! BOOM!" % b_name, 3.6)
		show_chant("blue", "PUSH UP %s! NEXT GOAL!" % a_name, 4.0)


func motivate_team(team: String) -> void:
	if team == "blue":
		_blue_energy = maxf(_blue_energy, 0.72)
		show_chant("blue", "GO %s! NEXT GOAL!" % GameSettings.team_a_name, 3.2)
	else:
		_orange_energy = maxf(_orange_energy, 0.72)
		show_chant("orange", "RALLY %s! BOOST & STRIKE!" % GameSettings.team_b_name, 3.2)


func set_ball_hype(ball_z: float) -> void:
	# Fans bounce harder as the ball gets close to the opponent's goal!
	if _blue_cheer_timer <= 0.0:
		var blue_hype: float = clampf((-ball_z - 14.0) / 34.0, 0.0, 1.0)
		_blue_energy = lerpf(_blue_energy, 0.25 + blue_hype * 0.65, 0.08)
	if _orange_cheer_timer <= 0.0:
		var org_hype: float = clampf((ball_z - 14.0) / 34.0, 0.0, 1.0)
		_orange_energy = lerpf(_orange_energy, 0.25 + org_hype * 0.65, 0.08)


func show_chant(team: String, text: String, duration: float) -> void:
	if team == "blue" and _chant_label_blue != null:
		_chant_label_blue.text = text
		_chant_label_blue.visible = true
	elif team == "orange" and _chant_label_orange != null:
		_chant_label_orange.text = text
		_chant_label_orange.visible = true
	_chant_timer = maxf(_chant_timer, duration)


func _process(delta: float) -> void:
	_time += delta
	if _blue_cheer_timer > 0.0:
		_blue_cheer_timer -= delta
	if _orange_cheer_timer > 0.0:
		_orange_cheer_timer -= delta
	if _chant_timer > 0.0:
		_chant_timer -= delta
		if _chant_timer <= 0.0:
			if _chant_label_blue != null:
				_chant_label_blue.visible = false
			if _chant_label_orange != null:
				_chant_label_orange.visible = false

	var q: int = int(GameSettings.graphics.get("quality", 1))
	var step_interval: float = 0.05 if q <= 1 else (0.033 if q == 2 else 0.0)
	_anim_accum += delta
	if step_interval > 0.0 and _anim_accum < step_interval:
		return
	_anim_accum = 0.0
	_animate_team(_blue_mm, _blue_flags_mm, _blue_bases, _blue_phases, _blue_facing, _blue_energy, _blue_cheer_timer > 0.0)
	_animate_team(_orange_mm, _orange_flags_mm, _orange_bases, _orange_phases, _orange_facing, _orange_energy, _orange_cheer_timer > 0.0)


func _animate_team(
	body_mmi: MultiMeshInstance3D,
	flag_mmi: MultiMeshInstance3D,
	bases: Array[Vector3],
	phases: Array[float],
	facings: Array[float],
	energy: float,
	celebrating: bool
) -> void:
	if body_mmi == null or flag_mmi == null:
		return
	var mm: MultiMesh = body_mmi.multimesh
	var fmm: MultiMesh = flag_mmi.multimesh
	var speed: float = 11.0 if celebrating else lerpf(2.8, 7.2, energy)
	var amp: float = 1.15 if celebrating else lerpf(0.14, 0.58, energy)
	var flag_scale: float = 1.45 if celebrating else (0.95 if energy > 0.55 else 0.55)

	# Pulse crowd glow intensity when celebrating
	var mat := body_mmi.material_override as StandardMaterial3D
	if mat != null:
		mat.emission_energy_multiplier = (1.6 + sin(_time * 16.0) * 0.45) if celebrating else lerpf(0.35, 0.9, energy)

	for i in range(bases.size()):
		var p: float = phases[i]
		var bounce: float = absf(sin(_time * speed + p)) * amp
		var base_pos: Vector3 = bases[i]
		var yaw: float = facings[i]
		var sway: float = sin(_time * (speed * 0.5) + p) * (0.16 if celebrating else 0.06)
		var b := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, sway)
		mm.set_instance_transform(i, Transform3D(b, base_pos + Vector3(0.0, bounce, 0.0)))

		var wave_angle: float = sin(_time * (speed * 1.15) + p * 1.4) * (0.65 if celebrating else 0.32)
		var fb := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, wave_angle) * Basis.from_scale(Vector3.ONE * flag_scale)
		fmm.set_instance_transform(i, Transform3D(fb, base_pos + Vector3(0.0, bounce + 1.05, 0.0)))
