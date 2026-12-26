class_name RaceBall
extends RigidBody3D
## Upgraded arcade football with spin belts, speed trail, hit spark bursts,
## subtle Magnus curve spin physics, and ground height indicator ring.

signal ball_hit(hit_speed: float, hit_pos: Vector3, hitter_slot: String)

@export var ball_radius: float = 1.6
@export var ball_bounce: float = 0.62
@export var ball_friction: float = 0.2
@export var max_ball_speed: float = 72.0
@export var hit_flash_duration: float = 0.16
@export var magnus_strength: float = 0.14

var last_hit_speed_kmh: float = 0.0
var last_hit_slot: String = ""
var _spawn_position: Vector3 = Vector3(0.0, 1.65, 0.0)
var _ground_ring: MeshInstance3D
var _ball_mesh: MeshInstance3D
var _trail_particles: CPUParticles3D
var _hit_sparks: CPUParticles3D
var _flash_timer: float = 0.0
var _default_mat_energy: float = 1.05
var _equator_mat: StandardMaterial3D


func _ready() -> void:
	_spawn_position = global_position
	mass = 30.0
	continuous_cd = true
	can_sleep = false
	linear_damp = 0.075
	angular_damp = 0.13
	collision_layer = 4 # Layer 3: Ball
	collision_mask = 1 | 2 | 4

	var pm := PhysicsMaterial.new()
	pm.bounce = ball_bounce
	pm.friction = ball_friction
	physics_material_override = pm

	_ball_mesh = get_node_or_null("MeshInstance3D") as MeshInstance3D
	_setup_ground_ring()
	_setup_visual_belt()
	_setup_particles()


func _setup_ground_ring() -> void:
	_ground_ring = MeshInstance3D.new()
	_ground_ring.name = "GroundDropRing"
	var torus := TorusMesh.new()
	torus.inner_radius = ball_radius * 0.85
	torus.outer_radius = ball_radius * 1.06
	torus.rings = 28
	torus.ring_segments = 12
	_ground_ring.mesh = torus

	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.6)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(0.75, 0.94, 1.0)
	ring_mat.emission_energy_multiplier = 1.3
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ground_ring.material_override = ring_mat
	_ground_ring.top_level = true
	_ground_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ground_ring)


