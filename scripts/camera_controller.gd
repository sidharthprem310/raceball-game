class_name CameraController
extends Node3D
## Dynamic Follow Cam & Ball Cam controller with smooth interpolation,
## live FOV setting from GameSettings, micro camera shake, and overhead tilt limit.

@export var car_path: NodePath
@export var ball_path: NodePath
@export var follow_distance: float = 10.2
@export var follow_height: float = 4.2
@export var look_ahead_factor: float = 0.16
@export var position_smooth: float = 9.5
@export var rotation_smooth: float = 10.5
@export var boost_fov_bonus: float = 12.0
@export var max_ball_cam_tilt_deg: float = 34.0

var _car: ArcadeCar
var _ball: RigidBody3D
var _camera: Camera3D
var _initialized: bool = false
var _shake_amount: float = 0.0


func _ready() -> void:
	top_level = true
	_camera = get_node_or_null("Camera3D") as Camera3D
	_car = get_node_or_null(car_path) as ArcadeCar
	if _car == null and get_parent() is ArcadeCar:
		_car = get_parent() as ArcadeCar
	_ball = get_node_or_null(ball_path) as RigidBody3D
	if _camera != null:
		_camera.fov = float(GameSettings.display.get("fov", 74.0))
		_camera.current = true


func snap_to_target() -> void:
	_initialized = false
	_shake_amount = 0.0


func set_target_car(target_car: ArcadeCar) -> void:
	_car = target_car
	_initialized = false


func add_shake(strength: float) -> void:
	if not bool(GameSettings.display.get("camera_shake", true)):
		return
	_shake_amount = minf(_shake_amount + strength, 1.0)


func _physics_process(delta: float) -> void:
	if _car == null or _camera == null:
		return

	var car_pos: Vector3 = _car.global_position
	var car_fwd: Vector3 = -_car.global_transform.basis.z
	var flat_fwd := Vector3(car_fwd.x, 0.0, car_fwd.z)
	if flat_fwd.length_squared() < 0.001:
		flat_fwd = Vector3.FORWARD
	else:
		flat_fwd = flat_fwd.normalized()

	var use_ball_cam: bool = _car.ball_cam_active and _ball != null
	var desired_pos: Vector3
	var desired_look: Vector3

	if use_ball_cam:
		var to_ball: Vector3 = _ball.global_position - car_pos
		var flat_to_ball := Vector3(to_ball.x, 0.0, to_ball.z)
		if flat_to_ball.length_squared() < 2.25:
			flat_to_ball = flat_fwd
		else:
			flat_to_ball = flat_to_ball.normalized()

		desired_pos = car_pos - flat_to_ball * follow_distance + Vector3.UP * follow_height
		desired_pos.x = clampf(desired_pos.x, -30.5, 30.5)
		desired_pos.z = clampf(desired_pos.z, -46.5, 46.5)
		desired_pos.y = clampf(desired_pos.y, 1.8, 14.8)

		var target_look: Vector3 = (_ball.global_position - desired_pos).normalized()
		var max_pitch_rad: float = deg_to_rad(max_ball_cam_tilt_deg)
		var horiz_len: float = Vector2(target_look.x, target_look.z).length()
		var pitch: float = atan2(target_look.y, maxf(horiz_len, 0.001))
		pitch = clampf(pitch, -deg_to_rad(20.0), max_pitch_rad)
		var flat_dir := Vector3(target_look.x, 0.0, target_look.z)
		if flat_dir.length_squared() < 0.0001:
			flat_dir = flat_to_ball
		else:
			flat_dir = flat_dir.normalized()
		var clamped_dir: Vector3 = (flat_dir * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
		desired_look = desired_pos + clamped_dir * 20.0
	else:
		var vel_ahead: Vector3 = _car.linear_velocity * look_ahead_factor
		vel_ahead.y = 0.0
		desired_pos = car_pos - flat_fwd * follow_distance + Vector3.UP * follow_height
		desired_pos.x = clampf(desired_pos.x, -30.5, 30.5)
		desired_pos.z = clampf(desired_pos.z, -46.5, 46.5)
		desired_pos.y = clampf(desired_pos.y, 1.8, 14.8)
		desired_look = car_pos + flat_fwd * 8.0 + vel_ahead + Vector3.UP * 1.2

	var cam_sens: float = clampf(float(GameSettings.controls.get("camera_sensitivity", 1.0)), 0.5, 2.0)
	if not _initialized:
		global_position = desired_pos
		var init_dir: Vector3 = (desired_look - global_position).normalized()
		if init_dir.length_squared() > 0.001:
			_camera.global_transform = Transform3D(Basis.looking_at(init_dir, Vector3.UP), global_position)
		_initialized = true
	else:
		global_position = global_position.lerp(desired_pos, clampf(position_smooth * cam_sens * delta, 0.0, 1.0))
		var target_dir: Vector3 = (desired_look - _camera.global_position).normalized()
		if target_dir.length_squared() > 0.001:
			var target_basis: Basis = Basis.looking_at(target_dir, Vector3.UP)
			var cur_q: Quaternion = _camera.global_transform.basis.get_rotation_quaternion()
			var tgt_q: Quaternion = target_basis.get_rotation_quaternion()
			var new_q: Quaternion = cur_q.slerp(tgt_q, clampf(rotation_smooth * cam_sens * delta, 0.0, 1.0))
			var shake_offset := Vector3.ZERO
			if _shake_amount > 0.005:
				shake_offset = Vector3(
					randf_range(-1.0, 1.0),
					randf_range(-1.0, 1.0),
					0.0
				) * _shake_amount * 0.45
				_shake_amount = maxf(_shake_amount - delta * 3.8, 0.0)
			_camera.global_transform = Transform3D(Basis(new_q), global_position + shake_offset)

	var base_fov: float = clampf(float(GameSettings.display.get("fov", 74.0)), 60.0, 100.0)
	var speed_t: float = clampf((_car.linear_velocity.length() - 12.0) / 30.0, 0.0, 1.0)
	var target_fov: float = base_fov + boost_fov_bonus * speed_t * (1.0 if _car.is_boosting else 0.52)
	_camera.fov = lerpf(_camera.fov, target_fov, clampf(delta * 6.0, 0.0, 1.0))
