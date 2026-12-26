@tool
class_name PitchBuilder
extends StaticBody3D
## Builds the upgraded RaceBall stadium arena:
## - Direct-child StaticBody3D colliders (required by Godot 4 / Jolt Physics!)
## - Mowed turf stripes, glowing team trims, curved corner walls & floor fillets
## - Translucent glass walls with steel support ribs
## - Stadium seating stands, overhead floodlight towers, glowing LED panels & outer apron

@export var pitch_width: float = 64.0
@export var pitch_length: float = 96.0
@export var wall_height: float = 16.0
@export var corner_radius: float = 10.0
@export var corner_segments: int = 6
@export var fillet_radius: float = 3.0
@export var fillet_segments: int = 3
@export var goal_width: float = 16.0
@export var goal_height: float = 6.4
@export var goal_depth: float = 7.0
@export var rebuild: bool = false:
	set(value):
		if value and is_inside_tree():
			_build_pitch()

const GENERATED_NAME := "GeneratedGeometry"
const TEAM_A_COLOR := Color(0.18, 0.54, 1.0) # Blue (+Z goal, player defends)
const TEAM_B_COLOR := Color(1.0, 0.48, 0.12) # Orange (-Z goal, player attacks)

var _mat_wall_glass: StandardMaterial3D
var _mat_wall_trim_a: StandardMaterial3D
var _mat_wall_trim_b: StandardMaterial3D
var _mat_white_line: StandardMaterial3D
var _mat_goal_frame_a: StandardMaterial3D
var _mat_goal_frame_b: StandardMaterial3D
var _mat_goal_floor_a: StandardMaterial3D
var _mat_goal_floor_b: StandardMaterial3D
var _mat_ramp: StandardMaterial3D
var _mat_turf_a: StandardMaterial3D
var _mat_turf_b: StandardMaterial3D
var _mat_net: StandardMaterial3D
var _mat_apron: StandardMaterial3D
var _mat_pillar: StandardMaterial3D
var _mat_stand_dark: StandardMaterial3D
var _mat_stand_mid: StandardMaterial3D
var _mat_floodlight: StandardMaterial3D
var _mat_banner_cyan: StandardMaterial3D


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	var pm := PhysicsMaterial.new()
	pm.friction = 0.65
	pm.bounce = 0.25
	physics_material_override = pm
	if not Engine.is_editor_hint() and has_node("/root/GameSettings"):
		var gs := get_node("/root/GameSettings")
		if gs.has_method("get_field_dimensions"):
			var dims: Dictionary = gs.call("get_field_dimensions")
			pitch_width = float(dims.get("width", pitch_width))
			pitch_length = float(dims.get("length", pitch_length))
			wall_height = float(dims.get("wall_height", wall_height))
			goal_width = float(dims.get("goal_width", goal_width))
			goal_height = float(dims.get("goal_height", goal_height))
			goal_depth = float(dims.get("goal_depth", goal_depth))
			corner_radius = float(dims.get("corner_radius", corner_radius))
		if gs.has_signal("team_colors_changed"):
			gs.connect("team_colors_changed", _apply_live_team_colors)
	_build_pitch()


func apply_dimensions(dims: Dictionary) -> void:
	pitch_width = float(dims.get("width", pitch_width))
	pitch_length = float(dims.get("length", pitch_length))
	wall_height = float(dims.get("wall_height", wall_height))
	goal_width = float(dims.get("goal_width", goal_width))
	goal_height = float(dims.get("goal_height", goal_height))
	goal_depth = float(dims.get("goal_depth", goal_depth))
	corner_radius = float(dims.get("corner_radius", corner_radius))
	_build_pitch()


func _get_team_a_color() -> Color:
	if not Engine.is_editor_hint() and has_node("/root/GameSettings"):
		return get_node("/root/GameSettings").get("team_a_color") as Color
	return TEAM_A_COLOR


func _get_team_b_color() -> Color:
	if not Engine.is_editor_hint() and has_node("/root/GameSettings"):
		return get_node("/root/GameSettings").get("team_b_color") as Color
	return TEAM_B_COLOR