func _setup_visual_belt() -> void:
	if _ball_mesh == null:
		return
	var belt := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = ball_radius * 0.94
	torus.outer_radius = ball_radius * 1.035
	torus.rings = 28
	torus.ring_segments = 10
	belt.mesh = torus

	_equator_mat = StandardMaterial3D.new()
	_equator_mat.albedo_color = Color(0.25, 0.92, 1.0)
	_equator_mat.emission_enabled = true
	_equator_mat.emission = Color(0.22, 0.86, 1.0)
	_equator_mat.emission_energy_multiplier = _default_mat_energy
	_equator_mat.roughness = 0.22
	belt.material_override = _equator_mat
	_ball_mesh.add_child(belt)

	var belt2 := belt.duplicate() as MeshInstance3D
	belt2.rotation.x = PI * 0.5
	_ball_mesh.add_child(belt2)

	# Dark hex-style polar caps for clear spin readability
	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = Color(0.14, 0.18, 0.26)
	cap_mat.roughness = 0.35
	cap_mat.metallic = 0.45
	for dir_vec: Vector3 in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var cap := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = ball_radius * 0.34
		cm.bottom_radius = ball_radius * 0.38
		cm.height = 0.18
		cm.radial_segments = 6
		cap.mesh = cm
		cap.material_override = cap_mat
		var b := Basis.IDENTITY
		if absf(dir_vec.y) < 0.9:
			b = Basis.looking_at(dir_vec, Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
		cap.transform = Transform3D(b, dir_vec * (ball_radius * 0.96))
		_ball_mesh.add_child(cap)


func _setup_particles() -> void:
	_trail_particles = CPUParticles3D.new()
	_trail_particles.amount = 20
	_trail_particles.lifetime = 0.36
	_trail_particles.emitting = false
	var tm := SphereMesh.new()
	tm.radius = 0.48
	tm.height = 0.96
	tm.radial_segments = 8
	tm.rings = 4
	_trail_particles.mesh = tm
	var tmat := StandardMaterial3D.new()
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tmat.albedo_color = Color(0.35, 0.88, 1.0, 0.55)
	tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_trail_particles.material_override = tmat
	_trail_particles.gravity = Vector3.ZERO
	_trail_particles.scale_amount_min = 0.4
	_trail_particles.scale_amount_max = 1.05
	add_child(_trail_particles)

	_hit_sparks = CPUParticles3D.new()
	_hit_sparks.top_level = true
	_hit_sparks.one_shot = true
	_hit_sparks.explosiveness = 0.95
	_hit_sparks.amount = 14
	_hit_sparks.lifetime = 0.32
	var sm := BoxMesh.new()
	sm.size = Vector3(0.16, 0.16, 0.42)
	_hit_sparks.mesh = sm
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(1.0, 0.86, 0.25, 1.0)
	_hit_sparks.material_override = smat
	_hit_sparks.spread = 180.0
	_hit_sparks.initial_velocity_min = 10.0
	_hit_sparks.initial_velocity_max = 26.0
	_hit_sparks.gravity = Vector3(0.0, -14.0, 0.0)
	_hit_sparks.emitting = false
	add_child(_hit_sparks)


func _physics_process(delta: float) -> void:
	var spd: float = linear_velocity.length()
	if spd > max_ball_speed:
		linear_velocity = linear_velocity.normalized() * max_ball_speed
		spd = max_ball_speed

	# Subtle Magnus curve when flying fast with spin
	if spd > 14.0 and global_position.y > ball_radius + 0.3:
		var magnus: Vector3 = angular_velocity.cross(linear_velocity) * magnus_strength
		apply_central_force(magnus)

	if _trail_particles != null:
		_trail_particles.emitting = spd > 18.0

	if _ground_ring != null:
		var height: float = maxf(global_position.y - ball_radius, 0.0)
		var ring_scale: float = clampf(1.0 + height * 0.035, 1.0, 1.65)
		_ground_ring.global_position = Vector3(global_position.x, 0.055, global_position.z)
		_ground_ring.global_rotation = Vector3.ZERO
		_ground_ring.scale = Vector3(ring_scale, 0.15, ring_scale)

	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _equator_mat != null:
			var t: float = clampf(_flash_timer / hit_flash_duration, 0.0, 1.0)
			_equator_mat.emission_energy_multiplier = lerpf(_default_mat_energy, 4.2, t)
			_equator_mat.emission = Color(0.22, 0.86, 1.0).lerp(Color(1.0, 0.92, 0.32), t)


func notify_hit(hit_speed: float, hit_pos: Vector3 = Vector3.INF, hitter_slot: String = "p1") -> void:
	_flash_timer = hit_flash_duration
	last_hit_speed_kmh = hit_speed * 3.6
	last_hit_slot = hitter_slot
	var spark_pos: Vector3 = global_position if hit_pos == Vector3.INF else hit_pos
	if _hit_sparks != null:
		_hit_sparks.global_position = spark_pos
		_hit_sparks.restart()
		_hit_sparks.emitting = true
	ball_hit.emit(hit_speed, spark_pos, hitter_slot)


func reset_ball(pos: Vector3 = Vector3.INF) -> void:
	var target: Vector3 = _spawn_position if pos == Vector3.INF else pos
	var xf := Transform3D(Basis.IDENTITY, target)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	global_transform = xf
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	sleeping = false
	last_hit_speed_kmh = 0.0
	last_hit_slot = ""
	if _trail_particles != null:
		_trail_particles.emitting = false