func _apply_live_team_colors() -> void:
	var ca: Color = _get_team_a_color()
	var cb: Color = _get_team_b_color()
	if _mat_wall_trim_a != null:
		_mat_wall_trim_a.albedo_color = ca
		_mat_wall_trim_a.emission = ca
	if _mat_wall_trim_b != null:
		_mat_wall_trim_b.albedo_color = cb
		_mat_wall_trim_b.emission = cb
	if _mat_goal_frame_a != null:
		_mat_goal_frame_a.emission = ca
	if _mat_goal_frame_b != null:
		_mat_goal_frame_b.emission = cb
	if _mat_goal_floor_a != null:
		_mat_goal_floor_a.emission = ca
	if _mat_goal_floor_b != null:
		_mat_goal_floor_b.emission = cb


func _init_materials() -> void:
	_mat_turf_a = _make_mat(Color(0.10, 0.37, 0.21), 0.84, 0.0)
	_mat_turf_b = _make_mat(Color(0.14, 0.46, 0.25), 0.84, 0.0)
	_mat_white_line = _make_emissive_mat(Color(0.96, 0.99, 1.0), Color(0.75, 0.88, 1.0), 0.65)

	_mat_wall_glass = StandardMaterial3D.new()
	_mat_wall_glass.albedo_color = Color(0.16, 0.28, 0.44, 0.20)
	_mat_wall_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_wall_glass.roughness = 0.14
	_mat_wall_glass.metallic = 0.30
	_mat_wall_glass.cull_mode = BaseMaterial3D.CULL_DISABLED

	_mat_ramp = _make_mat(Color(0.22, 0.30, 0.42), 0.48, 0.25)
	_mat_apron = _make_mat(Color(0.07, 0.10, 0.16), 0.90, 0.08)
	_mat_pillar = _make_mat(Color(0.19, 0.26, 0.36), 0.42, 0.55)
	_mat_stand_dark = _make_mat(Color(0.09, 0.13, 0.20), 0.88, 0.12)
	_mat_stand_mid = _make_mat(Color(0.13, 0.18, 0.28), 0.82, 0.18)
	_mat_floodlight = _make_emissive_mat(Color(0.96, 0.98, 1.0), Color(0.90, 0.95, 1.0), 3.4)
	_mat_banner_cyan = _make_emissive_mat(Color(0.18, 0.82, 1.0), Color(0.15, 0.78, 1.0), 1.8)

	var ca: Color = _get_team_a_color()
	var cb: Color = _get_team_b_color()
	_mat_wall_trim_a = _make_emissive_mat(ca, ca, 1.55)
	_mat_wall_trim_b = _make_emissive_mat(cb, cb, 1.55)
	_mat_goal_frame_a = _make_emissive_mat(ca.darkened(0.45), ca, 1.3)
	_mat_goal_frame_b = _make_emissive_mat(cb.darkened(0.45), cb, 1.3)
	_mat_goal_floor_a = _make_emissive_mat(ca.darkened(0.65), ca, 0.42)
	_mat_goal_floor_b = _make_emissive_mat(cb.darkened(0.65), cb, 0.42)

	_mat_net = StandardMaterial3D.new()
	_mat_net.albedo_color = Color(0.86, 0.94, 1.0, 0.22)
	_mat_net.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_net.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_net.roughness = 0.55


func _make_mat(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


func _make_emissive_mat(color: Color, emission: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.28
	m.metallic = 0.22
	m.emission_enabled = true
	m.emission = emission
	m.emission_energy_multiplier = energy
	return m


func _build_pitch() -> void:
	_init_materials()
	var old: Node = get_node_or_null(GENERATED_NAME)
	if old != null:
		remove_child(old)
		old.queue_free()

	for child: Node in get_children().duplicate():
		if child is CollisionShape3D and child.has_meta("pitch_generated"):
			remove_child(child)
			child.queue_free()

	var root := Node3D.new()
	root.name = GENERATED_NAME
	add_child(root)

	var safe_corner_radius: float = clampf(corner_radius, 0.0, minf(pitch_width, pitch_length) * 0.45)
	var safe_fillet_radius: float = clampf(fillet_radius, 0.0, minf(wall_height * 0.45, 6.0))
	var hw: float = pitch_width * 0.5
	var hl: float = pitch_length * 0.5
	var ghw: float = minf(goal_width * 0.5, maxf(hw - safe_corner_radius - 0.5, 1.0))
	var eff_goal_width: float = ghw * 2.0
	var wall_thick: float = 1.0
	var trim_low_y: float = safe_fillet_radius + 0.2
	var side_signs: Array[float] = [-1.0, 1.0]

	# 1. Ground collision slab (DIRECT child of Pitch StaticBody3D)
	_add_collider_only(
		Vector3(0.0, -0.5, 0.0),
		Vector3(pitch_width + 4.0, 1.0, pitch_length + goal_depth * 2.0 + 4.0),
		Vector3.ZERO
	)

	# Outer stadium apron
	_add_visual_box(root, Vector3(0.0, -0.09, 0.0), Vector3(pitch_width + 130.0, 0.1, pitch_length + 130.0), Vector3.ZERO, _mat_apron)

	# 2. Alternating mowed turf stripes
	var stripe_count: int = 12
	var stripe_len: float = pitch_length / float(stripe_count)
	for i in range(stripe_count):
		var z_center: float = -hl + stripe_len * (float(i) + 0.5)
		var mat: StandardMaterial3D = _mat_turf_a if i % 2 == 0 else _mat_turf_b
		_add_visual_box(root, Vector3(0.0, -0.02, z_center), Vector3(pitch_width, 0.04, stripe_len), Vector3.ZERO, mat)

	# Goal pocket floors
	_add_visual_box(root, Vector3(0.0, -0.015, hl + goal_depth * 0.5), Vector3(eff_goal_width, 0.03, goal_depth), Vector3.ZERO, _mat_goal_floor_a)
	_add_visual_box(root, Vector3(0.0, -0.015, -hl - goal_depth * 0.5), Vector3(eff_goal_width, 0.03, goal_depth), Vector3.ZERO, _mat_goal_floor_b)

	# 3. Pitch markings
	_build_markings(root, hw, hl, ghw, eff_goal_width)

	# 4. Side walls & steel ribs
	var side_span: float = maxf(pitch_length - safe_corner_radius * 2.0, 0.0)
	for sx: float in side_signs:
		var x_col: float = sx * (hw + wall_thick * 0.5)
		var x_vis: float = sx * (hw + 0.14)
		var half_span: float = side_span * 0.5
		if side_span > 0.1:
			_add_collider_only(Vector3(x_col, wall_height * 0.5, 0.0), Vector3(wall_thick, wall_height, side_span), Vector3.ZERO)
			_add_visual_box(root, Vector3(x_vis, wall_height * 0.5, 0.0), Vector3(0.28, wall_height, side_span), Vector3.ZERO, _mat_wall_glass)
			_add_visual_box(root, Vector3(sx * hw, trim_low_y, half_span * 0.5), Vector3(0.25, 0.36, half_span), Vector3.ZERO, _mat_wall_trim_a)
			_add_visual_box(root, Vector3(sx * hw, trim_low_y, -half_span * 0.5), Vector3(0.25, 0.36, half_span), Vector3.ZERO, _mat_wall_trim_b)
			_add_visual_box(root, Vector3(sx * hw, wall_height - 0.2, half_span * 0.5), Vector3(0.32, 0.42, half_span), Vector3.ZERO, _mat_wall_trim_a)
			_add_visual_box(root, Vector3(sx * hw, wall_height - 0.2, -half_span * 0.5), Vector3(0.32, 0.42, half_span), Vector3.ZERO, _mat_wall_trim_b)
			# Horizontal mid-glass brace bar
			_add_visual_box(root, Vector3(sx * (hw + 0.26), wall_height * 0.52, 0.0), Vector3(0.22, 0.26, side_span), Vector3.ZERO, _mat_pillar)
			for pz: float in [-36.0, -18.0, 0.0, 18.0, 36.0]:
				if absf(pz) <= half_span + 0.1:
					_add_visual_box(root, Vector3(sx * (hw + 0.38), wall_height * 0.5, pz), Vector3(0.50, wall_height + 0.4, 0.62), Vector3.ZERO, _mat_pillar)
					var accent_mat: StandardMaterial3D = _mat_banner_cyan if absf(pz) < 0.5 else (_mat_wall_trim_a if pz > 0.0 else _mat_wall_trim_b)
					_add_visual_box(root, Vector3(sx * (hw + 0.18), wall_height * 0.52, pz), Vector3(0.16, wall_height - 1.2, 0.18), Vector3.ZERO, accent_mat)
			if safe_fillet_radius > 0.05:
				_build_fillet_strip(root, Vector3(sx * hw, 0.0, 0.0), Vector3(-sx, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), side_span, safe_fillet_radius)

	# 5. End walls & goals
	for sz: float in side_signs:
		var z_col: float = sz * (hl + wall_thick * 0.5)
		var z_vis: float = sz * (hl + 0.14)
		var trim_mat: StandardMaterial3D = _mat_wall_trim_a if sz > 0.0 else _mat_wall_trim_b
		var wing_width: float = hw - safe_corner_radius - ghw
		if wing_width > 0.2:
			for sx: float in side_signs:
				var wx: float = sx * (ghw + wing_width * 0.5)
				_add_collider_only(Vector3(wx, wall_height * 0.5, z_col), Vector3(wing_width, wall_height, wall_thick), Vector3.ZERO)
				_add_visual_box(root, Vector3(wx, wall_height * 0.5, z_vis), Vector3(wing_width, wall_height, 0.28), Vector3.ZERO, _mat_wall_glass)
				_add_visual_box(root, Vector3(wx, trim_low_y, sz * hl), Vector3(wing_width, 0.36, 0.25), Vector3.ZERO, trim_mat)
				_add_visual_box(root, Vector3(wx, wall_height - 0.2, sz * hl), Vector3(wing_width, 0.42, 0.32), Vector3.ZERO, trim_mat)
				_add_visual_box(root, Vector3(wx, wall_height * 0.52, sz * (hl + 0.26)), Vector3(wing_width, 0.26, 0.22), Vector3.ZERO, _mat_pillar)
				if safe_fillet_radius > 0.05:
					_build_fillet_strip(root, Vector3(wx, 0.0, sz * hl), Vector3(0.0, 0.0, -sz), Vector3(1.0, 0.0, 0.0), wing_width, safe_fillet_radius)

		var header_h: float = wall_height - goal_height
		if header_h > 0.1:
			_add_collider_only(Vector3(0.0, goal_height + header_h * 0.5, z_col), Vector3(eff_goal_width, header_h, wall_thick), Vector3.ZERO)
			_add_visual_box(root, Vector3(0.0, goal_height + header_h * 0.5, z_vis), Vector3(eff_goal_width, header_h, 0.28), Vector3.ZERO, _mat_wall_glass)
			_add_visual_box(root, Vector3(0.0, wall_height - 0.2, sz * hl), Vector3(eff_goal_width, 0.42, 0.32), Vector3.ZERO, trim_mat)
			# Glowing stadium arch sign above each goal
			_add_visual_box(root, Vector3(0.0, goal_height + 2.2, sz * (hl + 0.45)), Vector3(eff_goal_width * 0.62, 0.55, 0.22), Vector3.ZERO, trim_mat)

		_build_goal_cage(root, sz, hl, ghw, eff_goal_width, trim_mat)

	# 6. Curved corner walls + lower corner ramps
	if safe_corner_radius > 0.1:
		_build_curved_corner(root, Vector3(hw - safe_corner_radius, 0.0, hl - safe_corner_radius), 0.0, safe_corner_radius, safe_fillet_radius, trim_low_y, _mat_wall_trim_a)
		_build_curved_corner(root, Vector3(-hw + safe_corner_radius, 0.0, hl - safe_corner_radius), PI * 0.5, safe_corner_radius, safe_fillet_radius, trim_low_y, _mat_wall_trim_a)
		_build_curved_corner(root, Vector3(-hw + safe_corner_radius, 0.0, -hl + safe_corner_radius), PI, safe_corner_radius, safe_fillet_radius, trim_low_y, _mat_wall_trim_b)
		_build_curved_corner(root, Vector3(hw - safe_corner_radius, 0.0, -hl + safe_corner_radius), PI * 1.5, safe_corner_radius, safe_fillet_radius, trim_low_y, _mat_wall_trim_b)

	# 7. Exterior stadium grandstands & floodlight towers
	_build_stadium_exterior(root, hw, hl, side_signs)

	# 8. Invisible ceiling collider
	_add_collider_only(Vector3(0.0, wall_height + 0.5, 0.0), Vector3(pitch_width + 4.0, 1.0, pitch_length + 4.0), Vector3.ZERO)


func _build_stadium_exterior(root: Node3D, hw: float, hl: float, side_signs: Array[float]) -> void:
	# Tiered grandstand seating banks along left and right sides
	for sx: float in side_signs:
		for tier in range(3):
			var dist: float = hw + 8.5 + float(tier) * 5.2
			var h: float = 4.2 + float(tier) * 4.4
			var mat: StandardMaterial3D = _mat_stand_dark if tier % 2 == 0 else _mat_stand_mid
			_add_visual_box(root, Vector3(sx * dist, h * 0.5, 0.0), Vector3(4.8, h, pitch_length - 12.0), Vector3.ZERO, mat)
		# Stadium fascia accent strip
		_add_visual_box(root, Vector3(sx * (hw + 6.0), 11.5, (pitch_length - 20.0) * 0.25), Vector3(0.35, 0.7, (pitch_length - 20.0) * 0.5), Vector3.ZERO, _mat_wall_trim_a)
		_add_visual_box(root, Vector3(sx * (hw + 6.0), 11.5, -(pitch_length - 20.0) * 0.25), Vector3(0.35, 0.7, (pitch_length - 20.0) * 0.5), Vector3.ZERO, _mat_wall_trim_b)

	# Four corner floodlight towers with glowing LED arrays
	for sx: float in side_signs:
		for sz: float in side_signs:
			var tx: float = sx * (hw + 12.0)
			var tz: float = sz * (hl + 9.0)
			var tower_h: float = 34.0
			_add_visual_box(root, Vector3(tx, tower_h * 0.5, tz), Vector3(1.5, tower_h, 1.5), Vector3.ZERO, _mat_pillar)
			var yaw: float = atan2(-tx, -tz)
			_add_visual_box(root, Vector3(tx, tower_h, tz), Vector3(8.5, 3.6, 0.9), Vector3(-0.35, yaw, 0.0), _mat_pillar)
			_add_visual_box(root, Vector3(tx, tower_h - 0.1, tz) + Vector3(-sx * 0.45, 0.0, -sz * 0.45), Vector3(7.6, 2.7, 0.35), Vector3(-0.35, yaw, 0.0), _mat_floodlight)


func _build_markings(root: Node3D, hw: float, hl: float, ghw: float, eff_goal_width: float) -> void:
	var line_y: float = 0.02
	var line_w: float = 0.30
	var side_signs: Array[float] = [-1.0, 1.0]
	_add_visual_box(root, Vector3(0.0, line_y, 0.0), Vector3(pitch_width - 2.0, 0.02, line_w), Vector3.ZERO, _mat_white_line)
	_add_visual_box(root, Vector3(0.0, line_y, hl), Vector3(eff_goal_width, 0.025, 0.42), Vector3.ZERO, _mat_wall_trim_a)
	_add_visual_box(root, Vector3(0.0, line_y, -hl), Vector3(eff_goal_width, 0.025, 0.42), Vector3.ZERO, _mat_wall_trim_b)

	var circle_r: float = 7.5
	var segs: int = 36
	for i in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var p0 := Vector3(cos(a0) * circle_r, line_y, sin(a0) * circle_r)
		var p1 := Vector3(cos(a1) * circle_r, line_y, sin(a1) * circle_r)
		var mid: Vector3 = (p0 + p1) * 0.5
		var seg_len: float = p0.distance_to(p1) + 0.08
		var yaw: float = atan2(p1.x - p0.x, p1.z - p0.z)
		_add_visual_box(root, mid, Vector3(line_w, 0.02, seg_len), Vector3(0.0, yaw, 0.0), _mat_white_line)

	var dot := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.85
	cyl.bottom_radius = 0.85
	cyl.height = 0.025
	dot.mesh = cyl
	dot.material_override = _mat_white_line
	dot.position = Vector3(0.0, line_y, 0.0)
	dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(dot)

	var box_w: float = ghw * 2.0 + 10.0
	var box_d: float = 13.0
	for sz: float in side_signs:
		var box_z: float = sz * (hl - box_d)
		_add_visual_box(root, Vector3(0.0, line_y, box_z), Vector3(box_w, 0.02, line_w), Vector3.ZERO, _mat_white_line)
		for sx: float in side_signs:
			_add_visual_box(root, Vector3(sx * box_w * 0.5, line_y, sz * (hl - box_d * 0.5)), Vector3(line_w, 0.02, box_d), Vector3.ZERO, _mat_white_line)

	# Subtle team color rim right inside each goal mouth
	_add_visual_box(root, Vector3(0.0, line_y, hl - 0.65), Vector3(hw * 1.15, 0.015, 0.22), Vector3.ZERO, _mat_wall_trim_a)
	_add_visual_box(root, Vector3(0.0, line_y, -hl + 0.65), Vector3(hw * 1.15, 0.015, 0.22), Vector3.ZERO, _mat_wall_trim_b)


func _build_goal_cage(root: Node3D, sz: float, hl: float, ghw: float, eff_goal_width: float, trim_mat: StandardMaterial3D) -> void:
	var frame_mat: StandardMaterial3D = _mat_goal_frame_a if sz > 0.0 else _mat_goal_frame_b
	var back_z: float = sz * (hl + goal_depth)
	var mid_z: float = sz * (hl + goal_depth * 0.5)
	var thick: float = 0.8
	var side_signs: Array[float] = [-1.0, 1.0]

	_add_collider_only(Vector3(0.0, goal_height * 0.5, back_z + sz * thick * 0.5), Vector3(eff_goal_width + thick * 2.0, goal_height + thick, thick), Vector3.ZERO)
	_add_visual_box(root, Vector3(0.0, goal_height * 0.5, back_z), Vector3(eff_goal_width, goal_height, 0.14), Vector3.ZERO, _mat_net)

	for sx: float in side_signs:
		_add_collider_only(Vector3(sx * (ghw + thick * 0.5), goal_height * 0.5, mid_z), Vector3(thick, goal_height, goal_depth + thick), Vector3.ZERO)
		_add_visual_box(root, Vector3(sx * ghw, goal_height * 0.5, mid_z), Vector3(0.14, goal_height, goal_depth), Vector3.ZERO, _mat_net)
		_add_visual_box(root, Vector3(sx * ghw, goal_height * 0.5, sz * hl), Vector3(0.50, goal_height + 0.25, 0.50), Vector3.ZERO, frame_mat)
		_add_visual_box(root, Vector3(sx * ghw, goal_height, mid_z), Vector3(0.32, 0.32, goal_depth), Vector3.ZERO, trim_mat)

	_add_collider_only(Vector3(0.0, goal_height + thick * 0.5, mid_z), Vector3(eff_goal_width + thick * 2.0, thick, goal_depth + thick), Vector3.ZERO)
	_add_visual_box(root, Vector3(0.0, goal_height, mid_z), Vector3(eff_goal_width, 0.14, goal_depth), Vector3.ZERO, _mat_net)
	_add_visual_box(root, Vector3(0.0, goal_height, sz * hl), Vector3(eff_goal_width + 0.55, 0.50, 0.50), Vector3.ZERO, frame_mat)
	_add_visual_box(root, Vector3(0.0, goal_height, back_z), Vector3(eff_goal_width + 0.38, 0.38, 0.38), Vector3.ZERO, trim_mat)


func _build_curved_corner(root: Node3D, arc_center: Vector3, start_angle: float, eff_corner_radius: float, eff_fillet_radius: float, trim_low_y: float, trim_mat: StandardMaterial3D) -> void:
	var seg_count: int = maxi(corner_segments, 1)
	var seg_angle: float = (PI * 0.5) / float(seg_count)
	var wall_thick: float = 1.0
	for i in range(seg_count):
		var a0: float = start_angle + seg_angle * float(i)
		var a1: float = a0 + seg_angle
		var p0: Vector3 = arc_center + Vector3(cos(a0) * eff_corner_radius, 0.0, sin(a0) * eff_corner_radius)
		var p1: Vector3 = arc_center + Vector3(cos(a1) * eff_corner_radius, 0.0, sin(a1) * eff_corner_radius)
		var mid: Vector3 = (p0 + p1) * 0.5
		var chord: float = p0.distance_to(p1) + 0.35
		var tangent: Vector3 = (p1 - p0).normalized()
		var inward: Vector3 = Vector3(-cos((a0 + a1) * 0.5), 0.0, -sin((a0 + a1) * 0.5)).normalized()
		var yaw: float = atan2(tangent.x, tangent.z)

		var wall_pos: Vector3 = mid - inward * (wall_thick * 0.5) + Vector3(0.0, wall_height * 0.5, 0.0)
		var wall_vis_pos: Vector3 = mid - inward * 0.14 + Vector3(0.0, wall_height * 0.5, 0.0)
		_add_collider_only(wall_pos, Vector3(wall_thick, wall_height, chord), Vector3(0.0, yaw, 0.0))
		_add_visual_box(root, wall_vis_pos, Vector3(0.28, wall_height, chord), Vector3(0.0, yaw, 0.0), _mat_wall_glass)
		_add_visual_box(root, mid + Vector3(0.0, wall_height - 0.2, 0.0), Vector3(0.36, 0.42, chord), Vector3(0.0, yaw, 0.0), trim_mat)
		_add_visual_box(root, mid + Vector3(0.0, trim_low_y, 0.0), Vector3(0.28, 0.36, chord), Vector3(0.0, yaw, 0.0), trim_mat)
		_add_visual_box(root, mid - inward * 0.26 + Vector3(0.0, wall_height * 0.52, 0.0), Vector3(0.22, 0.26, chord), Vector3(0.0, yaw, 0.0), _mat_pillar)

		if eff_fillet_radius > 0.05:
			_build_fillet_strip(root, mid, inward, tangent, chord + 0.2, eff_fillet_radius)


func _build_fillet_strip(root: Node3D, base_point: Vector3, inward: Vector3, tangent: Vector3, length: float, eff_fillet_radius: float) -> void:
	var seg_count: int = maxi(fillet_segments, 1)
	var n_in: Vector3 = inward.normalized()
	var t: Vector3 = tangent.normalized()
	var seg_ang: float = (PI * 0.5) / float(seg_count)
	var center: Vector3 = base_point + n_in * eff_fillet_radius + Vector3(0.0, eff_fillet_radius, 0.0)

	for i in range(seg_count):
		var a0: float = seg_ang * float(i)
		var a1: float = a0 + seg_ang
		var p0: Vector3 = center + (-n_in * sin(a0) - Vector3.UP * cos(a0)) * eff_fillet_radius
		var p1: Vector3 = center + (-n_in * sin(a1) - Vector3.UP * cos(a1)) * eff_fillet_radius
		var mid: Vector3 = (p0 + p1) * 0.5
		var span: float = p0.distance_to(p1) + 0.14
		var slope_dir: Vector3 = (p1 - p0).normalized()
		var normal_dir: Vector3 = slope_dir.cross(t).normalized()
		if normal_dir.dot(n_in + Vector3.UP) < 0.0:
			normal_dir = -normal_dir
		var z_axis: Vector3 = slope_dir.cross(normal_dir).normalized()
		var b: Basis = Basis(slope_dir, normal_dir, z_axis).orthonormalized()
		var slab_thick: float = 0.24
		var slab_pos: Vector3 = mid - normal_dir * (slab_thick * 0.5)

		var col := CollisionShape3D.new()
		col.set_meta("pitch_generated", true)
		var box := BoxShape3D.new()
		box.size = Vector3(span, slab_thick, length)
		col.shape = box
		col.transform = Transform3D(b, slab_pos)
		add_child(col)

		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(span, 0.18, length)
		mi.mesh = bm
		mi.material_override = _mat_ramp
		mi.transform = Transform3D(b, mid - normal_dir * 0.09)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)


func _add_collider_only(pos: Vector3, size: Vector3, rot: Vector3) -> void:
	var col := CollisionShape3D.new()
	col.set_meta("pitch_generated", true)
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	col.position = pos
	col.rotation = rot
	add_child(col)


func _add_visual_box(parent: Node3D, pos: Vector3, size: Vector3, rot: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
